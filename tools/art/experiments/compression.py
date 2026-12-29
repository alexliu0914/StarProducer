#!/usr/bin/env python3
"""壓縮方案實驗：由 Godot 實際匯入並打包，再量測容量與畫質。

在 build/art/compression/ 建立獨立的 Godot 專案，不碰正式素材與匯入設定。
畫質以匯入後的像素與核准的正式素材比較，因此已包含匯入時的壓縮。
需要 Pillow、numpy 與 tools/install_godot.sh 安裝的 Godot。
用法：python3 tools/art/experiments/compression.py [只重跑的方案代號...]，全部約三分鐘
"""
from __future__ import annotations

import concurrent.futures
import json
import os
import pathlib
import re
import shutil
import subprocess
import sys

import numpy as np
from PIL import Image

ROOT = pathlib.Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "tools/art"))
from asset_formats import read_ctex  # noqa: E402
from compare_image_quality import compare, compare_pixels, finite, load, over  # noqa: E402

WORK = ROOT / "build/art/compression"
VERSIONS = dict(re.findall(r"^(GODOT_\w+)=(\S+)", (ROOT / "tools/versions.env").read_text(encoding="utf-8"), re.M))
TOOLCHAIN = pathlib.Path(os.environ.get("STARPRODUCER_TOOLCHAIN", ROOT / ".toolchain"))
GODOT = TOOLCHAIN / f"godot-{VERSIONS['GODOT_VERSION']}-{VERSIONS['GODOT_STATUS']}/godot"

# 名稱、正式素材、站立的場景，以及需要特別檢查的範圍（左、上、右、下）。
IMAGES = {
    "mu": ("江沐禾", "characters/mu/default/body.webp", "riverside", {
        "臉部五官": (560, 175, 690, 325), "眼睛": (570, 215, 680, 250), "髮絲": (500, 110, 760, 400),
        "手指": (640, 400, 750, 500), "手與筆記本": (375, 820, 555, 1000), "背帶與衣料": (520, 380, 780, 680),
        "透明邊緣（琴頭）": (870, 235, 1000, 365)}),
    "yuan": ("許知遠", "characters/yuan/default/body.webp", "theatre", {
        "臉部五官": (560, 185, 690, 335), "眼睛": (570, 220, 680, 260), "髮絲與透明邊緣": (510, 115, 740, 330),
        "手指與劇本": (365, 770, 545, 1050), "衣料": (620, 380, 900, 700)}),
    "title": ("夜景", "backgrounds/title.webp", None, {
        "夜空漸層": (0, 20, 600, 250), "霓虹與場館": (820, 290, 1340, 420), "鐵窗細線": (1530, 140, 1672, 330), "暗部屋頂": (0, 440, 400, 900)}),
    "riverside": ("河岸", "backgrounds/riverside.webp", None, {
        "夜空漸層": (560, 200, 1000, 330), "串燈": (300, 0, 900, 220), "霓虹倒影": (100, 680, 900, 900), "欄杆細線": (250, 500, 800, 600)}),
    "office": ("辦公室", "backgrounds/office.webp", None, {
        "雨窗與夜景": (640, 50, 1450, 420), "唱片架細線": (230, 60, 450, 300), "暗部沙發": (0, 600, 500, 940), "檯燈": (1240, 320, 1480, 560)}),
    "theatre": ("舞台", "backgrounds/theatre.webp", None, {
        "光束漸層": (1000, 150, 1450, 600), "暗部磚牆": (400, 150, 1100, 500), "暗部燈架": (150, 0, 1100, 140), "梯子與箱子": (1350, 250, 1620, 680)}),
}
LOSSLESS, LOSSY, VRAM, BASIS = 0, 1, 2, 4
# 代號: (說明, 原始檔的 WebP 品質或 None 表示無損, 覆寫現行設定的匯入參數, WebP 編碼器是否用最高強度)。
VARIANTS = {
    "A": ("現行設定（背景 Lossy 0.95、人物 Lossless）", None, {}, False),
    "B": ("無損", None, {"compress/mode": LOSSLESS}, False),
    "C": ("品質 95", None, {"compress/mode": LOSSY, "compress/lossy_quality": 0.95}, False),
    "D": ("品質 90", None, {"compress/mode": LOSSY, "compress/lossy_quality": 0.9}, False),
    "E": ("品質 85", None, {"compress/mode": LOSSY, "compress/lossy_quality": 0.85}, False),
    "F": ("品質 80", None, {"compress/mode": LOSSY, "compress/lossy_quality": 0.8}, False),
    "G1": ("現行設定，編碼器用最高強度", None, {}, True),
    "G2": ("品質 90，編碼器用最高強度", None, {"compress/mode": LOSSY, "compress/lossy_quality": 0.9}, True),
    "G3": ("現行設定，不含 mipmap", None, {"mipmaps/generate": "false"}, False),
    "G4": ("ASTC 4×4（VRAM 壓縮）", None, {"compress/mode": VRAM, "compress/high_quality": "true"}, False),
    "G5": ("ETC2（VRAM 壓縮）", None, {"compress/mode": VRAM}, False),
    "G6": ("Basis Universal", None, {"compress/mode": BASIS}, False),
    "X1": ("二次有損：原始檔 Q90，匯入 Lossy 0.95", 90, {"compress/mode": LOSSY, "compress/lossy_quality": 0.95}, False),
    "X2": ("二次有損：原始檔 Q90，匯入 Lossy 0.90", 90, {"compress/mode": LOSSY, "compress/lossy_quality": 0.9}, False),
    "X3": ("原始檔 Q90，匯入 Lossless", 90, {"compress/mode": LOSSLESS}, False),
}
PROJECT = """config_version=5
[application]
config/name="{name}"
config/icon=""
config/features=PackedStringArray("4.7", "GL Compatibility")
[rendering]
renderer/rendering_method="gl_compatibility"
renderer/rendering_method.mobile="gl_compatibility"
textures/vram_compression/import_etc2_astc=true
textures/webp_compression/compression_method={method}
textures/webp_compression/lossless_compression_factor={factor}
"""


