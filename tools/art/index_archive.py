#!/usr/bin/env python3
"""由美術備份分支更新底稿清單。需要 Pillow 與 numpy。

輸入是解開的美術分支目錄，只讀取。輸出兩份清單，圖片本身不會加入這個分支：
* source_archive.sha256：全部底稿的檔案校驗碼，與美術分支的 SHA256SUMS 相同。
* archive_pictures.json：可能被誤認為正式素材的圖（1024×1536 RGBA）的畫面指紋。重新存檔會改變校驗碼，畫面指紋不會。
用法：git archive origin/art/source-archive art art_sources | tar -x -C 目錄 && python3 tools/art/index_archive.py 目錄
"""
from __future__ import annotations

import hashlib
import json
import pathlib
import sys

import numpy as np
from PIL import Image

import delivery_checks as checks


def index(root: pathlib.Path) -> tuple[str, dict[str, str]]:
    text = (root / "art/SHA256SUMS").read_text(encoding="utf-8")
    pictures = {}
    for line in filter(str.strip, text.splitlines()):
        digest, _, name = line.partition("  ")
        path = root / name
        if hashlib.sha256(path.read_bytes()).hexdigest() != digest:
            raise SystemExit(f"{name} 與 SHA256SUMS 不符")
        with Image.open(path) as image:
            if image.size == checks.SIZE and image.mode == "RGBA":
                pictures[checks.picture_digest(np.asarray(image))] = name
    return text, dict(sorted(pictures.items(), key=lambda item: item[1]))


def main() -> int:
    if len(sys.argv) != 2 or not pathlib.Path(sys.argv[1], "art/SHA256SUMS").is_file():
        print(__doc__, file=sys.stderr)
        return 3
    text, pictures = index(pathlib.Path(sys.argv[1]))
    (checks.ROOT / "tools/art/source_archive.sha256").write_text(text, encoding="utf-8")
    checks.ARCHIVED_PICTURES.write_text(json.dumps(pictures, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    print(f"底稿 {len(text.splitlines())} 張，記錄畫面指紋 {len(pictures)} 張")
    return 0


if __name__ == "__main__":
    sys.exit(main())
