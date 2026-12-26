#!/usr/bin/env python3
"""重新產生 assets/placeholder/ 的介面圖示。內容全為本專案原創，正式圖示提供前沿用。

用法：tools/placeholder_art/generate.py
"""
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).parent))
import icons  # noqa: E402

OUT = Path(__file__).resolve().parents[2] / "assets" / "placeholder"

for name in icons.ICONS:
    icons.icon(name).save(OUT / "icons" / f"{name}.svg")