def current_parameters(image: str) -> dict:
    """現行的匯入參數直接讀自正式素材的 .import。"""
    text = (ROOT / "assets/art" / f"{IMAGES[image][1]}.import").read_text(encoding="utf-8")
    return dict(re.findall(r"^([\w/]+)=(.*)$", text.split("[params]", 1)[1], re.M))


def prepare(variant: str) -> pathlib.Path:
    _, quality, overrides, thorough = VARIANTS[variant]
    folder = WORK / "projects" / variant
    folder.mkdir(parents=True)
    (folder / "project.godot").write_text(
        PROJECT.format(name=variant, method=6 if thorough else 2, factor=100.0 if thorough else 25.0), encoding="utf-8")
    shutil.copy(ROOT / "tools/art/experiments/dump_textures.gd", folder)
    for image, (_, file, _, _) in IMAGES.items():
        target, official = folder / f"{image}.webp", ROOT / "assets/art" / file
        if quality is None:
            shutil.copy(official, target)
        else:
            Image.open(official).save(target, "WEBP", quality=quality, method=6)
        parameters = {**current_parameters(image), **overrides}
        (folder / f"{image}.webp.import").write_text(
            '[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\n\n'
            + "".join(f"{key}={value}\n" for key, value in parameters.items()), encoding="utf-8")
    return folder


def godot(folder: pathlib.Path, *arguments: str) -> str:
    result = subprocess.run([str(GODOT), "--headless", "--path", str(folder), *arguments], capture_output=True, text=True, timeout=600)
    if result.returncode or re.search(r"^(SCRIPT |USER )?ERROR:", result.stdout + result.stderr, re.M):
        raise SystemExit(result.stdout[-3000:] + result.stderr[-3000:])
    return result.stdout


def imported_file(folder: pathlib.Path, image: str) -> pathlib.Path:
    """ASTC 與 ETC2 會同時產生桌面版，取 Android 使用的那一份。"""
    text = (folder / f"{image}.webp.import").read_text(encoding="utf-8")
    paths = dict(re.findall(r'^path(\.\w+)?="res://([^"]+)"', text, re.M))
    return folder / (paths.get(".astc") or paths.get(".etc2") or paths[""])


def run_variant(variant: str) -> dict:
    folder = prepare(variant)
    godot(folder, "--import")
    pixels = WORK / "pixels" / variant
    pixels.mkdir(parents=True)
    files = {image: imported_file(folder, image) for image in IMAGES}
    (folder / "jobs.json").write_text(json.dumps({str(file): str(pixels / f"{image}.png") for image, file in files.items()}), encoding="utf-8")
    log = godot(folder, "--script", "res://dump_textures.gd", "--", str(folder / "jobs.json"))
    decoded = dict(re.findall(r"^DUMP\t([^\t]+)\t(\d+)", log, re.M))
    result = {}
    for image, file in files.items():
        info = read_ctex(file.read_bytes())
        result[f"{variant}/{image}"] = {
            "source_bytes": (folder / f"{image}.webp").stat().st_size, "imported_bytes": file.stat().st_size,
            "data": info.data, "pixel_format": info.pixel_format, "mipmaps": info.mipmaps, "decoded_bytes": int(decoded[str(file)])}
    return result


