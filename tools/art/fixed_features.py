#!/usr/bin/env python3
"""臉部輪廓以內、每一種表情都不可改變的特徵。第一階段只有江沐禾的固定髮絲。需要 Pillow 與 numpy。

正式驗收原本把輪廓以內的改變一律當成表情，瀏海被抹掉也會通過。這裡在登記的造型加上一道檢查：固定區必須與核准的立繪逐像素相同。
沒有容許值，也不影響沒有登記的造型。範圍與理由見 fixed_features.json，做法見 docs/FIXED_FEATURES.md。

四種區域，原圖座標：
  固定區    髮絲的範圍，扣掉眉毛與眼睛可能移到的地方。不可改變。
  過渡區    固定區往外 2 像素。可以漸淡，由人看有沒有硬邊。
  可修改區  其餘的臉。
  輪廓以外  原本就不可改變。
用法：python3 tools/art/fixed_features.py mu/default 輸出目錄 [mu/growth3]      產生給美術端的圖層、遮罩與說明圖
最後一項是固定頭部的造型：頭與 default 相同，範圍依 head_templates.json 登記的位移平移，不另外描繪。
"""
from __future__ import annotations

import datetime
import hashlib
import json
import pathlib
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

import delivery_checks as checks
import head_template
import overlays
from delivery_checks import REJECT, InvalidBatch, Item

DATA = overlays.ROOT / "tools/art/fixed_features.json"
TRANSITION = 2
# 之後要加入雀斑、痣或眼鏡時，先實作各自的判定，再加進這裡。沒有實作的種類不可登記，避免以為有保護。
KINDS = ("hair",)
COLOURS = {"fixed": (230, 30, 30), "transition": (255, 205, 0), "editable": (40, 170, 90), "avoid": (30, 140, 255)}


def polygon(points: list, size: tuple[int, int]) -> np.ndarray:
    mask = Image.new("1", size)
    ImageDraw.Draw(mask).polygon([tuple(point) for point in points], fill=1, outline=1)
    return np.asarray(mask)


class Fixed:
    """一套造型的固定特徵，原圖座標。"""

    def __init__(self, name: str, record: dict, body: checks.Body) -> None:
        content = body.reference.read_bytes()
        if hashlib.sha256(content).hexdigest() != record["sha256"]:
            raise InvalidBatch(f"{name} 的立繪與描繪固定特徵時不同，要重新描繪與核准")
        datetime.date.fromisoformat(record["approved"])
        self.sha256, self.accepted, self.offset = record["sha256"], dict(record["accepted"]), body.offset
        self.reference = np.asarray(Image.open(body.reference).convert("RGBA"))
        height, width = self.reference.shape[:2]
        self.face = overlays.face_mask([list(point) for point in body.outline], (height, width))
        self.avoid = np.zeros((height, width), bool)
        for part in record["avoid"]:
            still = polygon(part["area"], (width, height))
            for step in range(-part["up"], part["down"] + 1):
                self.avoid |= np.roll(still, step, axis=0)
        self.parts, self.fixed = {}, np.zeros((height, width), bool)
        for feature in record["features"]:
            if feature["kind"] not in KINDS:
                raise InvalidBatch(f"{name} 的 {feature['id']} 是 {feature['kind']}，這一種還沒有實作判定")
            area = polygon(feature["area"], (width, height)) & self.face & ~self.avoid & ~self.fixed
            if feature["id"] in self.parts or not area.any():
                raise InvalidBatch(f"{name} 的 {feature['id']} 重複，或範圍完全在眉眼的活動範圍與輪廓以外")
            self.parts[feature["id"]] = (feature["label"], area)
            self.fixed |= area
        near = np.asarray(Image.fromarray(self.fixed).convert("L").filter(ImageFilter.MaxFilter(2 * TRANSITION + 1))) > 0
        self.transition = near & self.face & ~self.fixed
        self.editable = self.face & ~near

    def context(self) -> str:
        """人工審核的依據。範圍改變，先前的審核就失效。"""
        return hashlib.sha256(np.packbits(self.fixed).tobytes() + self.reference[self.fixed].tobytes()).hexdigest()

    def restored(self, pixels: np.ndarray) -> np.ndarray:
        """疊回固定特徵，與美術端的最後一步相同。原圖座標。"""
        result = pixels.copy()
        result[self.fixed] = self.reference[self.fixed]
        return result

    def on_canvas(self, mask: np.ndarray, size: tuple[int, int]) -> np.ndarray:
        result, (dx, dy) = np.zeros(size, bool), self.offset
        rows, columns = np.nonzero(mask)
        result[rows + dy, columns + dx] = True
        return result


def load(path: pathlib.Path = DATA, sets: dict | None = None) -> dict[str, Fixed]:
    data = json.loads(path.read_text(encoding="utf-8"))
    if data["schema"] != 1:
        raise InvalidBatch(f"{path.name} 的版本不符")
    bodies = checks.registered_bodies(sets or overlays.load_sets())
    return {name: Fixed(name, record, bodies[checks.body_id(name)]) for name, record in data["bodies"].items()}


