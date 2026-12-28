#!/usr/bin/env python3
"""角色表情分層的技術驗證。比較整張立繪、局部臉部替換與獨立五官三種架構。

表情由核准的正式素材以位移產生，**只是模擬圖**，用來測試定位、透明度與接縫，不是美術，也不可放進遊戲。
在 build/art/layering/ 建立獨立的 Godot 專案，不碰正式的角色顯示系統。需要 Pillow、numpy、Xvfb 與專案的 Godot。
用法：python3 tools/art/experiments/layering.py
"""
from __future__ import annotations

import concurrent.futures
import json
import pathlib
import re
import shutil
import subprocess
import sys

import numpy as np
from PIL import Image, ImageFilter

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from compression import GODOT, LOSSLESS, LOSSY, PROJECT, ROOT, current_parameters, godot  # noqa: E402
from compare_image_quality import compare_pixels, finite  # noqa: E402
from compression_sheets import OUT, TILE, sheet  # noqa: E402

WORK = ROOT / "build/art/layering"
PATCH = (544, 176, 160, 160)
FEATHER = 10
# 五官中心與半徑，單位為立繪像素。
CHARACTERS = {
    "mu": {"brow_l": (584, 217, 16, 8), "brow_r": (636, 210, 22, 8), "eye_l": (585, 235, 17, 11), "eye_r": (641, 227, 18, 11), "mouth": (621, 282, 24, 13)},
    "yuan": {"brow_l": (590, 233, 20, 8), "brow_r": (641, 222, 20, 8), "eye_l": (593, 248, 17, 10), "eye_r": (646, 237, 17, 10), "mouth": (628, 297, 25, 13)},
}
# 眉毛上移、眼睛高度倍率、嘴角上揚、嘴部高度倍率。
EXPRESSIONS = {"neutral": (0, 1, 0, 1), "happy": (1.5, 0.85, 3, 1.1), "confident": (-1, 0.9, 2, 1), "tired": (-1.5, 0.65, -1, 0.95),
               "down": (1, 0.8, -3, 0.95), "surprised": (4, 1.25, 0, 1.45)}
# 名稱與所用的圖層種類。
SCHEMES = {
    "full": "",  # 方案 A，也是比較的基準
    "overlay": "patch",  # 方案 B：完整臉部替換區域，邊緣羽化
    "overlay_95": "patch",  # 立繪以品質 95 匯入，覆蓋圖維持無損
    "overlay_hard": "hard",  # 同上，矩形硬邊
    "overlay_ghost": "ghost",  # 只畫五官、其餘透明，直接疊在原圖上
    "overlay_drift": "driftpatch",  # 覆蓋圖整體亮了 DRIFT 階，羽化邊緣
    "overlay_hard_drift": "drifthard",
    "shader": "patch",  # 與 overlay 相同的圖，改由著色器混合
    "bake": "patch",  # 與 overlay 相同的圖，先在記憶體合成一張
    "parts": "part",  # 方案 C：五個圖層，每塊含周圍皮膚
    "parts_unaligned": "loose",  # 同上，但圖層的位置與大小沒有對齊 16 像素
    "parts_thin": "thin",  # 每塊只有五官，疊在原圖上
    "parts_thin_clean": "thin",  # 每塊只有五官，疊在模擬的乾淨基底上
}
DRIFT = 6


def warp(pixels: np.ndarray, features: dict, settings: tuple) -> np.ndarray:
    """平滑位移五官附近的像素，範圍外完全不動。"""
    lift, eye, curve, mouth = settings
    height, width = pixels.shape[:2]
    y, x = np.mgrid[:height, :width].astype(np.float64)
    shift = np.zeros((height, width))
    for name, (cx, cy, rx, ry) in features.items():
        u, v = (x - cx) / rx, (y - cy) / ry
        weight = np.clip(1.6 - np.sqrt(u**2 + (v * 0.8) ** 2), 0, 0.6) / 0.6
        weight = weight * weight * (3 - 2 * weight)
        if name.startswith("brow"):
            shift += weight * lift
        else:
            scale = eye if name.startswith("eye") else mouth
            shift += weight * (y - cy) * (1 / scale - 1)
            if name == "mouth":
                shift += weight * curve * np.clip(np.abs(u), 0, 1) ** 2
    source = np.clip(y + shift, 0, height - 1)
    low = np.floor(source).astype(int)
    high, part = np.minimum(low + 1, height - 1), (source - low)[..., None]
    columns = x.astype(int)
    mixed = pixels[low, columns] * (1 - part) + pixels[high, columns] * part
    return np.where(shift[..., None] == 0, pixels, mixed.round()).astype(np.uint8)


