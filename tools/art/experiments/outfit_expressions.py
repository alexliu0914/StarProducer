#!/usr/bin/env python3
"""把已核准的 default 表情沿用到新造型，並以正式工具驗收。ART-OPT-009 方案 D 的研究試作，**產生的圖不是正式素材，也不登記**。

來源只用 docs/images/<批次>/reviews.json 正式核准的圖。座標以 --proposals 的建議在記憶體內使用。門檻與檢查全部沿用正式工具。
結果在 build/art/outfit-expressions/：批次目錄、驗收報告與 result.json。--render 另外以 Godot 量測六種表情（含普通）的畫面，約五分鐘。
沒有基準的位置只列出，不登記。畫面是桌面模擬，手機 PENDING DEVICE VALIDATION。
用法：python3 tools/art/experiments/outfit_expressions.py 美術分支解出的目錄 mu/growth3 p14c/surprised p14j/happy p14j/confident p14h/tired p14j/disappointed --proposals 檔案 [--render]
"""
from __future__ import annotations

import concurrent.futures
import hashlib
import itertools
import json
import pathlib
import pickle
import shutil
import sys

import numpy as np
from PIL import Image

sys.path[:0] = [str(pathlib.Path(__file__).resolve().parent), str(pathlib.Path(__file__).resolve().parents[1])]
import accept_delivery  # noqa: E402
import batch_acceptance as batch  # noqa: E402
import delivery_checks as checks  # noqa: E402
import edge_acceptance as edge  # noqa: E402
import head_template  # noqa: E402
import overlay_acceptance as study  # noqa: E402
import overlays  # noqa: E402
import real_acceptance as real  # noqa: E402
import shared_heads  # noqa: E402
import trial_artists  # noqa: E402

WORK = overlays.ROOT / "build/art/outfit-expressions"
LOAD, PROJECT = edge.load, real.Project
STEPS = {"右": (1, 0), "左": (-1, 0), "下": (0, 1), "上": (0, -1)}


def approved_sources(outfit: str, pictures: dict[str, str], archive: pathlib.Path) -> tuple[dict, dict[str, np.ndarray]]:
    """沿用的來源。沒有正式核准或檔案不同就拒絕。"""
    character, sources, pixels = outfit.split("/")[0], {}, {}
    # 最終驗收的圖可能分屬兩個交付批次，因此以檔名與校驗碼尋找核准紀錄，不假設紀錄放在哪一批。
    reviews = [json.loads(path.read_text(encoding="utf-8"))["items"] for path in sorted((overlays.ROOT / "docs/images").glob("*/reviews.json"))]
    for name, folder in pictures.items():
        file = f"characters/{character}/default/{name}.png"
        digest = hashlib.sha256((archive / folder / file).read_bytes()).hexdigest()
        if not any(items.get(file, {}).get("sha256") == digest and items[file]["status"] == "APPROVED" for items in reviews):
            raise SystemExit(f"{folder}/{file} 不是正式核准的表情")
        sources[name], pixels[name] = {"batch": folder, "sha256": digest}, np.asarray(Image.open(archive / folder / file).convert("RGBA"))
    return {"shift": head_template.shift_of(outfit), "expressions": sources}, pixels