def check(item: Item, full: np.ndarray, canvas: np.ndarray, fixed: Fixed) -> None:
    """full 是要做成覆蓋圖的表情，canvas 是核准的立繪，都是遊戲畫布座標。"""
    changed = (full != canvas).any(axis=-1)
    size, result = changed.shape, {}
    for key, (label, area) in fixed.parts.items():
        wrong = changed & fixed.on_canvas(area, size)
        if wrong.any():
            result[key] = {"label": label, "changed": int(wrong.sum()), "of": int(area.sum()), "max": int(np.abs(full[wrong].astype(int) - canvas[wrong].astype(int)).max())}
    item.values["fixed_features"] = {"changed": sum(part["changed"] for part in result.values()), "of": int(fixed.fixed.sum()), "parts": result, "transition": int((changed & fixed.on_canvas(fixed.transition, size)).sum())}
    if not result:
        return
    text = "；".join(f"{key} {part['label']} {part['changed']}／{part['of']} 個像素，最多 {part['max']} 階" for key, part in result.items())
    if fixed.accepted.get(item.name) == item.sha256:
        item.add("info", "fixed-accepted", f"固定髮絲與立繪不同，這張圖在規則之前已個別核准，只適用於這個檔案：{text}")
    else:
        item.add(REJECT, "fixed-hair", f"固定髮絲必須與核准的立繪逐像素相同：{text}。請在最後一步疊回固定髮絲圖層")


def write(name: str, folder: pathlib.Path, outfit: str | None = None) -> None:
    """給美術端的檔案。遮罩與立繪同大小，直接疊在 (0, 0)。outfit 是頭部相同、只有平移的造型。"""
    fixed, shift = load()[name], (0, 0)
    if outfit:
        if outfit.split("/")[0] != name.split("/")[0]:
            raise InvalidBatch(f"{outfit} 與 {name} 不是同一位藝人")
        shift = head_template.shift_of(outfit)
    folder.mkdir(parents=True, exist_ok=True)
    prefix = (outfit or name).replace("/", "-")
    Image.fromarray(head_template.shifted(np.where(fixed.fixed[..., None], fixed.reference, 0).astype(np.uint8), shift)).save(folder / f"{prefix}-fixed-hair.png", optimize=True)
    for label in ("fixed", "transition", "editable"):
        Image.fromarray(head_template.shifted(getattr(fixed, label), shift)).convert("L").save(folder / f"{prefix}-{label}-mask.png", optimize=True)
    if not outfit:
        picture(fixed).save(folder / f"{prefix}-zones.png", optimize=True)


def picture(fixed: Fixed, pixels: np.ndarray | None = None, scale: int = 9) -> Image.Image:
    """說明圖：紅色固定、黃色過渡、綠色可修改、藍線是眉眼的活動範圍。格線為原圖座標。"""
    shown = (fixed.reference if pixels is None else pixels)[..., :3].astype(float)
    for label, weight in (("editable", 0.18), ("transition", 0.5), ("fixed", 0.45)):
        mask = getattr(fixed, label)
        shown[mask] = shown[mask] * (1 - weight) + np.array(COLOURS[label]) * weight
    edge = fixed.avoid & ~(np.asarray(Image.fromarray(fixed.avoid).convert("L").filter(ImageFilter.MinFilter(3))) > 0)
    shown[edge] = COLOURS["avoid"]
    rows, columns = np.nonzero(fixed.fixed | fixed.transition)
    left, top, right, bottom = columns.min() - 8, rows.min() - 8, columns.max() + 9, rows.max() + 9
    image = Image.fromarray(shown.round().astype(np.uint8)).crop((left, top, right, bottom)).resize(((right - left) * scale, (bottom - top) * scale), Image.Resampling.NEAREST)
    pen = ImageDraw.Draw(image)
    for x in range(-(-left // 10) * 10, right, 10):
        pen.line([((x - left) * scale, 0), ((x - left) * scale, image.height)], fill=(110, 110, 110))
        pen.text(((x - left) * scale + 2, 2), str(x), fill="white", stroke_width=1, stroke_fill="black")
    for y in range(-(-top // 10) * 10, bottom, 10):
        pen.line([(0, (y - top) * scale), (image.width, (y - top) * scale)], fill=(110, 110, 110))
        pen.text((2, (y - top) * scale + 2), str(y), fill="white", stroke_width=1, stroke_fill="black")
    return image


def main() -> int:
    if len(sys.argv) not in (3, 4):
        print(__doc__, file=sys.stderr)
        return 3
    write(sys.argv[1], pathlib.Path(sys.argv[2]), *sys.argv[3:])
    return 0


if __name__ == "__main__":
    sys.exit(main())
