#!/usr/bin/env python3
"""以四張核准的真實表情執行正式的畫面驗收。ART-OPT-008A。

量測、門檻與 806 個既有異常的基準全部沿用 edge_acceptance.py，只把模擬的表情換成真實的交付圖。
真實表情另外核准的 27 個位置在 noise_baseline_real.json，綁定四張圖的 SHA-256，只有這裡使用。**不寫入任何基準，超過就列為不符，交由人決定。**
edge_acceptance.py 的反例固定使用 surprised、比較圖使用 happy，因此這兩個名稱也放同一張真實表情，結果只留下 neutral 與真正的表情。
1920×1080 沒有核准的基準，數值另外列出供審查，不算通過也不算失敗。畫面是桌面模擬，手機 PENDING DEVICE VALIDATION。
用法：python3 tools/art/experiments/real_acceptance.py 美術分支解出的目錄 [--score]，約四分鐘，需要 Pillow、numpy、Xvfb 與專案的 Godot
"""
from __future__ import annotations

import concurrent.futures
import json
import pathlib
import pickle
import sys

import numpy as np
from PIL import Image

sys.path[:0] = [str(pathlib.Path(__file__).resolve().parent), str(pathlib.Path(__file__).resolve().parents[1])]
import build_expression_demo as demo  # noqa: E402
import edge_acceptance as edge  # noqa: E402
import overlay_acceptance as study  # noqa: E402
import overlays  # noqa: E402

FIGURES = {figure["character"]: figure for figure in demo.materials()["figures"]}
APPROVED_VIEWS = edge.VIEWS
REAL_BASELINE = demo.ROOT / "tools/art/noise_baseline_real.json"
RESULTS = demo.ROOT / "docs/images/art-opt-008a/real-acceptance-results.json"
# 名稱: render.gd 的畫面大小、立繪高度、定位點與對應到立繪的位置，與 full720、bust720 等比例。
NEW_VIEWS = {"full1080": '[Vector2(1920, 1080), 705.0, Vector2(0.615, 0.825), Vector2(0.5, 0.9635)]', "bust1080": '[Vector2(1920, 1080), 2430.9, Vector2(0.6137, 0.4391), Vector2(0.5478, 0.1462)]'}


class Project(edge.Project):
    def __init__(self, character: str) -> None:
        super().__init__(character)
        path = self.folder / "render.gd"
        text, start = path.read_text(encoding="utf-8"), "const VIEWS: Dictionary[String, Array] = {\n"
        if text.count(start) != 1:
            raise SystemExit("render.gd 的 VIEWS 改變了")
        path.write_text(text.replace(start, start + "".join(f'\t"{name}": {view},\n' for name, view in NEW_VIEWS.items())), encoding="utf-8")


def configure(archive: pathlib.Path) -> None:
    """每一個程序都要先呼叫。"""
    edge.WORK = demo.ROOT / "build/art/real"
    edge.VIEWS = (*APPROVED_VIEWS, *NEW_VIEWS)
    edge.Project = Project
    edge.simulate = lambda person, name: real_picture(person["source"], person["base"], archive)


def real_picture(source: str, base: np.ndarray, archive: pathlib.Path) -> np.ndarray:
    """交付圖平移到遊戲畫布。Alpha 沿用立繪，正式驗收已確認兩者相同。"""
    character = next(name for name in FIGURES if f"characters/{name}" in source)
    figure = FIGURES[character]
    demo.check_records(demo.materials())
    path = archive / figure["batch"] / f"characters/{character}/default/{figure['expression']}.png"
    if edge.hashlib.sha256(path.read_bytes()).hexdigest() != figure["sha256"]:
        raise SystemExit(f"{path} 不是核准的檔案")
    foot = next((record["bodies"][f"char_{character}_default_body"]["foot"] for record in overlays.load_sets()["sets"] if f"char_{character}_default_body" in record["bodies"]), None)
    if foot is None:
        foot = json.loads(edge.PROPOSALS.read_text(encoding="utf-8"))["bodies"][f"{character}/default"]["foot"]
    result = overlays.to_canvas(Image.open(path), foot)
    if not np.array_equal(result[..., 3], base[..., 3]):
        raise SystemExit(f"{character} 的 Alpha 與立繪不同")
    return result


def names_of(character: str) -> set[str]:
    return {"neutral", FIGURES[character]["expression"]}


def render(character: str, archive: pathlib.Path) -> None:
    configure(archive)
    edge.FACES = dict.fromkeys(dict.fromkeys((FIGURES[character]["expression"], "surprised", "happy")))
    # edge_acceptance.load() 以 characters/<ID> 與 characters/<ID>-neutral 辨認，兩種路徑都含有角色 ID。
    edge.render(character, archive)


def only(values: dict, names: set[str]) -> dict:
    return {name: value for name, value in values.items() if name in names}


