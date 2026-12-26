#!/usr/bin/env python3
"""重新產生 assets/placeholder/ 的占位圖。內容全為本專案原創，正式美術提供後即不再使用。

用法：tools/placeholder_art/generate.py
"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
import backgrounds  # noqa: E402
import characters  # noqa: E402
import icons  # noqa: E402

OUT = Path(__file__).resolve().parents[2] / "assets" / "placeholder"

for name, draw in backgrounds.ALL.items():
    draw().save(OUT / "backgrounds" / f"{name}.svg")
for name, person in characters.PEOPLE.items():
    person["body"]().save(OUT / "characters" / name / "default" / "body.svg")
    for expression in characters.EXPRESSIONS:
        characters.face(expression, person["brow"], person["iris"], person["thick"]).save(
            OUT / "characters" / name / "default" / f"face_{expression}.svg")
characters.portrait("mu", "#2f7f80", "#1b2449").save(OUT / "portraits" / "mu.svg")
characters.portrait("yuan", "#8c3240", "#1b1530").save(OUT / "portraits" / "yuan.svg")
for name in icons.ICONS:
    icons.icon(name).save(OUT / "icons" / f"{name}.svg")
