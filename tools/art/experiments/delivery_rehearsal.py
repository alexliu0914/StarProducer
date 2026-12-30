#!/usr/bin/env python3
"""整批驗收的全規模演練：四位藝人、五套服裝、九種表情。需要 Pillow 與 numpy，約兩分鐘。

全部是**模擬素材**：以江沐禾與許知遠核准的立繪，改變衣服顏色並水平翻轉，代替另外兩位與其他服裝；表情以位移產生。
它們不是美術，也不可放進遊戲，只用來確認工具在完整規模下可以執行，而且每一種已知的錯誤都落在預期的結果。
用法：python3 tools/art/experiments/delivery_rehearsal.py，結果在 build/art/rehearsal/
"""
from __future__ import annotations

import concurrent.futures
import hashlib
import json
import pathlib
import shutil
import sys
import time

import numpy as np
from PIL import Image

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1]))
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
import accept_delivery  # noqa: E402
import align_expression as study  # noqa: E402
import delivery_checks as checks  # noqa: E402
import overlays  # noqa: E402
from layering import CHARACTERS, warp  # noqa: E402
from overlay_acceptance import FACES  # noqa: E402

WORK = checks.ROOT / "build/art/rehearsal"
# ART-OPT-004B 當時的結果保留在 docs/images/art-opt-004b，不再覆寫。
EVIDENCE = checks.ROOT / "docs/images/art-opt-006"
# 角色: (代替用的核准立繪, 是否翻轉)。翻轉同時確認座標不依賴朝向。
STAND_IN = {"mu": ("mu", False), "yuan": ("yuan", False), "tang": ("mu", True), "zhou": ("yuan", True)}
# 已知的錯誤與預期的結果。沒有列出的表情都應該是「符合」。
FAULTS = {
    ("mu/growth2", "smile"): ("shifted", "review"), ("mu/growth3", "happy"): ("earring", "review"), ("mu/growth4", "tired"): ("mirrored", "reject"),
    ("yuan/growth2", "confident"): ("clothes", "review"), ("yuan/growth3", "smile"): ("tilted", "reject"), ("tang/growth2", "surprised"): ("missing", "missing"),
    ("tang/growth3", "troubled"): ("copied", "reject"), ("tang/growth4", "happy"): ("checksum", "reject"), ("zhou/growth2", "tired"): ("unchanged", "review"),
    ("zhou/growth3", "determined"): ("smaller", "reject"), ("zhou/growth5", "reference"): ("lowered", "reject"), ("tang/growth5", "reference"): ("cropped", "reject"),
}


def base_of(body: str) -> np.ndarray:
    """衣服依服裝改變顏色，頭部以下才開始，因此每套都是不同的立繪。"""
    character, outfit = body.split("/")
    source, flipped = STAND_IN[character]
    pixels = study.approved()[source].copy()
    turn = [record["id"] for record in checks.load_roster()["outfits"]].index(outfit) + (5 if flipped else 0)
    # 第一套不能與核准的原圖相同，否則會被當成重複交付。
    below = pixels[300:, :, :3].astype(np.int16)
    pixels[300:, :, :3] = np.clip(below + np.array([12 * turn + 4, -7 * turn, 9 * (turn % 3)]), 0, 255)
    return pixels[:, ::-1].copy() if flipped else pixels


def expression_of(body: str, name: str) -> np.ndarray:
    source, flipped = STAND_IN[body.split("/")[0]]
    base = base_of(body)
    upright = base[:, ::-1] if flipped else base
    record = next(item for item in checks.registered_bodies(overlays.load_sets()).values() if item.name.split("_")[1] == source)
    features = {part: (cx - record.offset[0], cy - record.offset[1], rx, ry) for part, (cx, cy, rx, ry) in CHARACTERS[source].items()}
    inside = study.inside_outline(record.outline, base.shape[:2])
    result = np.where(inside[..., None], warp(upright, features, FACES[name]), upright)
    return result[:, ::-1].copy() if flipped else result


