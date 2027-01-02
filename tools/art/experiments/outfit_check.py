#!/usr/bin/env python3
"""檢查新造型的基礎立繪能不能沿用 default 的表情，並產生給美術端的模板。ART-OPT-009，只供研究試作，不是正式驗收。

通過只代表臉與核准的 default 逐像素相同，可以進行沿用的試作。基礎立繪仍要經過 assess_base.py、正式驗收與人工核准。
用法：
  python3 tools/art/experiments/outfit_check.py 新造型的 reference.png     結束碼 0 可以沿用，1 不行
  python3 tools/art/experiments/outfit_check.py --template 輸出目錄        產生許知遠 growth3 的模板
"""
from __future__ import annotations

import json
import pathlib
import sys

import numpy as np
from PIL import Image, ImageDraw

sys.path[:0] = [str(pathlib.Path(__file__).resolve().parent), str(pathlib.Path(__file__).resolve().parents[1])]
import delivery_checks as checks  # noqa: E402
import outfit_measure as measure  # noqa: E402
import outfit_study as study  # noqa: E402
import overlays  # noqa: E402

# 頭部最多可以離 default 多遠，原圖像素。
REACH = (200, 30)


def load(path: pathlib.Path) -> np.ndarray:
    with Image.open(path) as image:
        if image.format != "PNG" or image.mode != "RGBA" or image.size != checks.SIZE:
            raise SystemExit(f"{path} 必須是 1024×1536 的 RGBA PNG，實際為 {image.format} {image.mode} {image.size}")
        return np.asarray(image)


def shifted(pixels: np.ndarray, shift: tuple[int, int]) -> np.ndarray:
    """平移，移出畫布的捨棄，空出來的地方透明。"""
    placed = Image.new("RGBA", checks.SIZE)
    placed.paste(Image.fromarray(pixels), shift)
    return np.asarray(placed)


def find_shift(reference: np.ndarray, delivered: np.ndarray, box: tuple[int, int, int, int]) -> tuple[int, int] | None:
    """以一小塊不透明的臉尋找完全相同的位置。只接受整數平移，找不到就是重畫、縮放、旋轉或重新壓縮過。"""
    left, top, right, bottom = box
    piece = reference[top:bottom, left:right, :3]
    first = piece[0, 0]
    window = delivered[max(0, top - REACH[1]):bottom + REACH[1], max(0, left - REACH[0]):right + REACH[0], :3]
    rows, columns = np.nonzero((window[:window.shape[0] - piece.shape[0] + 1, :window.shape[1] - piece.shape[1] + 1] == first).all(axis=-1))
    for y, x in zip(rows, columns):
        if (window[y:y + piece.shape[0], x:x + piece.shape[1]] == piece).all():
            return int(x + max(0, left - REACH[0]) - left), int(y + max(0, top - REACH[1]) - top)
    return None


def head_region() -> np.ndarray:
    """模板的頭部，不含脖子下緣會羽化的 14 列。"""
    region = study.polygon(study.HEAD, checks.SIZE) == 1
    region[219:] = False
    return region


