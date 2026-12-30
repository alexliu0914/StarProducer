#!/usr/bin/env python3
"""盤點自動對齊後的五官殘影：同一張交付圖，比較 ART-OPT-004 與現在的合成。需要 Pillow 與 numpy，約四分鐘。

殘影是成品與「臉部輪廓內完整換上交付圖」相差超過 12 階的像素，2026-12-30 核准所有藝人一律為 0。
另外列出完整換上時與模擬原圖的差，那是縮放與旋轉取樣的誤差，不是殘影，不列入判定。
表情與變形全部是**模擬素材**（SIMULATED）。唐心妍與周以辰的立繪在美術分支，要指定解出的目錄。
用法：python3 tools/art/experiments/ghost_inventory.py 目錄 [--pictures]，--pictures 只重畫比較圖。結果在 docs/images/art-opt-006/
"""
from __future__ import annotations

import concurrent.futures
import json
import pathlib
import sys

import numpy as np
from PIL import Image

sys.path[:0] = [str(pathlib.Path(__file__).resolve().parent), str(pathlib.Path(__file__).resolve().parents[1])]
import align_expression as study  # noqa: E402
import delivery_checks as checks  # noqa: E402
import delivery_rehearsal as rehearsal  # noqa: E402
import edge_acceptance  # noqa: E402
import legacy_overlay  # noqa: E402
import overlays  # noqa: E402
import trial_artists  # noqa: E402
from edge_acceptance import LABELS  # noqa: E402
from compression_sheets import HEAT_GAIN, TILE, sheet  # noqa: E402

OUT = checks.ROOT / "docs/images/art-opt-006"
# 名稱: (說明, 平移 x、平移 y、縮放、旋轉)
MOVES = {"shift": ("平移 5 px", (5, 0, 1, 0)), "fraction": ("平移 3.4 px", (3.4, 1.2, 1, 0)), "combined": ("平移、縮小與旋轉", (7.3, -4.6, 0.985, 1.5))}
ALIGNED = (("mu/growth2", "smile"), ("mu/growth3", "happy"), ("yuan/growth2", "confident"))
SHOWN = {"tang-troubled-shift": "唐心妍　為難", "tang-surprised-shift": "唐心妍　驚訝", "zhou-troubled-shift": "周以辰　為難", "zhou-surprised-shift": "周以辰　驚訝",
         "mu-surprised-shift": "江沐禾　驚訝", "yuan-surprised-shift": "許知遠　驚訝", "rehearsal-mu/growth3-happy": "004B 演練\n江沐禾　開心", "case-mu-watermark": "004 案例\n江沐禾　驚訝"}


def body_of(character: str, archive: pathlib.Path) -> checks.Body:
    name = f"{character}/default"
    trials = trial_artists.load()
    sets = {"sets": [trial_artists.as_set(name, trials[name], archive)]} if name in trials else overlays.load_sets()
    return checks.registered_bodies(sets)[checks.body_id(name)]


def moved(pixels: np.ndarray, face: tuple, change: tuple) -> np.ndarray:
    dx, dy, scale, rotation = change
    if (dy, scale, rotation) == (0, 1, 0):
        return np.roll(pixels, dx, axis=1)
    planes = np.dstack([pixels[..., :3] * (pixels[..., 3:].astype(np.float32) / 255), pixels[..., 3].astype(np.float32) / 255]).astype(np.float32)
    transform = study.similarity(face, dx, dy, scale, rotation).inverse()
    return study.to_pixels(np.dstack([study.resample_sharp(planes[..., channel], transform, (0, 0, pixels.shape[1], pixels.shape[0]), 2) for channel in range(4)]))