def picture(body: str, name: str) -> np.ndarray | None:
    fault = FAULTS.get((body, name), ("", ""))[0]
    if name == checks.REFERENCE:
        pixels = base_of(body)
        if fault == "lowered":
            # 與唐心妍 V2 相同的情況：構圖較小，頭頂過低而鞋底過高。
            small = Image.fromarray(pixels).resize((900, 1350), Image.Resampling.LANCZOS)
            canvas = Image.new("RGBA", checks.SIZE)
            canvas.paste(small, (62, 100))
            return np.asarray(canvas)
        if fault == "cropped":
            pixels[1480:] = 0
        return pixels
    if fault == "missing":
        return None
    if fault == "unchanged":
        pixels = base_of(body).copy()
        # 改變一個看不出來的像素，檔案才不會與立繪相同。
        pixels[150, 512, 0] ^= 1
        return pixels
    pixels = expression_of(body, "disappointed" if fault == "copied" else name)
    source = STAND_IN[body.split("/")[0]][0]
    if fault == "copied":
        pixels[150, 512, 0] ^= 1
    if fault == "shifted":
        pixels = np.roll(pixels, 5, axis=1)
    if fault == "earring":
        pixels = study.spoil(pixels, source, "ear")
    if fault == "mirrored":
        pixels = pixels[:, ::-1].copy()
    if fault == "clothes":
        pixels[400:, :, :3] = pixels[400:, :, 2::-1]
    if fault == "tilted":
        planes = np.dstack([pixels[..., :3] * (pixels[..., 3:].astype(np.float32) / 255), pixels[..., 3].astype(np.float32) / 255]).astype(np.float32)
        pixels = study.to_pixels(study.tilt(planes, study.FACES[source], 3))
    if fault == "smaller":
        pixels = np.asarray(Image.fromarray(pixels).resize((512, 768)))
    return pixels


def make(task: tuple[str, str]) -> tuple[str, str] | None:
    body, name = task
    pixels = picture(body, name)
    if pixels is None:
        return None
    path = WORK / "batch/characters" / body / f"{name}.png"
    path.parent.mkdir(parents=True, exist_ok=True)
    Image.fromarray(pixels).save(path, compress_level=1)
    digest = hashlib.sha256(path.read_bytes()).hexdigest()
    return path.relative_to(WORK / "batch").as_posix(), "0" * 64 if FAULTS.get(task, ("",))[0] == "checksum" else digest


def registry(bodies: list[str]) -> tuple[dict, dict]:
    """二十套服裝的設定與清單。翻轉的一組，座標也要翻轉。"""
    real = overlays.load_sets()
    manifest = json.loads(overlays.MANIFEST.read_text(encoding="utf-8"))["assets"]
    sets, assets = [], []
    for body in bodies:
        source, flipped = STAND_IN[body.split("/")[0]]
        name = f"char_{source}_default_body"
        record = next(item for item in real["sets"] if name in item["bodies"])
        area, face, foot, features = record["patch"], record["face"], record["bodies"][name]["foot"], record["features"]
        asset = dict(next(item for item in manifest if item["id"] == name))
        if flipped:
            width = overlays.CANVAS[0]
            area, face, foot = [width - area[0] - area[2], *area[1:]], [[width - 1 - x, y] for x, y in face], [checks.SIZE[0] - foot[0], foot[1]]
            # 翻轉後左右的五官也要對調。
            names = {"brow_l": "brow_r", "brow_r": "brow_l", "eye_l": "eye_r", "eye_r": "eye_l", "mouth": "mouth"}
            features = {key: [width - features[other][2], features[other][1], width - features[other][0], features[other][3]] for key, other in names.items()}
            asset["face"] = [1 - asset["face"][0] - asset["face"][2], *asset["face"][1:]]
        reference = str(WORK / "approved" / f"{body.replace('/', '-')}.png")
        sets.append({"id": body.replace("/", "_"), "patch": area, "face": face, "features": features, "patches": [], "full": {}, "bodies": {checks.body_id(body): {"reference": reference, "foot": foot}}})
        assets.append(asset | {"id": checks.body_id(body)})
    return real | {"sets": sets}, {"assets": assets}


