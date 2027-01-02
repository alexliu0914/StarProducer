#!/usr/bin/env python3
"""固定頭部的模板：新造型沿用核准的頭，只重畫服裝與脖子的下段。需要 Pillow 與 numpy。

模板是核准的 default 立繪扣掉舊服裝。舊服裝的範圍描在 head_templates.json，原圖座標。因為是「扣掉服裝」而不是「圈出頭部」，
頭髮、耳朵與脖子的半透明邊緣一定完整，衣領也一定不在裡面。描錯時 problems() 會指出來，不輸出模板。
用法：
  python3 tools/art/head_template.py yuan/growth3 輸出目錄      模板、鎖定區遮罩與說明圖
  python3 tools/art/head_template.py yuan/growth3 --check 新造型的 reference.png      舊服裝殘留與硬切的輪廓，結束碼 0 沒有，1 有
"""
from __future__ import annotations

import hashlib
import json
import pathlib
import sys

import numpy as np
from PIL import Image, ImageDraw

import delivery_checks as checks
import overlays

DATA = overlays.ROOT / "tools/art/head_templates.json"
# 臉部輪廓往外幾個像素也必須逐像素相同。許知遠的領子離輪廓約 11 像素。
LOCK = 8
# 舊服裝往外多扣的像素，避開與皮膚混色的邊緣。
MARGIN = 1
# 切口附近可以混合的寬度，讓新的脖子接上來。
BLEND = 8
# 殘留要看相連的一小塊。零星幾個像素剛好同色不算。
RESIDUE = 4
SOLID, CLEAR = 240, 8


def spread(mask: np.ndarray, reach: int) -> np.ndarray:
    """往外直線距離 reach 像素以內。方形的膨脹在斜角會多出四成。"""
    rows, columns = np.nonzero(mask)
    if not rows.size:
        return mask.copy()
    box = np.s_[max(0, rows.min() - reach):rows.max() + reach + 1, max(0, columns.min() - reach):columns.max() + reach + 1]
    part = np.pad(mask[box], reach)
    grown = part.copy()
    for dy in range(-reach, reach + 1):
        for dx in range(-reach, reach + 1):
            if 0 < dy * dy + dx * dx <= reach * reach:
                grown |= np.roll(part, (dy, dx), axis=(0, 1))
    result = mask.copy()
    result[box] = grown[reach:-reach, reach:-reach]
    return result


def shifted(pixels: np.ndarray, shift: tuple[int, int]) -> np.ndarray:
    """平移，移出畫布的捨棄，空出來的地方是 0。"""
    dx, dy = shift
    result = np.zeros_like(pixels)
    height, width = pixels.shape[:2]
    result[max(0, dy):height + min(0, dy), max(0, dx):width + min(0, dx)] = pixels[max(0, -dy):height - max(0, dy), max(0, -dx):width - max(0, dx)]
    return result


class Head:
    """一位藝人核准的頭，原圖座標。"""

    def __init__(self, character: str, record: dict, body: checks.Body) -> None:
        content = body.reference.read_bytes()
        if hashlib.sha256(content).hexdigest() != record["sha256"]:
            raise checks.InvalidBatch(f"{character} 的立繪與描繪舊服裝時不同，要重新描繪")
        self.reference = np.asarray(Image.open(body.reference).convert("RGBA"))
        size = self.reference.shape[:2]
        mask = Image.new("L", (size[1], size[0]))
        ImageDraw.Draw(mask).polygon([tuple(point) for point in record["garment"]], fill=255)
        self.garment = np.asarray(mask) > 0
        self.face = overlays.face_mask([list(point) for point in body.outline], size)
        self.lock = spread(self.face, LOCK)
        self.kept = ~spread(self.garment, MARGIN)
        # 新的脖子可以混合的範圍。其餘的頭部必須逐像素相同。
        self.blend = spread(~self.kept, BLEND) & self.kept & ~self.lock

    def template(self) -> np.ndarray:
        return np.where(self.kept[..., None], self.reference, 0).astype(np.uint8)


def load(character: str, path: pathlib.Path = DATA) -> Head:
    data = json.loads(path.read_text(encoding="utf-8"))
    if data["schema"] != 1 or character not in data["heads"]:
        raise checks.InvalidBatch(f"{path.name} 沒有 {character} 的舊服裝範圍")
    return Head(character, data["heads"][character], checks.registered_bodies(overlays.load_sets())[f"char_{character}_default_body"])


def shift_of(outfit: str, path: pathlib.Path = DATA) -> tuple[int, int]:
    return tuple(json.loads(path.read_text(encoding="utf-8"))["outfits"][outfit]["shift"])


def problems(head: Head, template: np.ndarray) -> list[str]:
    """模板本身的錯誤。"""
    found, inside, drawn = [], template[..., 3] > 0, head.reference[..., 3] > 0
    if (count := int((inside & head.garment).sum())):
        found.append(f"含有舊服裝 {count} 個像素")
    if (count := int((head.lock & drawn & ~inside).sum())):
        found.append(f"臉部鎖定區少了 {count} 個像素")
    if not np.array_equal(template[inside], head.reference[inside]):
        found.append("與核准的立繪不同")
    # 離舊服裝較遠的地方，頭的邊緣必須一路畫到透明為止。
    lost = drawn & ~inside & ~spread(head.garment, MARGIN)
    if (count := int((lost & spread(inside, 1)).sum())):
        found.append(f"切掉頭部的邊緣 {count} 個像素")
    return found


