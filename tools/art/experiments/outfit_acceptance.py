#!/usr/bin/env python3
"""方案 D 的真實素材驗收：新造型的基礎立繪與沿用的表情。ART-OPT-009，隔離的研究設定，**不是正式登記**。

正式工具還沒有登記新造型，因此以 --proposals 指定的建議座標在記憶體內登記，門檻、檢查與既有的異常基準全部沿用，不寫入任何設定。
1. 來源：新立繪的臉與 default 相同，成品等於「新立繪加上已核准的表情」，並以偏移 1 像素等反例確認抓得到。
2. 正式工具的完整驗收，含覆蓋圖與重組。
3. Godot 實際匯入與畫面，含 720p 與 1080p。沒有基準的位置只列出，不登記。
用法：python3 tools/art/experiments/outfit_acceptance.py 美術分支解出的目錄 yuan growth3 p14i p14g/determined --proposals 檔案 [--render]
結果在 build/art/outfit-real/。畫面是桌面模擬，手機 PENDING DEVICE VALIDATION
"""
from __future__ import annotations

import concurrent.futures
import datetime
import json
import pathlib
import pickle
import sys

import numpy as np
from PIL import Image

sys.path[:0] = [str(pathlib.Path(__file__).resolve().parent), str(pathlib.Path(__file__).resolve().parents[1])]
import accept_delivery  # noqa: E402
import delivery_checks as checks  # noqa: E402
import edge_acceptance as edge  # noqa: E402
import outfit_study as study  # noqa: E402
import overlay_acceptance  # noqa: E402
import overlays  # noqa: E402
import real_acceptance as real  # noqa: E402
import trial_artists  # noqa: E402

WORK = overlays.ROOT / "build/art/outfit-real"
# 原本的 load 與 Project。configure() 會替換，同一個程序重複呼叫時不可疊加。
LOAD, PROJECT = edge.load, real.Project


def prepared(archive: pathlib.Path, body: str, record: dict) -> checks.Prepared:
    found = trial_artists.as_set(body, {"base": record, "expressions": ["determined"]}, archive)
    return checks.Prepared.load(checks.registered_bodies({"sets": [found]})[checks.body_id(body)])


def source_of(archive: pathlib.Path, character: str, source: str) -> tuple[checks.Prepared, np.ndarray, str]:
    """已正式核准的 default 立繪與表情。"""
    old, approved = study.pictures(character, archive)
    batch, expression = source.split("/")
    if study.APPROVED[character] != (batch, expression):
        raise SystemExit(f"{source} 不是這位藝人已核准的表情")
    return old, approved, expression


def visible_differences(first: np.ndarray, second: np.ndarray, where: np.ndarray | None = None) -> int:
    """看得到的差異有幾個像素。只計算有任何差異的外框，結果與整張計算相同。"""
    rows, columns = np.nonzero((first != second).any(axis=-1))
    if not rows.size:
        return 0
    box = np.s_[rows.min():rows.max() + 1, columns.min():columns.max() + 1]
    shown = overlays.difference(first[box], second[box]) > 0
    return int((shown if where is None else shown & where[box]).sum())


def provenance(archive: pathlib.Path, character: str, outfit: str, batch: str, source: str, record: dict, faults: bool = True) -> dict:
    old, approved, expression = source_of(archive, character, source)
    new = prepared(archive, f"{character}/{outfit}", record)
    delivered = checks.on_canvas(np.asarray(Image.open(archive / batch / f"characters/{character}/{outfit}/{expression}.png").convert("RGBA")), new)
    shift = tuple(a - b for a, b in zip(new.body.offset, old.body.offset))
    moved = (record["face"][0][0] - old.body.outline[0][0], record["face"][0][1] - old.body.outline[0][1])
    shift = (shift[0] + moved[0], shift[1] + moved[1])
    placed = study.moved_to(approved, shift)
    # 以 default 核准時的輪廓取得改變的像素，不使用新造型的輪廓，因此輪廓的調整不影響這項比對。
    face = study.moved_to(old.face, shift)
    wanted = new.canvas.copy()
    wanted[face, :3] = placed[face, :3]
    near, reference = study.lock_zone(face), study.moved_to(old.canvas, shift)
    result = {"shift": list(shift), "head_lock": visible_differences(reference, new.canvas, near), "provenance": visible_differences(wanted, delivered), "changed": visible_differences(new.canvas, delivered), "changed_in_source": visible_differences(old.canvas, approved), "faults": {}}
    for label, step in (("右 1", (1, 0)), ("左 1", (-1, 0)), ("下 1", (0, 1)), ("上 1", (0, -1))) if faults else ():
        wrong = new.canvas.copy()
        wrong[face, :3] = study.moved_to(placed, step)[face, :3]
        result["faults"][label] = {"provenance": visible_differences(wanted, wrong), "head_lock": visible_differences(reference, study.moved_to(new.canvas, step), near), "official": study.official(new, wrong)["decision"]}
    return result


