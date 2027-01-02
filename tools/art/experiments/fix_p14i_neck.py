#!/usr/bin/env python3
"""許知遠 growth3（p14i）頸部的精確修正，供美術端製作 p14l。只供這一批使用。

p14i 的瑕疵來自開發端的舊模板：右耳下方殘留舊高領，左側脖子沒有柔邊。這裡只改 neck-fix-mask.png 的 89 個像素以內，其餘逐像素不變，
兩張圖使用同一份結果，因此表情的沿用不受影響。顏色全部取自美術端的 body-only.png 與 p14i 本身，沒有另外畫。
* 右側 y 190～195：舊領子改為透明，輪廓由上方核准的柔邊接到下方 body-only 的柔邊。y 196～202：使用 body-only。
* 左側 y 206～212：換回核准立繪的柔邊。y 213～217：輪廓由上方接到下方，顏色取自緊鄰的皮膚。
輸出是**候選**，仍要由美術端看過、交付 p14l，再重新驗收。不修改 p14i，也不覆蓋任何檔案。
用法：python3 tools/art/experiments/fix_p14i_neck.py 美術分支解出的目錄 輸出目錄
"""
from __future__ import annotations

import hashlib
import pathlib
import sys

import numpy as np
from PIL import Image

sys.path[:0] = [str(pathlib.Path(__file__).resolve().parents[1])]
import head_template  # noqa: E402
import overlays  # noqa: E402

MASK = overlays.ROOT / "docs/images/p14l/neck-fix-mask.png"
SOURCES = {"reference": ("p14i/characters/yuan/growth3/reference.png", "43e1abf133c767392bdd722aa92c3cb8f9a5e00fb077fd5ebf788759698cf695"),
           "determined": ("p14i/characters/yuan/growth3/determined.png", "a9e0d7d4ff316f296ce58e76ffaf0fff7b04830a224bdc689579413d006a08c5"),
           "body": ("p14i-source/body-only.png", "b9a34bc331c67ae62915120a9edfcd4c8dce6b4bbf19dc8b4c964b5e97ddc0b1")}
OUTFIT = "yuan/growth3"


def load(archive: pathlib.Path) -> dict[str, np.ndarray]:
    found = {}
    for name, (path, digest) in SOURCES.items():
        if hashlib.sha256((archive / path).read_bytes()).hexdigest() != digest:
            raise SystemExit(f"{path} 不是 p14i 交付的檔案")
        found[name] = np.asarray(Image.open(archive / path).convert("RGBA"))
    return found


def edge(row: np.ndarray, columns: range) -> float:
    """這一列由 columns 的第一個像素起，看得見的寬度。"""
    return float(row[list(columns), 3].astype(float).sum() / 255)


def soft(width: float, place: int) -> float:
    """寬度 width 的色塊，第 place 個像素蓋住多少。核准立繪的柔邊約 1.5 像素。"""
    return min(1.0, max(0.0, (width - place + 0.25) / 1.5))


def repaired(picture: np.ndarray, body: np.ndarray) -> np.ndarray:
    mask = np.asarray(Image.open(MASK).convert("L")) > 127
    head, shift = head_template.load("yuan"), head_template.shift_of(OUTFIT)
    approved = head_template.shifted(head.reference, shift)
    wanted = picture.copy()
    # 右側。484 以右是輪廓，由 y 189（核准）漸變到 y 196（body-only）。
    right = range(484, 488)
    above, below = edge(approved[189], right), edge(body[196], right)
    for y in range(190, 196):
        width = above + (below - above) * (y - 189) / 7
        for x in right:
            cover = soft(width, x - 484)
            wanted[y, x] = (*picture[y, 483, :3], round(cover * 253)) if cover * 253 >= 1 else (0, 0, 0, 0)
    wanted[196:203, 484:488] = body[196:203, 484:488]
    # 左側。
    left = np.s_[206:213, 391:403]
    wanted[left] = approved[left]
    # y 218 起是新外套的領子，脖子的輪廓到 y 217 為止。
    line = range(396, 403)
    above, below = edge(approved[212], line), edge(body[217], line)
    for y in range(213, 218):
        width = above + (below - above) * (y - 212) / 5
        for x in line:
            cover = soft(width, 402 - x)
            skin = max(x, 400 if y < 216 else 401)
            wanted[y, x] = (*picture[y, skin, :3], round(cover * 252)) if cover * 252 >= 1 else (0, 0, 0, 0)
    return np.where(mask[..., None], wanted, picture).astype(np.uint8)


def main() -> int:
    if len(sys.argv) != 3:
        print(__doc__, file=sys.stderr)
        return 3
    archive, output = pathlib.Path(sys.argv[1]).resolve(), pathlib.Path(sys.argv[2]).resolve()
    if output == archive or archive in output.parents or output.exists() and any(output.iterdir()):
        raise SystemExit(f"{output} 必須是美術分支以外的空目錄")
    found = load(archive)
    folder = output / "characters/yuan/growth3"
    folder.mkdir(parents=True)
    for name in ("reference", "determined"):
        result = repaired(found[name], found["body"])
        Image.fromarray(result).save(folder / f"{name}.png", optimize=True)
        print(f"{name}.png：改變 {int((result != found[name]).any(axis=-1).sum())} 個像素，{hashlib.sha256((folder / f'{name}.png').read_bytes()).hexdigest()}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