def prepare(task: tuple) -> tuple[str, np.ndarray, np.ndarray, np.ndarray | None, tuple, tuple]:
    """說明、立繪、交付圖、模擬原圖、對齊時不看的矩形與臉部輪廓。"""
    kind, first, second, archive = task[:4]
    if kind == "case":
        sources = study.approved()
        delivery, _ = study.simulate(sources, first, second)
        change = study.CASES[second][2]
        known = not change.keys() & {"mirrored", "other", "unchanged", "face_moved", "mouth_moved"}
        return study.CASES[second][0], sources[first], delivery, study.expression_of(sources[first], first, study.SIMULATED_EXPRESSION[first]) if known else None, study.FACES[first], study.OUTLINES[first]
    if kind == "rehearsal":
        source = first.split("/")[0]
        return {"shifted": "平移 5 px", "earring": "耳環被塗掉", "clothes": "衣服換色"}[rehearsal.FAULTS[first, second][0]], rehearsal.base_of(first), rehearsal.picture(first, second), rehearsal.expression_of(first, second), study.FACES[source], study.OUTLINES[source]
    body = body_of(first, archive)
    prepared = checks.Prepared.load(body)
    person = edge_acceptance.load(first, archive)
    full = overlays.target(prepared.canvas, edge_acceptance.simulate(person, second), prepared.face)
    dx, dy = body.offset
    # 臉部離畫布邊緣很遠，只需要把臉部輪廓以內搬回原圖座標。
    truth, (rows, columns) = prepared.source.copy(), np.nonzero(prepared.face)
    truth[rows - dy, columns - dx, :3] = full[rows, columns, :3]
    label, change = MOVES[task[4]]
    return label, prepared.source, moved(truth, body.alignment_box, change), truth, body.alignment_box, body.outline


def name_of(task: tuple) -> str:
    return "-".join((*task[1:3], task[4]) if task[0] == "grid" else task[:3])


def run(task: tuple) -> tuple[str, dict, list[np.ndarray] | None]:
    label, base, delivery, truth, face, points = prepare(task)
    result = study.analyse(base, delivery, face, points)
    allowed, pixels = result["allowed"], result["face_pixels"]
    old = study.compose(base, pixels, legacy_overlay.alignment_mask(base[..., 3], allowed))
    ghosts = {"old": study.ghost_of(base, pixels, old, allowed), "new": result["measured"]["ghost"]}
    others = [item["code"] for item in study.judge(result["measured"]) if item["code"] != "ghost"]
    row = {"group": task[0], "label": label, "other_reasons": sorted(set(others)), "ghost": {name: [value["pixels"], round(value["max"], 1)] for name, value in ghosts.items()}}
    # 對齊後的圖在正式流程一律需人工確認。其他項目已經退件的，與殘影無關。
    row["before"] = "reject" if others else "review"
    row["standard"] = "reject" if others or ghosts["old"]["pixels"] else "review"
    row["after"] = "reject" if others or ghosts["new"]["pixels"] else "review"
    correct = study.compose(base, pixels, np.where(allowed, 255, 0).astype(np.uint8))
    if truth is not None:
        gap = np.where(allowed, study.visible_gap(correct, truth, base[..., 3]), 0)
        row["sampling"] = [int((gap > study.CHANGED).sum()), round(float(gap.max()), 1)]
    name = name_of(task)
    if name not in SHOWN:
        return name, row, None
    left, top = (min(x for x, _ in points) + max(x for x, _ in points)) // 2 - 64, (min(y for _, y in points) + max(y for _, y in points)) // 2 - 72
    near = np.s_[max(0, top):max(0, top) + 144, left:left + 144]
    shown = [study.eight_bit(study.on_grey(study.premultiply(image)))[near] for image in (base, correct, old, result["composite"])]
    return name, row, [*shown, study.heat(shown[1], shown[2]), study.heat(shown[1], shown[3])]


def summary(rows: dict[str, dict]) -> dict:
    """各組由人工確認變成退件的張數，以及修正後剩下的。"""
    result = {}
    for name, row in rows.items():
        group = name.split("-")[0] if row["group"] == "grid" else row["group"]
        found = result.setdefault(group, {"pictures": 0, "flipped": 0, "flipped_after": 0, "worst_old": [0, 0.0], "worst_new": [0, 0.0]})
        found["pictures"] += 1
        found["flipped"] += row["before"] == "review" and row["standard"] == "reject"
        found["flipped_after"] += row["before"] == "review" and row["after"] == "reject"
        if row["before"] == "review":
            for scheme in ("old", "new"):
                found[f"worst_{scheme}"] = [max(pair) for pair in zip(found[f"worst_{scheme}"], row["ghost"][scheme])]
    return result