def standalone_size(image: str, variant: str) -> int | None:
    """同一品質直接存成 WebP 檔的大小，只供對照，不代表 APK 的占用。"""
    settings = {"B": {"lossless": True, "quality": 100}, "C": {"quality": 95}, "D": {"quality": 90}, "E": {"quality": 85}, "F": {"quality": 80}}
    if variant not in settings:
        return None
    output = WORK / "standalone" / variant / f"{image}.webp"
    output.parent.mkdir(parents=True, exist_ok=True)
    Image.open(ROOT / "assets/art" / IMAGES[image][1]).save(output, "WEBP", method=6, **settings[variant])
    return output.stat().st_size


def measure(key: str) -> dict:
    """與核准的正式素材逐像素比較。"""
    variant, image = key.split("/")
    _, official, scene, regions = IMAGES[image]
    reference, candidate = load(ROOT / "assets/art" / official), load(WORK / "pixels" / variant / f"{image}.png")
    decoded_size = list(candidate.size)
    candidate = candidate.convert(reference.mode)
    fit = "same"
    if candidate.size != reference.size:
        # 區塊壓縮要求邊長為 4 的倍數。Godot 對 ASTC 以拉伸、對 ETC2 與 Basis Universal 以補邊處理，取對得上的一種還原。
        options = {"stretched": candidate.resize(reference.size, Image.BILINEAR), "padded": candidate.crop((0, 0, *reference.size))}
        fit = min(options, key=lambda name: np.abs(np.asarray(options[name], np.int16) - np.asarray(reference, np.int16)).mean())
        candidate = options[fit]
    scenes = {scene: load(ROOT / f"assets/art/backgrounds/{scene}.webp")} if scene else {}
    quality = compare(reference, candidate, scenes)
    backdrop = scenes.get(scene) or Image.new("RGB", reference.size)
    first, second = over(reference, backdrop), over(candidate, backdrop)
    quality["regions"] = {}
    for name, (left, top, right, bottom) in regions.items():
        area = np.s_[top:bottom, left:right]
        values = compare_pixels(first[area], second[area])
        quality["regions"][name] = {field: values[field] for field in ("psnr", "ssim", "max_difference")}
    return finite({"decoded_size": decoded_size, "fit": fit, "quality": quality, "standalone_bytes": standalone_size(image, variant)})


def main(selected: list[str]) -> None:
    output = WORK / "results.json"
    records = json.loads(output.read_text(encoding="utf-8"))["records"] if selected and output.exists() else {}
    for variant in selected or VARIANTS:
        for folder in ("projects", "pixels", "standalone"):
            shutil.rmtree(WORK / folder / variant, ignore_errors=True)
    WORK.mkdir(parents=True, exist_ok=True)
    (ROOT / "build/.gdignore").touch()
    with concurrent.futures.ThreadPoolExecutor(4) as pool:
        fresh = {key: value for part in pool.map(run_variant, selected or VARIANTS) for key, value in part.items()}
    with concurrent.futures.ProcessPoolExecutor() as pool:
        for key, values in zip(fresh, pool.map(measure, fresh)):
            records[key] = fresh[key] | values
    report = {
        "godot": f"{VERSIONS['GODOT_VERSION']}.{VERSIONS['GODOT_STATUS']}",
        "official_bytes": {image: (ROOT / "assets/art" / values[1]).stat().st_size for image, values in IMAGES.items()},
        "variants": {name: value[0] for name, value in VARIANTS.items()}, "records": dict(sorted(records.items()))}
    output.write_text(json.dumps(report, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    print("方案/圖片  匯入後 KiB  PSNR  SSIM  解碼 MiB")
    for key, record in sorted(records.items()):
        surface = record["quality"]["surfaces"][record["quality"]["worst"]]
        print(f"{key:<14}{record['imported_bytes'] / 1024:>8.0f}{surface['psnr']!s:>11}{surface['ssim']:>9.4f}{record['decoded_bytes'] / 1048576:>7.2f}")


if __name__ == "__main__":
    main(sys.argv[1:])
