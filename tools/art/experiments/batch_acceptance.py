#!/usr/bin/env python3
"""以正式的畫面門檻量一位藝人的整批真實表情，以及任意兩種表情之間的切換。

量測、門檻與既有的異常基準全部沿用 edge_acceptance.py 與 real_acceptance.py。個別核准的位置在 noise_baseline_batch.json，綁定交付圖的 SHA-256，只有這裡使用。
**不寫入任何基準，超過就列為不符，交由人決定。**
畫面是桌面模擬，手機 PENDING DEVICE VALIDATION。1920×1080 沒有核准的基準，只列數值。
用法：python3 tools/art/experiments/batch_acceptance.py 美術分支解出的目錄 mu p14c/surprised p14j/happy p14j/confident p14h/tired p14j/disappointed [--score]
結果在 build/art/batch/results.json。約兩分鐘，需要 Pillow、numpy、Xvfb 與專案的 Godot
"""
from __future__ import annotations

import concurrent.futures
import hashlib
import itertools
import json
import math
import pathlib
import pickle
import sys

import numpy as np
from PIL import Image

sys.path[:0] = [str(pathlib.Path(__file__).resolve().parent), str(pathlib.Path(__file__).resolve().parents[1])]
import delivery_checks as checks  # noqa: E402
import edge_acceptance as edge  # noqa: E402
import overlay_acceptance as study  # noqa: E402
import overlays  # noqa: E402
import real_acceptance as real  # noqa: E402

WORK = overlays.ROOT / "build/art/batch"
BATCH_BASELINE = overlays.ROOT / "tools/art/noise_baseline_batch.json"


def picture_path(archive: pathlib.Path, character: str, batch: str, name: str) -> pathlib.Path:
    return archive / batch / f"characters/{character}/default/{name}.png"


def load_batch_baseline(digests: dict[str, str], path: pathlib.Path = BATCH_BASELINE) -> dict[str, dict[str, float]]:
    """個別核准的位置。digests 是「藝人/表情」到交付圖校驗碼，校驗碼不同的圖不適用。

    noise 與 added 的意思與 edge_acceptance.py 相同，不可混在一起。數值不可超過同一個位置、同一類、其他表情已核准的最大值，因此不能用來放寬，也不能加入沒有核准過的位置與尺寸。
    """
    data = json.loads(path.read_text(encoding="utf-8"))
    if data["schema"] != 1 or set(data["noise"]) & set(data["added"]):
        raise ValueError(f"{path.name} 的版本不符，或同一個位置同時列在 noise 與 added")
    shared, result = edge.load_baseline(), {}
    for kind in ("noise", "added"):
        result[kind] = {}
        for where, value in edge.expand(data[kind]).items():
            fields = where.split("|")
            figure = f"{fields[0]}/{fields[4]}"
            known = [found for name in overlays.EXPRESSIONS if (found := shared[kind].get("|".join([*fields[:4], name, *fields[5:]]))) is not None]
            if figure not in data["figures"]:
                raise ValueError(f"{where} 不屬於登記的圖")
            if not math.isfinite(value):
                raise ValueError(f"{where} 的數值不是有限的數字")
            if not known or all(edge.exceeds(value, found) for found in known):
                raise ValueError(f"{where} 為 {value}，超過其他表情在同一個位置已核准的數值")
            if not edge.exceeds(value, shared[kind].get(where)):
                raise ValueError(f"{where} 不需要另外登記")
            if digests.get(figure) == data["figures"][figure]["sha256"]:
                result[kind][where] = value
    return result


def approved_places(digests: dict[str, str]) -> dict[str, dict[str, float]]:
    """既有的 806 個、真實表情的 27 個，加上這一批個別核准的位置。後兩者只適用於登記的檔案。"""
    shared, batch = edge.load_baseline(), load_batch_baseline(digests)
    figures = {f"{name}/{figure['expression']}": figure["sha256"] for name, figure in real.FIGURES.items()}
    known = {where: value for where, value in real.load_real_baseline().items() if (key := "/".join(where.split("|")[:5:4])) in digests and digests[key] == figures[key]}
    return {"noise": shared["noise"] | known | batch["noise"], "added": shared["added"] | batch["added"]}