def main() -> int:
    started = time.monotonic()
    shutil.rmtree(WORK, ignore_errors=True)
    (WORK / "approved").mkdir(parents=True)
    (checks.ROOT / "build/.gdignore").touch()
    roster = checks.load_roster()
    bodies = [f"{character['id']}/{outfit['id']}" for character in roster["characters"] for outfit in roster["outfits"]]
    for body in bodies:
        Image.fromarray(base_of(body)).save(WORK / "approved" / f"{body.replace('/', '-')}.png", compress_level=1)
    sets, manifest = registry(bodies)
    for name, data in (("sets", sets), ("manifest", manifest)):
        (WORK / f"{name}.json").write_text(json.dumps(data, ensure_ascii=False), encoding="utf-8")
    with concurrent.futures.ProcessPoolExecutor(4) as pool:
        sums = [entry for entry in pool.map(make, [(body, name) for body in bodies for name in (checks.REFERENCE, *overlays.EXPRESSIONS[1:])]) if entry]
    (WORK / "batch/SHA256SUMS").write_text("".join(f"{digest}  {name}\n" for name, digest in sums), encoding="utf-8")
    (WORK / "batch/delivery.json").write_text(json.dumps({"simulated": True, "note": "全規模演練"}, ensure_ascii=False), encoding="utf-8")
    prepared = time.monotonic()
    report = accept_delivery.run(WORK / "batch", WORK / "result", roster=roster, sets=overlays.load_sets(WORK / "sets.json", WORK / "manifest.json"))
    items = {(item["body"], item["name"]): item for item in report["items"]}
    wrong = []
    for body in bodies:
        for name in (checks.REFERENCE, *overlays.EXPRESSIONS[1:]):
            fault, expected = FAULTS.get((body, name), ("", "pass"))
            item = items.get((body, name))
            actual = item["decision"] if item else "missing"
            # 交付的基礎立繪與登記的不同時，同一套的表情沒有可靠的依據。
            if name != checks.REFERENCE and (body, checks.REFERENCE) in FAULTS:
                expected = "waiting"
            # 看不出哪一個名稱才對，因此被複製的那一張也退件。
            if (body, name) == ("tang/growth3", "disappointed"):
                expected = "reject"
            if actual != expected:
                wrong.append(f"{body} {name} {fault}：預期 {expected}，實際 {actual}")
    worst = {level: max(item["values"]["recomposition"][level] for item in report["items"] if "recomposition" in item["values"]) for level in ("1", "2", "4", "8", "outside", "alpha", "ghost")}
    summary = {"note": accept_delivery.SIMULATED, "bodies": len(bodies), "pictures": len(report["items"]), "coverage": {key: report["coverage"][key] for key in ("total", "missing")},
               "decisions": {state: sum(item["decision"] == state for item in report["items"]) for state in ("pass", "review", "reject", "waiting")},
               "result": report["result"], "recomposition_worst": worst, "recomposed": sum("recomposition" in item["values"] for item in report["items"]),
               "aligned_ghost_worst": max(item["values"]["alignment"]["ghost"]["pixels"] for item in report["items"] if item["decision"] != "reject" and "alignment" in item["values"]),
               "faults": [{"body": body, "picture": name, "fault": fault, "decision": items[body, name]["decision"] if (body, name) in items else "missing",
                           "codes": sorted({note["code"] for note in items[body, name]["notes"] if note["level"] != "info"}) if (body, name) in items else []} for (body, name), (fault, _) in FAULTS.items()],
               "unexpected": wrong}
    EVIDENCE.mkdir(parents=True, exist_ok=True)
    (EVIDENCE / "rehearsal-results.json").write_text(json.dumps(summary, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    print(json.dumps(summary, ensure_ascii=False, indent=1))
    print(f"產生 {prepared - started:.0f} 秒，驗收 {time.monotonic() - prepared:.0f} 秒。與預期不符：{'、'.join(wrong) or '無'}")
    return 1 if wrong else 0


if __name__ == "__main__":
    sys.exit(main())
