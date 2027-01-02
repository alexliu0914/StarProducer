#!/usr/bin/env python3
"""以正式的畫面門檻量一位藝人的整批真實表情，以及任意兩種表情之間的切換。

量測、門檻與既有的異常基準全部沿用 edge_acceptance.py 與 real_acceptance.py。**不寫入任何基準，超過就列為不符，交由人決定。**
畫面是桌面模擬，手機 PENDING DEVICE VALIDATION。1920×1080 沒有核准的基準，只列數值。
用法：python3 tools/art/experiments/batch_acceptance.py 美術分支解出的目錄 mu p14c/surprised p14h/happy p14h/confident p14h/tired p14h/disappointed [--score]
結果在 build/art/batch/results.json。約兩分鐘，需要 Pillow、numpy、Xvfb 與專案的 Godot
"""
from __future__ import annotations

import concurrent.futures
import itertools
import json
import pathlib
import pickle
import sys

import numpy as np
from PIL import Image

sys.path[:0] = [str(pathlib.Path(__file__).resolve().parent), str(pathlib.Path(__file__).resolve().parents[1])]
import edge_acceptance as edge  # noqa: E402
import overlay_acceptance as study  # noqa: E402
import overlays  # noqa: E402
import real_acceptance as real  # noqa: E402

WORK = overlays.ROOT / "build/art/batch"


def configure(archive: pathlib.Path, character: str, pictures: dict[str, str]) -> None:
    """每一個程序都要先呼叫。反例固定使用 surprised，沒有這張圖時以第一張代替，不列入結果。"""
    real.configure(archive)
    edge.WORK = WORK
    names = list(pictures)
    edge.FACES = dict.fromkeys(dict.fromkeys((*names, "surprised", "happy")))

    def picture(person: dict, name: str) -> np.ndarray:
        chosen = name if name in pictures else names[0]
        path = archive / pictures[chosen] / f"characters/{character}/default/{chosen}.png"
        foot = next(record["bodies"][f"char_{character}_default_body"]["foot"] for record in overlays.load_sets()["sets"] if f"char_{character}_default_body" in record["bodies"])
        result = overlays.to_canvas(Image.open(path), foot)
        if not np.array_equal(result[..., 3], person["base"][..., 3]):
            raise SystemExit(f"{path} 的 Alpha 與立繪不同")
        return result

    edge.simulate = picture


def render(archive: pathlib.Path, character: str, pictures: dict[str, str]) -> None:
    configure(archive, character, pictures)
    edge.render(character, archive)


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
    pictures = {name: batch for batch, name in (item.split("/") for item in sys.argv[3:] if not item.startswith("--"))}
    configure(archive, character, pictures)
    WORK.mkdir(parents=True, exist_ok=True)
    if "--score" not in sys.argv:
        render(archive, character, pictures)
    with concurrent.futures.ProcessPoolExecutor(4) as pool:
        display = dict(pool.map(score, [(archive, character, pictures, quality, view) for quality in edge.qualities(character) for view in reversed(edge.VIEWS)]))
        pairs = dict(pool.map(switches, [(archive, character, pictures, view) for view in edge.VIEWS]))
    person = pickle.loads((WORK / character / "person.pickle").read_bytes())
    people = {character: {"side": person["side"], "quality": person["lossy"], "bytes": {"new": real.only(person["bytes"]["new"], {"neutral", *pictures})}, "compression": study.compression_error(person, person["lossy"]), "prototype_mismatch": [], "delivery": {}, "faults": {}}}
    approved = {key: value for key, value in display.items() if key.rsplit("-", 1)[1] in real.APPROVED_VIEWS}
    extra = {key: value for key, value in display.items() if key not in approved}
    failures = real.judge(approved, people)
    failures += [f"{view} {pair} 切換時臉部以外改變 {row['outside']} 階" for view, rows in pairs.items() for pair, row in rows.items() if row["outside"] > study.DISPLAY_LIMITS["switch"]]
    baseline = edge.load_baseline()
    details = []
    for key, value in approved.items():
        grown, before = edge.expand(value["grown"]), edge.expand(value["before"])
        known = baseline["noise"] | baseline["added"] | real.load_real_baseline()
        for where, found in edge.expand(value["anomalies"]).items():
            if edge.exceeds(found, known.get(where)):
                neutral = "|".join([*where.split("|")[:4], "neutral", *where.split("|")[5:]])
                details.append({"where": where, "value": found, "approved": known.get(where), "neutral_measured": edge.expand(value["anomalies"]).get(neutral), "neutral_approved": known.get(neutral), "added_by_overlay": where in grown, "old_mask": before.get(where)})
    report = edge.finite({"note": "表情與立繪都是真實素材（REAL），畫面是桌面模擬。手機 PENDING DEVICE VALIDATION。", "pictures": pictures, "characters": people, "display": approved, "display_without_baseline": extra, "switches": pairs, "failures": failures, "new_places": details})
    (WORK / "results.json").write_text(json.dumps(report, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    print(*failures or ["全部符合，反例全部抓到"], sep="\n")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