def transfer(archive: pathlib.Path, outfit: str, record: dict, shared: dict, pixels: dict[str, np.ndarray]) -> tuple[dict, pathlib.Path]:
    """產生沿用的表情並逐一核對反例。回傳結果與批次目錄。"""
    head = head_template.load(outfit.split("/")[0])
    base = np.asarray(Image.open(archive / record["source"]).convert("RGBA"))
    folder, found = WORK / "batch", {}
    shutil.rmtree(folder, ignore_errors=True)
    place = folder / f"characters/{outfit}"
    place.mkdir(parents=True)
    for name, source in pixels.items():
        made = shared_heads.expected(base, source, head, shared["shift"])
        Image.fromarray(made).save(place / f"{name}.png", optimize=True)
        shifted = {label: int(shared_heads.visible(shared_heads.expected(base, head_template.shifted(source, step), head, shared["shift"]), made).sum()) for label, step in STEPS.items()}
        found[name] = {"changed": int(shared_heads.visible(base, made).sum()), "changed_in_source": int(shared_heads.visible(head.reference, source).sum()), "shifted_by_one": shifted}
    (folder / "delivery.json").write_text(json.dumps({"simulated": False, "note": "研究試作：由核准的 default 表情沿用，不是交付的素材"}, ensure_ascii=False), encoding="utf-8")
    (folder / "SHA256SUMS").write_text("".join(f"{hashlib.sha256(path.read_bytes()).hexdigest()}  {path.relative_to(folder).as_posix()}\n" for path in sorted(place.glob("*.png"))), encoding="utf-8")
    return found, folder


def prepared(archive: pathlib.Path, outfit: str, record: dict) -> checks.Prepared:
    found = trial_artists.as_set(outfit, {"base": record, "expressions": []}, archive)
    return checks.Prepared.load(checks.registered_bodies({"sets": [found]})[checks.body_id(outfit)])


# ---- Godot ----

def configure(archive: pathlib.Path, outfit: str, names: tuple[str, ...], record: dict) -> None:
    """每一個程序都要先呼叫。"""
    character = outfit.split("/")[0]
    real.configure(archive)
    edge.WORK = batch.WORK = WORK / "render"
    edge.FACES = dict.fromkeys(dict.fromkeys((*names, "surprised", "happy")))
    new, old = prepared(archive, outfit, record).body, checks.registered_bodies(overlays.load_sets())[f"char_{character}_default_body"]
    shift = (new.boxes[0][0] - old.boxes[0][0], new.boxes[0][1] - old.boxes[0][1])

    class Project(PROJECT):
        def __init__(self, name: str) -> None:
            super().__init__(name)
            # 半身以臉為準，頭移動之後定位點跟著移動，與遊戲的 CharacterView 相同。
            path = self.folder / "render.gd"
            text = path.read_text(encoding="utf-8")
            if text.count("Vector2(0.5478, 0.1462)") != 3:
                raise SystemExit("render.gd 的半身定位改變了")
            path.write_text(text.replace("Vector2(0.5478, 0.1462)", f"Vector2({0.5478 + shift[0] / overlays.CANVAS[0]}, {0.1462 + shift[1] / overlays.CANVAS[1]})"), encoding="utf-8")

    def person(name: str, folder: pathlib.Path) -> dict:
        found, base = LOAD(name, folder), prepared(archive, outfit, record)
        return found | {"base": base.canvas, "area": list(new.patch), "points": [list(point) for point in new.face], "features": {key: (cx + shift[0], cy + shift[1], rx, ry) for key, (cx, cy, rx, ry) in found["features"].items()},
                        "boxes": dict(zip(found["boxes"], new.boxes))}

    def picture(_: dict, name: str) -> np.ndarray:
        return checks.on_canvas(np.asarray(Image.open(WORK / f"batch/characters/{outfit}/{name if name in names else names[0]}.png")), prepared(archive, outfit, record))

    edge.Project, edge.load, edge.simulate = Project, person, picture


def score(task: tuple) -> tuple[str, dict]:
    settings, quality, view = task
    configure(*settings)
    return edge.score((settings[1].split("/")[0], quality, view))


def switches(task: tuple) -> tuple[str, dict]:
    settings, view = task
    configure(*settings)
    character = settings[1].split("/")[0]
    # 沿用同一段量測。它會再呼叫自己的設定，這裡已經設定好了。
    batch.configure = lambda *_: None
    return batch.switches((settings[0], character, dict.fromkeys(settings[2]), view))