def judge(display: dict, people: dict, digests: dict[str, str]) -> list[str]:
    return edge.verdict({"display": display, "characters": people}, approved_places(digests)) + [f"{edge.NAMES[name]} 臉部 {person['compression']['psnr']:.2f} dB" for name, person in people.items() if not study.compression_passes(person["compression"])]


def configure(archive: pathlib.Path, character: str, pictures: dict[str, str]) -> None:
    """每一個程序都要先呼叫。反例固定使用 surprised，沒有這張圖時以第一張代替，不列入結果。"""
    real.configure(archive)
    edge.WORK = WORK
    names = list(pictures)
    edge.FACES = dict.fromkeys(dict.fromkeys((*names, "surprised", "happy")))

    def picture(person: dict, name: str) -> np.ndarray:
        chosen = name if name in pictures else names[0]
        path = picture_path(archive, character, pictures[chosen], chosen)
        foot = next(record["bodies"][f"char_{character}_default_body"]["foot"] for record in overlays.load_sets()["sets"] if f"char_{character}_default_body" in record["bodies"])
        result = overlays.to_canvas(Image.open(path), foot)
        if not np.array_equal(result[..., 3], person["base"][..., 3]):
            raise SystemExit(f"{path} 的 Alpha 與立繪不同")
        return result

    edge.simulate = picture


def digests_of(archive: pathlib.Path, character: str, pictures: dict[str, str]) -> dict[str, str]:
    return {f"{character}/{name}": hashlib.sha256(picture_path(archive, character, batch, name).read_bytes()).hexdigest() for name, batch in pictures.items()}


def inputs_of(archive: pathlib.Path, character: str, pictures: dict[str, str]) -> dict[str, str]:
    """決定畫面的檔案：表情圖、實際繪製的立繪與它的原圖、登記的範圍、匯入品質與繪圖程式。"""
    body = checks.registered_bodies(overlays.load_sets())[f"char_{character}_default_body"]
    files = {"body": overlays.ROOT / f"assets/art/characters/{character}/default/body.webp", "reference": body.reference, "sets": overlays.SETS, "budget": overlays.ROOT / "tools/art/art_budget.json",
             **{script: overlays.ROOT / "tools/art/prototype" / script for script in ("expression_figure.gd", "render.gd")}}
    return digests_of(archive, character, pictures) | {name: hashlib.sha256(path.read_bytes()).hexdigest() for name, path in files.items()}


def chosen(arguments: list[str]) -> dict[str, str]:
    """「批次/表情」的清單。同一種表情不可給兩次，否則看不出驗的是哪一張。"""
    pairs = [item.split("/") for item in arguments if not item.startswith("--")]
    if len({name for _, name in pairs}) != len(pairs) or not pairs:
        raise SystemExit("每一種表情剛好給一次")
    return {name: batch for batch, name in pairs}


def render(archive: pathlib.Path, character: str, pictures: dict[str, str]) -> None:
    """畫面與校驗碼一起保存。校驗碼最後才寫入，中斷的繪圖不會被當成完整的結果。"""
    record, inputs = WORK / character / "pictures.json", inputs_of(archive, character, pictures)
    record.unlink(missing_ok=True)
    configure(archive, character, pictures)
    edge.render(character, archive)
    record.write_text(json.dumps(inputs, indent=1) + "\n", encoding="utf-8")


def check_rendered(character: str, inputs: dict[str, str]) -> None:
    """只重新計分時，先前的畫面必須由現在的圖與設定畫出。"""
    record = WORK / character / "pictures.json"
    if not record.is_file() or json.loads(record.read_text(encoding="utf-8")) != inputs:
        raise SystemExit("先前的畫面不是由現在的圖與設定畫出，請拿掉 --score 重新執行")


def score(task: tuple) -> tuple[str, dict]:
    archive, character, pictures, quality, view = task
    configure(archive, character, pictures)
    key, result = edge.score((character, quality, view))
    names = {"neutral", *pictures}
    for scheme in ("new", "old", "imported_new", "imported_old"):
        result[scheme] = real.only(result[scheme], names)
    for kind in ("anomalies", "grown", "before"):
        result[kind] = edge.compact({where: value for where, value in edge.expand(result[kind]).items() if where.split("|")[4] in names})
    return key, result