def residue(head: Head, delivered: np.ndarray, shift: tuple[int, int]) -> np.ndarray:
    """新造型裡與舊服裝逐像素相同的地方。整塊沿用舊服裝也會列出。"""
    same = (shifted(head.reference, shift) == delivered).all(axis=-1) & shifted(head.garment, shift) & (delivered[..., 3] > CLEAR)
    return clusters(same, RESIDUE)


def clusters(mask: np.ndarray, least: int) -> np.ndarray:
    """只留下相連（含斜角）達到 least 個像素的區塊。"""
    result, left = np.zeros_like(mask), set(zip(*(axis.tolist() for axis in np.nonzero(mask))))
    while left:
        group, waiting = [], [left.pop()]
        while waiting:
            row, column = waiting.pop()
            group.append((row, column))
            for near in [(row + dy, column + dx) for dy in (-1, 0, 1) for dx in (-1, 0, 1)]:
                if near in left:
                    left.remove(near)
                    waiting.append(near)
        if len(group) >= least:
            result[tuple(np.array(group).T)] = True
    return result


def hard_edges(head: Head, delivered: np.ndarray, shift: tuple[int, int]) -> np.ndarray:
    """切口附近，左右相鄰就由不透明變成全透明的像素。核准的立繪在輪廓上都有柔邊。"""
    alpha = delivered[..., 3]
    clear = np.pad(alpha == 0, 1, constant_values=False)[1:-1]
    beside = (alpha >= SOLID) & (clear[:, :-2] | clear[:, 2:])
    cut = spread(~head.kept, BLEND) & spread(head.kept, BLEND)
    return beside & shifted(cut, shift)


def picture(head: Head, shift: tuple[int, int]) -> Image.Image:
    """說明圖：紅色不可改，橘色必須相同，藍色可以混合。格線為新造型的原圖座標。"""
    template = shifted(head.template(), shift)
    drawn, lock, blend = template[..., 3] > 0, shifted(head.lock, shift), shifted(head.blend, shift)
    flat = template[..., :3] * (template[..., 3:] / 255) + 210 * (1 - template[..., 3:] / 255)
    for mask, colour in ((drawn & ~lock & ~blend, (255, 150, 0)), (lock, (230, 30, 30)), (drawn & blend, (30, 140, 255))):
        flat[mask] = flat[mask] * 0.55 + np.array(colour) * 0.45
    rows, columns = np.nonzero(lock)
    middle = (columns.min() + columns.max()) // 20 * 10
    left, bottom = middle - 160, (rows.max() // 50 + 2) * 50 + 30
    shown = Image.fromarray(flat.astype(np.uint8)).crop((left, 0, left + 320, bottom)).resize((960, bottom * 3), Image.LANCZOS)
    pen = ImageDraw.Draw(shown)
    for x in range(-(-left // 50) * 50, left + 320, 50):
        pen.line([((x - left) * 3, 0), ((x - left) * 3, shown.height)], fill=(120, 120, 120))
        pen.text(((x - left) * 3 + 3, 3), str(x), fill="black")
    for y in range(50, bottom, 50):
        pen.line([(0, y * 3), (960, y * 3)], fill=(120, 120, 120))
        pen.text((3, y * 3 + 3), str(y), fill="black")
    return shown


def write(outfit: str, folder: pathlib.Path) -> None:
    head, shift = load(outfit.split("/")[0]), shift_of(outfit)
    template = head.template()
    if (found := problems(head, template)):
        raise checks.InvalidBatch(f"{outfit} 的模板有錯，沒有輸出：" + "、".join(found))
    folder.mkdir(parents=True, exist_ok=True)
    name = outfit.replace("/", "-")
    Image.fromarray(shifted(template, shift)).save(folder / f"{name}-head-v2.png", optimize=True)
    Image.fromarray(shifted(head.lock, shift)).convert("L").save(folder / f"{name}-lock-mask.png", optimize=True)
    picture(head, shift).save(folder / f"{name}-zones-v2.webp", quality=88, method=6)


def check(outfit: str, path: pathlib.Path) -> int:
    head, shift = load(outfit.split("/")[0]), shift_of(outfit)
    with Image.open(path) as image:
        if image.mode != "RGBA" or image.size != checks.SIZE:
            raise checks.InvalidBatch(f"{path} 必須是 1024×1536 的 RGBA")
        delivered = np.asarray(image)
    bad = False
    for label, mask in (("與舊服裝相同的殘留", residue(head, delivered, shift)), ("脖子附近沒有柔邊的輪廓", hard_edges(head, delivered, shift))):
        rows, columns = np.nonzero(mask)
        bad |= bool(rows.size)
        print(f"{label}：{rows.size} 個像素" + (f"，x {columns.min()}～{columns.max()}、y {rows.min()}～{rows.max()}" if rows.size else ""))
    return int(bad)


def main() -> int:
    if len(sys.argv) == 4 and sys.argv[2] == "--check":
        return check(sys.argv[1], pathlib.Path(sys.argv[3]))
    if len(sys.argv) != 3:
        print(__doc__, file=sys.stderr)
        return 3
    write(sys.argv[1], pathlib.Path(sys.argv[2]))
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except checks.InvalidBatch as error:
        print(error, file=sys.stderr)
        sys.exit(3)