def rendered(settings: tuple) -> dict:
    configure(*settings)
    character, names = settings[1].split("/")[0], ("neutral", *settings[2])
    edge.WORK.mkdir(parents=True, exist_ok=True)
    edge.render(character, settings[0])
    with concurrent.futures.ProcessPoolExecutor(4) as pool:
        display = dict(pool.map(score, [(settings, quality, view) for quality in edge.qualities(character) for view in reversed(edge.VIEWS)]))
        pairs = dict(pool.map(switches, [(settings, view) for view in edge.VIEWS]))
    person = pickle.loads((edge.WORK / character / "person.pickle").read_bytes())
    result = {"bytes": {name: size for name, size in person["bytes"]["new"].items() if name in names}, "compression": study.compression_error(person, person["lossy"]), "views": {}, "places": {}, "caught": {},
              "switch_outside": max(row["outside"] for rows in pairs.values() for row in rows.values()), "switch_pairs": len(list(itertools.combinations(names, 2))) * len(edge.VIEWS)}
    for key, value in display.items():
        rows = [row for scheme in ("new", "imported_new") for name, row in value[scheme].items() if name in names]
        top = lambda field: max((row[field] for row in rows if field in row), default=0)
        places = {where: found for where, found in edge.expand(value["anomalies"]).items() if where.split("|")[4] in names}
        grown = edge.expand(value["grown"])
        result["views"][key] = {"recomposition": top("B"), "switch": max(top("switch"), top("switch_edge")), "jump": top("jump"), "offset": top("offset"), "over_limit": len(places), "added_by_overlay": sum(where in grown for where in places), "largest": max(places.values(), key=abs, default=0.0)}
        result["places"] |= places
        for fault, item in value["broken"].items():
            measure = edge.CAUGHT_BY[fault]
            limit = study.DISPLAY_LIMITS["recomposition_lossless" if "lossless" in key else "recomposition_q95"] if measure in ("B", "edge") else study.DISPLAY_LIMITS[edge.LIMIT_OF[measure]]
            if "channel" not in measure or "lossless" in key:
                result["caught"][fault] = round(max(result["caught"].get(fault, 0), item[measure] / limit), 2)
    return edge.finite(result)


def main() -> int:
    arguments = sys.argv[1:]
    at = arguments.index("--proposals")
    record = json.loads(pathlib.Path(arguments[at + 1]).read_text(encoding="utf-8"))["bodies"][arguments[1]]
    archive, outfit, pictures = pathlib.Path(arguments[0]).resolve(), arguments[1], batch.chosen([item for item in (*arguments[2:at], *arguments[at + 2:])])
    WORK.mkdir(parents=True, exist_ok=True)
    (overlays.ROOT / "build/.gdignore").touch()
    shared, pixels = approved_sources(outfit, pictures, archive)
    found, folder = transfer(archive, outfit, record, shared, pixels)
    report = accept_delivery.run(folder, WORK / "delivery", archive=archive, trials={outfit: {"approved": "2027-01-02", "proposal": "", "expressions": list(pictures), "base": record}}, shared={outfit: shared}, workers=1)
    for item in report["items"]:
        found[item["name"]] |= {"sha256": item["sha256"], "decision": item["decision"], "notes": [note["code"] for note in item["notes"] if note["level"] != "info"], "different_from_source": item["values"]["source"]["different"], "overlay": item["values"]["overlay"], "recomposition": item["values"]["recomposition"]}
    result = {"note": "研究試作，不是正式素材，沒有登記。畫面是桌面模擬，手機 PENDING DEVICE VALIDATION。", "outfit": outfit, "result": report["result"], "shared": shared, "expressions": found}
    if "--render" in sys.argv:
        result["display"] = rendered((archive, outfit, tuple(pictures), record))
    (WORK / "result.json").write_text(json.dumps(accept_delivery.overlays_finite(result), ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    for name, row in found.items():
        print(f"{name}：{row['decision']}，與來源不同 {row['different_from_source']}，改變 {row['changed']}（來源 {row['changed_in_source']}），偏移 1 像素 {row['shifted_by_one']}")
    print("正式工具（隔離登記）", report["result"])
    return 1 if report["result"] == "rejected" else 0


if __name__ == "__main__":
    sys.exit(main())