def feather_mask(size: tuple[int, int], width: int) -> np.ndarray:
    """中央完全不透明，邊緣漸淡到 0。"""
    def ramp(length: int) -> np.ndarray:
        distance = np.minimum(np.arange(length), np.arange(length)[::-1])
        return np.clip(distance / width, 0, 1)
    return (np.minimum(ramp(size[1])[:, None], ramp(size[0])[None]) * 255).round().astype(np.uint8)


def patch_masks(alpha: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    """覆蓋圖的硬邊與羽化遮罩。

    髮絲與輪廓的半透明像素不可疊兩次，否則邊緣會變粗，因此只在人物完全不透明的內側作用。
    """
    solid = Image.fromarray(np.where(alpha == 255, 255, 0).astype(np.uint8)).filter(ImageFilter.MinFilter(9))
    hard = np.asarray(solid)
    inside = np.asarray(solid.filter(ImageFilter.BoxBlur(3))).astype(int) * hard // 255
    return hard, np.minimum(inside, feather_mask((alpha.shape[1], alpha.shape[0]), FEATHER)).astype(np.uint8)


def ellipse_mask(shape: tuple[int, int], feature: tuple, grow: float = 1.6, soft: float = 0.35) -> np.ndarray:
    y, x = np.mgrid[:shape[0], :shape[1]]
    cx, cy, rx, ry = feature
    distance = np.sqrt(((x - cx) / rx) ** 2 + ((y - cy) / ry * 0.8) ** 2)
    return (np.clip((grow - distance) / soft, 0, 1) * 255).round().astype(np.uint8)


def clean_plate(pixels: np.ndarray, features: dict) -> np.ndarray:
    """以周圍膚色填滿五官，模擬沒有五官的乾淨基底。只供測試透明度，不是美術。"""
    left, top, width, height = PATCH
    area = pixels[top:top + height, left:left + width].astype(np.float64)
    hole = np.zeros((height, width), bool)
    for cx, cy, rx, ry in features.values():
        hole |= ellipse_mask((height, width), (cx - left, cy - top, rx, ry), 1.25) > 0
    filled = area.copy()
    filled[hole] = area[~hole].mean(axis=0)
    for _ in range(400):
        spread = (np.roll(filled, 1, 0) + np.roll(filled, -1, 0) + np.roll(filled, 1, 1) + np.roll(filled, -1, 1)) / 4
        filled[hole] = spread[hole]
    result = pixels.copy()
    result[top:top + height, left:left + width] = filled.round().astype(np.uint8)
    return result


def prepare() -> dict:
    shutil.rmtree(WORK, ignore_errors=True)
    project = WORK / "project"
    project.mkdir(parents=True)
    (ROOT / "build/.gdignore").touch()
    (project / "project.godot").write_text(PROJECT.format(name="layering", method=2, factor=25.0), encoding="utf-8")
    shutil.copy(ROOT / "tools/art/experiments/layering_poc.gd", project)
    left, top, width, height = PATCH
    spec = {"canvas": [1136, 1704], "schemes": SCHEMES, "characters": {}}
    changed = {}
    # 不透明範圍的檢查放在這裡，表情一旦超出覆蓋圖就會露出原本的五官。
    for character, features in CHARACTERS.items():
        folder = project / character
        folder.mkdir()
        body = np.asarray(Image.open(ROOT / f"assets/art/characters/{character}/default/body.webp").convert("RGBA"))
        loose = {name: (round(cx - rx * 2.1), round(cy - ry * 2.6), round(rx * 4.2), round(ry * 5.2)) for name, (cx, cy, rx, ry) in features.items()}
        parts = {name: align(area) for name, area in loose.items()}
        spec["characters"][character] = {"patch": PATCH, "parts": parts, "parts_unaligned": loose}
        save(folder / "base.webp", body, character)
        save(folder / "base95.webp", body, character, lossy=True)
        save(folder / "clean.webp", clean_plate(body, features), character)
        for expression, settings in EXPRESSIONS.items():
            full = warp(body, features, settings)
            rows, columns = np.nonzero((full != body).any(axis=-1))
            if rows.size:
                changed[f"{character}-{expression}"] = [int(columns.min()), int(rows.min()), int(columns.max()), int(rows.max())]
                assert left + FEATHER <= columns.min() and columns.max() < left + width - FEATHER and top + FEATHER <= rows.min() \
                    and rows.max() < top + height - FEATHER, f"{character} {expression} 超出覆蓋圖的不透明範圍"
            save(folder / f"full_{expression}.webp", full, character)
            patch = full[top:top + height, left:left + width].copy()
            brighter = patch.copy()
            brighter[..., :3] = np.clip(patch[..., :3].astype(int) + DRIFT, 0, 255)
            solid, soft = patch_masks(patch[..., 3])
            features_only = np.zeros((height, width), np.uint8)
            for name, (cx, cy, rx, ry) in features.items():
                features_only = np.maximum(features_only, ellipse_mask((height, width), (cx - left, cy - top, rx, ry), 1.0, 0.5))
                for kind, area, grow, soft_edge in (("part", parts, 2.0, 0.35), ("loose", loose, 2.0, 0.35), ("thin", parts, 1.0, 0.5)):
                    x, y, w, h = area[name]
                    part = full[y:y + h, x:x + w].copy()
                    part[..., 3] = ellipse_mask((h, w), (cx - x, cy - y, rx, ry), grow, soft_edge)
                    save(folder / f"{kind}_{name}_{expression}.webp", part, character)
            for kind, pixels, opacity in (("patch", patch, soft), ("hard", patch, solid), ("ghost", patch, features_only),
                                          ("driftpatch", brighter, soft), ("drifthard", brighter, solid)):
                save(folder / f"{kind}_{expression}.webp", np.dstack([pixels[..., :3], opacity]), character)
    (project / "spec.json").write_text(json.dumps(spec), encoding="utf-8")
    return changed


def align(area: tuple, step: int = 16) -> tuple:
    """對齊到 step 的格線。mipmap 每層減半，沒有對齊的圖層縮小顯示時會與基底錯開。"""
    left, top = area[0] // step * step, area[1] // step * step
    return left, top, -(-(area[0] + area[2] - left) // step) * step, -(-(area[1] + area[3] - top) // step) * step


def save(path: pathlib.Path, pixels: np.ndarray, character: str, lossy: bool = False) -> None:
    Image.fromarray(pixels).save(path, "WEBP", lossless=True, quality=60, method=2, exact=True)
    parameters = {**current_parameters(character), "compress/mode": LOSSY if lossy else LOSSLESS, "compress/lossy_quality": 0.95}
    # 覆蓋圖的每個像素都有正確的顏色。讓 Godot 修補透明邊緣反而會換成別處的顏色。
    if path.stem not in ("base", "base95", "clean") and not path.stem.startswith("full_"):
        parameters["process/fix_alpha_border"] = "false"
    path.with_name(path.name + ".import").write_text(
        '[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\n\n'
        + "".join(f"{key}={value}\n" for key, value in parameters.items()), encoding="utf-8")


def imported_sizes() -> dict[str, int]:
    sizes = {}
    for sidecar in sorted((WORK / "project").glob("*/*.import")):
        target = re.search(r'^path="res://([^"]+)"', sidecar.read_text(encoding="utf-8"), re.M)[1]
        sizes[f"{sidecar.parent.name}/{sidecar.name.removesuffix('.webp.import')}"] = (WORK / "project" / target).stat().st_size
    return sizes


def seam_step(truth: np.ndarray, actual: np.ndarray) -> float:
    """與基準的差值在相鄰兩行或兩列之間的最大跳動。數字越大，矩形邊界越明顯。取中位數以排除五官本身的差異。"""
    difference = (actual.astype(np.float64) - truth.astype(np.float64)).mean(axis=-1)
    middle = np.s_[difference.shape[0] // 3:difference.shape[0] * 2 // 3, difference.shape[1] // 3:difference.shape[1] * 2 // 3]
    columns = np.median(np.diff(difference, axis=1)[middle[0]], axis=0)
    rows = np.median(np.diff(difference, axis=0)[:, middle[1]], axis=1)
    return float(max(np.abs(columns).max(), np.abs(rows).max()))


def score(task: tuple[str, str, str, str]) -> tuple[str, dict]:
    character, view, scheme, expression = task
    folder = WORK / "renders"
    truth, actual = (np.asarray(Image.open(folder / f"{character}-{view}-{name}-{expression}.png").convert("RGB")) for name in ("full", scheme))
    values = compare_pixels(truth, actual)
    return "-".join(task), finite({field: values[field] for field in ("psnr", "ssim", "max_difference")} | {"seam_step": seam_step(truth, actual)})


def picture() -> None:
    """把有問題與沒問題的疊法並排。標題註明是模擬圖，避免被當成正式美術。"""
    titles = {"基準：整張替換": "full", "羽化覆蓋圖": "overlay", "五官透明疊圖（穿透）": "overlay_ghost", "硬邊，色偏 6 階": "overlay_hard_drift", "羽化，色偏 6 階": "overlay_drift"}
    rows = []
    for character, name in (("mu", "江沐禾"), ("yuan", "許知遠")):
        for expression, label in (("surprised", "驚訝"), ("tired", "疲憊")):
            tiles = [Image.open(WORK / "renders" / f"{character}-bust_720p-{scheme}-{expression}.png").convert("RGB") for scheme in titles.values()]
            rows.append((f"{name}\n{label}\n模擬圖\n非正式美術", [tile.resize((TILE, TILE), Image.LANCZOS) for tile in tiles]))
    sheet(rows, list(titles), OUT / "layering-simulated.jpg")


def main() -> None:
    changed = prepare()
    godot(WORK / "project", "--import")
    renders = WORK / "renders"
    renders.mkdir()
    result = subprocess.run(["xvfb-run", "-a", "-s", "-screen 0 1280x720x24", str(GODOT), "--path", str(WORK / "project"), "--audio-driver", "Dummy",
                             "--rendering-driver", "opengl3", "--script", "res://layering_poc.gd", "--", str(renders)],
                            capture_output=True, text=True, timeout=600)
    if not (renders / "godot.json").exists() or re.search(r"^(SCRIPT |USER )?ERROR:", result.stdout + result.stderr, re.M):
        raise SystemExit(result.stdout[-3000:] + result.stderr[-3000:])
    measured = json.loads((renders / "godot.json").read_text(encoding="utf-8"))
    views = sorted({key.split("-")[1] for key in measured["renders"]})
    tasks = [(character, view, scheme, expression) for character in CHARACTERS for view in views for scheme in SCHEMES if scheme != "full" for expression in EXPRESSIONS]
    with concurrent.futures.ProcessPoolExecutor() as pool:
        differences = dict(pool.map(score, tasks))
    report = {"changed_area": changed, "patch": PATCH, "imported_bytes": imported_sizes(), "draw_calls": measured["renders"], "switch_ms": measured["switch_ms"],
              "texture_memory": measured["memory"], "difference_from_full": differences}
    (WORK / "results.json").write_text(json.dumps(report, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    picture()
    for scheme in SCHEMES:
        if scheme != "full":
            for view in views:
                rows = [value for key, value in differences.items() if key.split("-")[1:3] == [view, scheme]]
                worst = min(rows, key=lambda row: float(row["psnr"]))
                print(f"{scheme:<22}{view:<10} 最差 PSNR {worst['psnr']}，SSIM {worst['ssim']}，最大差 {max(row['max_difference'] for row in rows)}，接縫 {max(row['seam_step'] for row in rows):.2f}")
    print(json.dumps({key: report[key] for key in ("switch_ms", "texture_memory")}, ensure_ascii=False, indent=1))


if __name__ == "__main__":
    main()