def compare(body: checks.Body, delivered: np.ndarray) -> dict:
    """新造型與 default 的比較，原圖座標。"""
    reference = np.asarray(Image.open(body.reference).convert("RGBA"))
    face = overlays.face_mask([list(point) for point in body.outline], reference.shape[:2])
    columns, rows = [x for x, _ in body.outline], [y for _, y in body.outline]
    centre = ((min(columns) + max(columns)) // 2, (min(rows) + max(rows)) // 2)
    result: dict = {"shift": find_shift(reference, delivered, (centre[0] - 16, centre[1] - 4, centre[0] + 16, centre[1] + 20))}
    if result["shift"] is None:
        # 沒有相同的地方時，估計差在哪裡，供美術端判斷。
        points = measure.grid(face)
        flat = delivered[..., :3] * (delivered[..., 3:] / 255) + np.array(measure.BACKDROP) * (1 - delivered[..., 3:] / 255)
        plain = reference[..., :3] * (reference[..., 3:] / 255) + np.array(measure.BACKDROP) * (1 - reference[..., 3:] / 255)
        near = np.s_[:420]
        starts = [(1.0, 0.0, points[:, 0].mean() + x, points[:, 1].mean()) for x in range(-160, 161, 20)]
        best = max((measure.fit(measure.luma(plain)[near], measure.luma(flat)[near], points, start) for start in starts), key=lambda item: item[1])
        result["estimate"] = {"scale": round(float(best[0][0]), 4), "angle": round(float(best[0][1]), 2), "dx": round(float(best[0][2] - points[:, 0].mean()), 2), "dy": round(float(best[0][3] - points[:, 1].mean()), 2), "correlation": round(best[1], 4)}
        return result
    moved, place = shifted(reference, result["shift"]), lambda mask: np.roll(mask, (result["shift"][1], result["shift"][0]), axis=(0, 1))
    gap = overlays.difference(moved[:420], delivered[:420])
    lock, head = place(study.lock_zone(face))[:420], place(head_region())[:420]
    result |= {"locked": int((gap[lock] > 0).sum()), "locked_area": int(lock.sum()), "head": int((gap[head & ~lock] > 0).sum()), "head_max": round(float(gap[head & ~lock].max(initial=0)), 1)}
    return result


def check(path: pathlib.Path) -> int:
    delivered = load(path)
    body = checks.registered_bodies(overlays.load_sets())["char_yuan_default_body"]
    item = checks.Item(path.name, "yuan/growth3", checks.REFERENCE)
    checks.check_base(item, delivered)
    print("基礎立繪的規格：", "符合" if item.decision == checks.PASS else item.decision, *(f"\n  {note.message}" for note in item.notes if note.level != "info"))
    found = compare(body, delivered)
    if found["shift"] is None:
        print("臉與 default 沒有逐像素相同的地方，不能沿用表情。估計的差異：", json.dumps(found["estimate"], ensure_ascii=False))
        return 1
    print(f"頭部相對於 default 平移 {found['shift']}；臉部輪廓與往外 {study.LOCK} 像素內，{found['locked']} 個像素不同（必須是 0）；其餘頭髮、耳朵與脖子有 {found['head']} 個像素不同，最多 {found['head_max']} 階")
    usable = not found["locked"] and item.decision != checks.REJECT
    print("可以進行沿用表情的試作" if usable else "不能沿用表情")
    if found["head"]:
        print("頭髮或耳朵與模板不同，請由人確認這是造型需要的改變")
    return 0 if usable else 1


def template(folder: pathlib.Path) -> None:
    """固定頭部的模板，以及各區域的說明圖。位置已經移到造型稿的姿勢。"""
    folder.mkdir(parents=True, exist_ok=True)
    body = checks.registered_bodies(overlays.load_sets())["char_yuan_default_body"]
    reference = np.asarray(Image.open(body.reference).convert("RGBA")).copy()
    inside = study.polygon(study.HEAD, checks.SIZE) > 0
    reference[~inside] = 0
    head = shifted(reference, study.SHIFT)
    Image.fromarray(head).save(folder / "yuan-growth3-head.png", optimize=True)
    face = overlays.face_mask([list(point) for point in body.outline], reference.shape[:2])
    roll = lambda mask: np.roll(mask, (study.SHIFT[1], study.SHIFT[0]), axis=(0, 1))
    lock, solid = roll(study.lock_zone(face)), roll(head_region()) & (head[..., 3] > 0)
    neck = (head[..., 3] > 0) & ~solid & ~lock
    flat = head[..., :3] * (head[..., 3:] / 255) + 210 * (1 - head[..., 3:] / 255)
    for mask, colour in ((solid & ~lock, (255, 150, 0)), (lock, (230, 30, 30)), (neck, (30, 140, 255))):
        flat[mask] = flat[mask] * 0.55 + np.array(colour) * 0.45
    # 只裁出頭部附近放大。
    left, top, right, bottom = 290, 0, 610, 330
    shown = Image.fromarray(flat.astype(np.uint8)).crop((left, top, right, bottom)).resize((960, 990), Image.LANCZOS)
    pen = ImageDraw.Draw(shown)
    for x in range(300, right, 50):
        pen.line([((x - left) * 3, 0), ((x - left) * 3, 990)], fill=(120, 120, 120))
        pen.text(((x - left) * 3 + 3, 3), str(x), fill="black")
    for y in range(50, bottom, 50):
        pen.line([(0, (y - top) * 3), (960, (y - top) * 3)], fill=(120, 120, 120))
        pen.text((3, (y - top) * 3 + 3), str(y), fill="black")
    shown.save(folder / "yuan-growth3-zones.webp", quality=88, method=6)
    Image.fromarray(np.where(lock, 255, 0).astype(np.uint8)).save(folder / "yuan-growth3-lock-mask.png", optimize=True)


def main() -> int:
    if "--template" in sys.argv:
        template(pathlib.Path(sys.argv[sys.argv.index("--template") + 1]))
        return 0
    return check(pathlib.Path(sys.argv[1]))


if __name__ == "__main__":
    sys.exit(main())