def score(task: tuple[str, str, str, pathlib.Path]) -> tuple[str, dict]:
    character, quality, view, archive = task
    configure(archive)
    key, result = edge.score((character, quality, view))
    names = names_of(character)
    for scheme in ("new", "old", "imported_new", "imported_old"):
        result[scheme] = only(result[scheme], names)
    for kind in ("anomalies", "grown", "before"):
        places = {place: {value: [name for name in found if name in names] for value, found in values.items() if found != "*"} | {value: found for value, found in values.items() if found == "*"} for place, values in result[kind].items()}
        result[kind] = {place: kept for place, values in places.items() if (kept := {value: found for value, found in values.items() if found})}
    return key, result


def load_real_baseline(path: pathlib.Path = REAL_BASELINE) -> dict[str, float]:
    """真實表情另外核准的位置。只適用於登記的檔案、原有的五種尺寸，而且不可放寬或重複既有的基準。"""
    data = json.loads(path.read_text(encoding="utf-8"))
    if data["schema"] != 1 or data["figures"] != {name: {"expression": figure["expression"], "sha256": figure["sha256"]} for name, figure in FIGURES.items()}:
        raise ValueError(f"{path.name} 不屬於現在這四張圖，要重新審查")
    found, shared = edge.expand(data["noise"]), edge.load_baseline()
    for where, value in found.items():
        character, quality, view, source, expression, _, _, _, measure = where.split("|")
        limit = study.DISPLAY_LIMITS["edge_offset" if measure == "偏移" else "edge_jump"]
        if character not in FIGURES or (quality, expression) != (edge.qualities(character)[1], FIGURES[character]["expression"]) or view not in APPROVED_VIEWS or source not in (*edge.BACKGROUNDS, "匯入檔"):
            raise ValueError(f"{where} 不是這四張圖在核准尺寸的位置")
        if abs(value) <= limit or where in shared["added"] or not edge.exceeds(value, shared["noise"].get(where)):
            raise ValueError(f"{where} 不需要另外登記")
    return found


def judge(approved: dict, people: dict) -> list[str]:
    """既有的判定，加上真實表情另外核准的位置。"""
    baseline = edge.load_baseline()
    failures = edge.verdict({"display": approved, "characters": people}, baseline | {"noise": baseline["noise"] | load_real_baseline()})
    return failures + [f"{edge.NAMES[name]} 臉部 {person['compression']['psnr']:.2f} dB" for name, person in people.items() if not study.compression_passes(person["compression"])]


def person_report(character: str, archive: pathlib.Path) -> dict:
    configure(archive)
    person = pickle.loads((edge.WORK / character / "person.pickle").read_bytes())
    return {"side": person["side"], "quality": person["lossy"], "bytes": {"new": only(person["bytes"]["new"], names_of(character))}, "compression": study.compression_error(person, person["lossy"]), "prototype_mismatch": [], "delivery": {}, "faults": {}}


def main() -> int:
    archive = pathlib.Path(sys.argv[1]).resolve()
    configure(archive)
    edge.WORK.mkdir(parents=True, exist_ok=True)
    with concurrent.futures.ProcessPoolExecutor(4) as pool:
        if "--score" not in sys.argv:
            list(pool.map(render, FIGURES, [archive] * 4))
        tasks = [(character, quality, view, archive) for character in FIGURES for quality in edge.qualities(character) for view in reversed(edge.VIEWS)]
        display = dict(pool.map(score, tasks))
        people = dict(zip(FIGURES, pool.map(person_report, FIGURES, [archive] * 4)))
    approved = {key: value for key, value in display.items() if key.rsplit("-", 1)[1] in APPROVED_VIEWS}
    extra = {key: value for key, value in display.items() if key not in approved}
    failures = judge(approved, people)
    counted = {name: sum(len(edge.expand(value["anomalies"])) for key, value in approved.items() if key.startswith(name)) for name in FIGURES}
    report = edge.finite({"note": "表情與立繪都是真實素材（REAL），畫面是桌面模擬。手機 PENDING DEVICE VALIDATION。", "figures": {name: figure["sha256"] for name, figure in FIGURES.items()}, "characters": people,
                          "display": approved, "display_without_baseline": extra, "known_anomalies": counted, "failures": failures})
    (edge.WORK / "results.json").write_text(json.dumps(report, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    RESULTS.write_text(json.dumps(report, ensure_ascii=False, separators=(",", ":")) + "\n", encoding="utf-8")
    used = {where for value in approved.values() for where in edge.expand(value["anomalies"])}
    print("既有門檻與基準（五種尺寸、四種背景）：", *failures or ["全部符合，反例全部抓到"], sep="\n")
    print("另外核准的位置，這次量到", len(used & set(load_real_baseline())), "個，共", len(load_real_baseline()), "個")
    print("在基準之內的既有異常：", {edge.NAMES[name]: count for name, count in counted.items()})
    print("1920×1080 沒有基準，超過一般門檻的位置供審查：")
    for key, value in extra.items():
        for where, found in edge.expand(value["anomalies"]).items():
            print(f"  {where} {found}")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