def listing(report: dict) -> str:
    """由人工確認變成退件的完整清單。"""
    groups = {**edge_acceptance.NAMES, "case": "ART-OPT-004 的對齊案例", "rehearsal": "ART-OPT-004B 的演練"}
    found = report["summary"]
    lines = ["# 五官殘影盤點", "由 `tools/art/experiments/ghost_inventory.py` 產生。**表情與變形都是模擬（SIMULATED）**，立繪是核准的真實素材。", "",
             f"標準：與正確的重組畫面相差超過 {report['limit']['levels']} 階的像素必須是 {report['limit']['pixels']}。對齊後的圖原本一律需人工確認，下列圖片依標準應退件。", "",
             "**原因都相同**：ART-OPT-004 的合成在臉部輪廓內側一律與立繪混合，並避開半透明的邊緣，靠近輪廓的眉、眼、嘴因此留下原本的五官。改為有改變的地方完整換上之後，全部降為 0。", "",
             "「其他差異」是完整換上之後與模擬原圖仍差超過 12 階的像素，與殘影無關，不列入判定。大多來自縮放、旋轉或不足一個像素的平移；模糊與雜訊的案例則是交付圖本身就不同。空白代表沒有可以比較的模擬原圖。", "", "![比較圖](ghost-inventory.jpg)", "",
             "|組別|張數|應退件|修正後應退件|", "|---|---:|---:|---:|"]
    lines += [f"|{label}|{found[key]['pictures']}|{found[key]['flipped']}|{found[key]['flipped_after']}|" for key, label in groups.items()]
    for key, label in groups.items():
        lines += ["", f"## {label}", "|圖片|變形|舊的殘影|最大色差|修正後|其他差異|", "|---|---|---:|---:|---:|---:|"]
        for name, row in report["rows"].items():
            if (name.split("-")[0] if row["group"] == "grid" else row["group"]) != key or (row["before"], row["standard"]) != ("review", "reject"):
                continue
            part = name.split("-", 1)[1]
            shown = LABELS[part.split("-")[0]] if row["group"] == "grid" else part
            (old, worst), (new, _) = row["ghost"]["old"], row["ghost"]["new"]
            sampling = f"{row['sampling'][0]} 像素" if "sampling" in row else ""
            lines.append(f"|{shown}|{row['label']}|{old} 像素|{worst:.0f} 階|{new}|{sampling}|")
    return "\n".join(lines) + "\n"


def main() -> int:
    archive = pathlib.Path(sys.argv[1]).resolve()
    tasks = [("grid", character, expression, archive, move) for character in edge_acceptance.NAMES for expression in overlays.EXPRESSIONS[1:] for move in MOVES]
    tasks += [("case", character, case, archive) for case in study.CASES for character in study.FACES] + [("rehearsal", body, name, archive) for body, name in ALIGNED]
    if "--pictures" in sys.argv:
        tasks = [task for task in tasks if name_of(task) in SHOWN]
    rows, tiles = {}, {}
    with concurrent.futures.ProcessPoolExecutor(4) as pool:
        for name, row, pictures in pool.map(run, tasks):
            rows[name] = row
            if pictures:
                tiles[name] = pictures
    OUT.mkdir(parents=True, exist_ok=True)
    captions = []
    for name, label in SHOWN.items():
        (old, worst), (new, _) = (rows[name]["ghost"][scheme] for scheme in ("old", "new"))
        captions.append((f"{label}\n{rows[name]['label']}\n舊 {old} 像素\n最大 {worst:.0f} 階\n新 {new} 像素\n\n模擬表情\n非正式美術", [Image.fromarray(tile).resize((TILE, TILE), Image.Resampling.NEAREST) for tile in tiles[name]]))
    sheet(captions, ["立繪（普通）", "正確的重組", "舊的合成", "新的合成", f"舊的殘影 {HEAT_GAIN} 倍", f"新的殘影 {HEAT_GAIN} 倍"], OUT / "ghost-inventory.jpg")
    if "--pictures" in sys.argv:
        return 0
    report = {"note": "SIMULATED：立繪是核准的真實素材，表情與變形都是模擬，不是正式美術。ghost 為 [像素數, 最大色差]，sampling 是取樣誤差，不是殘影。",
              "limit": {"levels": study.CHANGED, "pixels": study.LIMITS["ghost_pixels"]}, "summary": summary(rows), "rows": rows}
    (OUT / "ghost-inventory.json").write_text(json.dumps(study.finite(report), ensure_ascii=False, separators=(",", ":")) + "\n", encoding="utf-8")
    (OUT / "ghost-inventory.md").write_text(listing(report), encoding="utf-8")
    print(json.dumps(report["summary"], ensure_ascii=False, indent=1))
    left = [name for name, row in rows.items() if row["before"] == "review" and row["after"] == "reject"]
    print(f"{len(rows)} 張。修正後仍有殘影：{'、'.join(left) or '沒有'}")
    return 1 if left else 0


if __name__ == "__main__":
    sys.exit(main())