def switches(task: tuple) -> tuple[str, dict]:
    """任意兩種表情直接切換，臉部輪廓以外改變幾階。普通也算一種。"""
    archive, character, pictures, view = task
    configure(archive, character, pictures)
    person = pickle.loads((WORK / character / "person.pickle").read_bytes())
    layout = json.loads((WORK / character / "renders/layout.json").read_text(encoding="utf-8"))[view]
    names, quality, found = ["neutral", *pictures], edge.qualities(character)[1], {}
    for background in (*edge.BACKGROUNDS, "imported"):
        prefix = f"{view}-theatre-{quality}-real_new_" if background == "imported" else f"{view}-{background}-{quality}-new_"
        shots = {name: edge.shot(character, prefix + name) for name in names}
        for first, second in itertools.combinations(names, 2):
            calm = (overlays.difference(person["base"], person["full"][first]) == 0) & (overlays.difference(person["base"], person["full"][second]) == 0) & (person["base"][..., 3] > 0)
            still = study.quiet_skin(calm, layout, shots[first].shape[:2])
            moved = np.abs(shots[first] - shots[second]).max(axis=-1)
            pair = found.setdefault(f"{first}>{second}", {"outside": 0, "measured": int(still.sum()), "changed": 0})
            pair["outside"], pair["changed"] = max(pair["outside"], int(moved[still].max(initial=0))), max(pair["changed"], int((moved > overlays.CHANGED).sum()))
    return view, found


def main() -> int:
    archive, character = pathlib.Path(sys.argv[1]).resolve(), sys.argv[2]
    pictures = chosen(sys.argv[3:])
    configure(archive, character, pictures)
    WORK.mkdir(parents=True, exist_ok=True)
    if "--score" not in sys.argv:
        render(archive, character, pictures)
    digests = digests_of(archive, character, pictures)
    check_rendered(character, inputs_of(archive, character, pictures))
    with concurrent.futures.ProcessPoolExecutor(4) as pool:
        display = dict(pool.map(score, [(archive, character, pictures, quality, view) for quality in edge.qualities(character) for view in reversed(edge.VIEWS)]))
        pairs = dict(pool.map(switches, [(archive, character, pictures, view) for view in edge.VIEWS]))
    person = pickle.loads((WORK / character / "person.pickle").read_bytes())
    people = {character: {"side": person["side"], "quality": person["lossy"], "bytes": {"new": real.only(person["bytes"]["new"], {"neutral", *pictures})}, "compression": study.compression_error(person, person["lossy"]), "prototype_mismatch": [], "delivery": {}, "faults": {}}}
    approved = {key: value for key, value in display.items() if key.rsplit("-", 1)[1] in real.APPROVED_VIEWS}
    extra = {key: value for key, value in display.items() if key not in approved}
    failures = judge(approved, people, digests)
    failures += [f"{view} {pair} 切換時臉部以外改變 {row['outside']} 階" for view, rows in pairs.items() for pair, row in rows.items() if row["outside"] > study.DISPLAY_LIMITS["switch"]]
    baseline, granted, details = approved_places(digests), load_batch_baseline(digests), []
    for value in approved.values():
        measured, grown, before = edge.expand(value["anomalies"]), edge.expand(value["grown"]), edge.expand(value["before"])
        for where, found in measured.items():
            kind = "added" if where in baseline["added"] else "noise"
            individually = where in granted["noise"] or where in granted["added"]
            if individually or edge.exceeds(found, baseline[kind].get(where)):
                neutral = "|".join([*where.split("|")[:4], "neutral", *where.split("|")[5:]])
                details.append({"where": where, "value": found, "approved": baseline[kind].get(where), "individually_approved": individually, "neutral_measured": measured.get(neutral), "neutral_approved": baseline["added"].get(neutral, baseline["noise"].get(neutral)), "added_by_overlay": where in grown, "old_mask": before.get(where)})
    report = edge.finite({"note": "表情與立繪都是真實素材（REAL），畫面是桌面模擬。手機 PENDING DEVICE VALIDATION。", "pictures": pictures, "sha256": digests, "characters": people, "display": approved, "display_without_baseline": extra, "switches": pairs, "failures": failures, "places": details})
    (WORK / "results.json").write_text(json.dumps(report, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    print(*failures or ["全部符合，反例全部抓到"], sep="\n")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
