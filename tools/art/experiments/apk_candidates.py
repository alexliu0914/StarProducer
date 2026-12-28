#!/usr/bin/env python3
"""把候選設定套用到專案的副本並建置 APK，量測實際節省的容量。不修改正式素材與設定。

需要 tools/build_android.sh 的環境（JAVA_HOME、ANDROID_HOME）與 fonttools。
用法：python3 tools/art/experiments/apk_candidates.py，輸出在 build/art/candidates/
"""
from __future__ import annotations

import json
import os
import pathlib
import re
import shutil
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parents[3]
sys.path.insert(0, str(ROOT / "tools/art"))
from analyze_apk import summarize  # noqa: E402
from generate_art_report import compare  # noqa: E402
from packages import read_package  # noqa: E402

WORK = ROOT / "build/art/candidates"
BODY, BACKGROUND = "assets/art/characters/*/*/*.webp.import", "assets/art/backgrounds/*.webp.import"


def set_quality(project: pathlib.Path, pattern: str, quality: float) -> None:
    for sidecar in project.glob(pattern):
        text = sidecar.read_text(encoding="utf-8")
        text = re.sub(r"^compress/mode=.*$", "compress/mode=1", text, flags=re.M)
        sidecar.write_text(re.sub(r"^compress/lossy_quality=.*$", f"compress/lossy_quality={quality}", text, flags=re.M), encoding="utf-8")


def strongest_encoder(project: pathlib.Path) -> None:
    path = project / "project.godot"
    text = path.read_text(encoding="utf-8")
    setting = "textures/webp_compression/compression_method=6\ntextures/webp_compression/lossless_compression_factor=100.0\n"
    path.write_text(text.replace("[rendering]\n\n", "[rendering]\n\n" + setting), encoding="utf-8")


def common_glyphs(project: pathlib.Path) -> None:
    """保留 Big5 常用字 5401 字、符號，以及專案中出現過的每個字。"""
    from fontTools import subset

    characters = {chr(code) for code in range(0x20, 0x250)} | {chr(code) for code in range(0x2000, 0x3130)} | {chr(code) for code in range(0xFF00, 0xFFF0)}
    for lead in range(0xA1, 0xC7):
        for trail in [*range(0x40, 0x7F), *range(0xA1, 0xFF)]:
            if lead < 0xC6 or trail <= 0x7E:
                characters |= set(bytes([lead, trail]).decode("big5", "ignore"))
    for folder in ("src", "scenes", "data"):
        for path in (project / folder).rglob("*"):
            if path.suffix in (".gd", ".tscn", ".json"):
                characters |= set(path.read_text(encoding="utf-8"))
    options = subset.Options(layout_features=["*"], name_IDs=["*"], notdef_outline=True)
    for path in (project / "assets/fonts").glob("*.otf"):
        font = subset.load_font(str(path), options)
        subsetter = subset.Subsetter(options)
        subsetter.populate(unicodes=[ord(character) for character in characters])
        subsetter.subset(font)
        subset.save_font(font, str(path), options)


CANDIDATES = {
    "base": ("現行設定", []),
    "characters": ("人物改為 Lossy 0.95，編碼器用最高強度", [strongest_encoder, lambda p: set_quality(p, BODY, 0.95)]),
    "backgrounds": ("再加上背景 Lossy 0.90", [strongest_encoder, lambda p: set_quality(p, BODY, 0.95), lambda p: set_quality(p, BACKGROUND, 0.9)]),
    "fonts": ("人物方案，再加上字型只留常用字", [strongest_encoder, lambda p: set_quality(p, BODY, 0.95), common_glyphs]),
}


def build(name: str) -> dict:
    project = WORK / name
    tracked = subprocess.run(["git", "-C", str(ROOT), "ls-files", "-z", "--", ":!docs/images", ":!docs/videos", ":!art_sources"],
                             capture_output=True, check=True).stdout.decode().split("\0")
    for file in filter(None, tracked):
        (project / file).parent.mkdir(parents=True, exist_ok=True)
        shutil.copy(ROOT / file, project / file)
    for change in CANDIDATES[name][1]:
        change(project)
    result = subprocess.run([str(project / "tools/build_android.sh")], capture_output=True, text=True, check=False,
                            env={**os.environ, "STARPRODUCER_TOOLCHAIN": str(ROOT / ".toolchain")})
    if result.returncode:
        raise SystemExit(result.stdout[-2000:] + result.stderr[-2000:])
    return summarize(read_package((project / "build/android/StarProducer-debug.apk").read_bytes()), name)


def main() -> None:
    shutil.rmtree(WORK, ignore_errors=True)
    WORK.mkdir(parents=True)
    packages = {name: build(name) for name in CANDIDATES}
    results = {}
    for name, package in packages.items():
        difference = compare(packages["base"], package)
        results[name] = {"label": CANDIDATES[name][0], "size": package["size"], "delta": difference["delta"],
                         "categories": {key: value["head"] for key, value in difference["categories"].items()}}
        print(f"{name:<12}{package['size'] / 1048576:7.2f} MiB {difference['delta'] / 1048576:+7.2f} MiB  {CANDIDATES[name][0]}")
    (WORK / "results.json").write_text(json.dumps(results, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