def official(archive: pathlib.Path, character: str, outfit: str, batch: str, expression: str, record: dict) -> dict:
    """正式工具的完整流程。trials 只在記憶體內，不寫入 trial_artists.json。"""
    body = f"{character}/{outfit}"
    trials = {body: {"approved": datetime.date.today().isoformat(), "proposal": "", "expressions": [expression], "base": record}}
    return accept_delivery.run(archive / batch, WORK / "delivery", archive=archive, trials=trials, workers=1)


# ---- Godot ----

def configure(archive: pathlib.Path, character: str, outfit: str, batch: str, source: str, record: dict) -> None:
    real.configure(archive)
    edge.WORK = WORK / "render"
    new, old = prepared(archive, f"{character}/{outfit}", record), source_of(archive, character, source)[0]
    expression = source.split("/")[1]
    edge.FACES = dict.fromkeys((expression, *(name for name in ("surprised", "happy") if name != expression)))
    full = checks.on_canvas(np.asarray(Image.open(archive / batch / f"characters/{character}/{outfit}/{expression}.png").convert("RGBA")), new)
    shift = (new.body.boxes[0][0] - old.body.boxes[0][0], new.body.boxes[0][1] - old.body.boxes[0][1])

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
        found = LOAD(name, folder)
        return found | {"base": new.canvas, "area": list(new.body.patch), "points": [list(point) for point in new.body.face], "features": {key: (cx + shift[0], cy + shift[1], rx, ry) for key, (cx, cy, rx, ry) in found["features"].items()},
                        "boxes": dict(zip(found["boxes"], new.body.boxes))}

    edge.Project, edge.load, edge.simulate = Project, person, lambda _, name: full


def score(task: tuple) -> tuple[str, dict]:
    settings, quality, view = task
    configure(*settings)
    return edge.score((settings[1], quality, view))


def rendered(settings: tuple) -> dict:
    configure(*settings)
    character, names = settings[1], ("neutral", settings[4].split("/")[1])
    edge.WORK.mkdir(parents=True, exist_ok=True)
    edge.render(character, settings[0])
    with concurrent.futures.ProcessPoolExecutor(4) as pool:
        display = dict(pool.map(score, [(settings, quality, view) for quality in edge.qualities(character) for view in reversed(edge.VIEWS)]))
    person = pickle.loads((edge.WORK / character / "person.pickle").read_bytes())
    result = {"bytes": {name: size for name, size in person["bytes"]["new"].items() if name in names}, "compression": overlay_acceptance.compression_error(person, person["lossy"]), "views": {}, "places": {}, "caught": {}}
    for key, value in display.items():
        keep = lambda scheme: [row for name, row in value[scheme].items() if name in names]
        rows = [*keep("new"), *keep("imported_new")]
        top = lambda field: max((row[field] for row in rows if field in row), default=0)
        places = {where: found for where, found in edge.expand(value["anomalies"]).items() if where.split("|")[4] in names}
        grown = edge.expand(value["grown"])
        result["views"][key] = {"recomposition": top("B"), "switch": max(top("switch"), top("switch_edge")), "jump": top("jump"), "offset": top("offset"), "over_limit": len(places), "added_by_overlay": sum(where in grown for where in places), "largest": max(places.values(), key=abs, default=0.0)}
        result["places"] |= places
        for fault, item in value["broken"].items():
            measure = edge.CAUGHT_BY[fault]
            limit = overlay_acceptance.DISPLAY_LIMITS["recomposition_lossless" if "lossless" in key else "recomposition_q95"] if measure in ("B", "edge") else overlay_acceptance.DISPLAY_LIMITS[edge.LIMIT_OF[measure]]
            if "channel" not in measure or "lossless" in key:
                result["caught"][fault] = round(max(result["caught"].get(fault, 0), item[measure] / limit), 2)
    return edge.finite(result)


def exit_code(found: dict, report: dict) -> int:
    """兩道比對或正式驗收有任何一項不符就是 1。等待人工審核不算失敗。"""
    return 1 if found["head_lock"] or found["provenance"] or report["result"] == "rejected" else 0


def main() -> int:
    archive, character, outfit, batch, source = pathlib.Path(sys.argv[1]).resolve(), *sys.argv[2:6]
    record = json.loads(pathlib.Path(sys.argv[sys.argv.index("--proposals") + 1]).read_text(encoding="utf-8"))["bodies"][f"{character}/{outfit}"]
    WORK.mkdir(parents=True, exist_ok=True)
    (overlays.ROOT / "build/.gdignore").touch()
    if "--render" in sys.argv:
        report = rendered((archive, character, outfit, batch, source, record))
        (WORK / "display.json").write_text(json.dumps(report, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
        print(json.dumps({key: value for key, value in report.items() if key != "places"}, ensure_ascii=False, indent=1))
        return 0
    found = provenance(archive, character, outfit, batch, source, record)
    report = official(archive, character, outfit, batch, source.split("/")[1], record)
    (WORK / "provenance.json").write_text(json.dumps(found, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    print(json.dumps(found, ensure_ascii=False, indent=1))
    for item in report["items"]:
        print(item["path"], item["decision"], item["state"], [(note["level"], note["code"]) for note in item["notes"]], json.dumps(item["values"], ensure_ascii=False))
    print("正式流程（隔離登記）", report["result"], report["bodies"])
    return exit_code(found, report)


if __name__ == "__main__":
    sys.exit(main())
