#!/usr/bin/env python3
"""跨造型共用表情的研究：四種方案與反例。ART-OPT-009，只供研究，不產生正式素材。

許知遠的 growth3 只有造型稿，沒有基礎立繪。這裡以核准 default 的頭部接上造型稿放大的身體，當成**模擬**的 growth3，只用來測試流程與檢查。
它的身體是放大 1.87 倍的造型稿，畫質不合格，不可交付，也不可當成核准的立繪。
三道檢查：official 為現行的正式表情驗收，head_lock 比較兩套基礎立繪的臉，provenance 比較成品與已核准的表情。後兩者只在這個研究裡。
用法：python3 tools/art/experiments/outfit_study.py 美術分支解出的目錄，約兩分半鐘，結果在 build/art/outfit/
"""
from __future__ import annotations

import concurrent.futures
import dataclasses
import hashlib
import json
import pathlib
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

sys.path[:0] = [str(pathlib.Path(__file__).resolve().parent), str(pathlib.Path(__file__).resolve().parents[1])]
import delivery_checks as checks  # noqa: E402
import outfit_measure as measure  # noqa: E402
import overlays  # noqa: E402
import trial_artists  # noqa: E402

ROOT, WORK = measure.ROOT, measure.WORK
# 已正式核准的真實表情。校驗碼與 docs/images/<批次>/reviews.json 相同，由測試核對。
APPROVED = {"yuan": ("p14g", "determined"), "mu": ("p14c", "surprised"), "tang": ("p14f", "troubled"), "zhou": ("p14b", "smile")}
NAMES = {"yuan": "許知遠", "mu": "江沐禾", "tang": "唐心妍", "zhou": "周以辰"}
# 比較兩套基礎立繪時，由臉部輪廓往外多看幾個像素。許知遠的領子離輪廓約 11 像素，12 像素就會碰到領子。
LOCK = 8
# 造型稿上 growth3 的範圍，以及頭部以下才取用的界線（稿上座標）。
FIGURE = (745, 0, 1055, 887)
CUT = [(745, 129), (861, 129), (863, 122), (904, 122), (906, 119), (914, 119), (924, 125), (937, 134), (952, 143), (975, 152), (1000, 170), (1024, 215), (1055, 215), (1055, 887), (745, 887)]
# 核准立繪的頭與脖子，不含領子（原圖座標）。
HEAD = [(380, 0), (640, 0), (640, 186), (559, 188), (558, 202), (548, 214), (535, 224), (520, 231), (505, 233), (490, 231), (477, 224), (471, 210), (464, 205), (380, 205)]
# 模擬的 growth3 把頭移到造型稿的位置，只差整數像素。只往左移，頭頂才會留在 y 6～25 之內。
SHIFT = (-73, 0)
FOOT = (508, 1528)


# ---- 素材 ----

def pictures(character: str, archive: pathlib.Path) -> tuple[checks.Prepared, np.ndarray]:
    """核准的立繪與核准的表情，遊戲畫布座標。"""
    sets = overlays.load_sets()
    name = f"{character}/default"
    found = {key: record for key, record in trial_artists.load().items() if key == name}
    sets = sets | {"sets": sets["sets"] + [trial_artists.as_set(key, record, archive) for key, record in found.items()]}
    prepared = checks.Prepared.load(checks.registered_bodies(sets)[checks.body_id(name)])
    batch, expression = APPROVED[character]
    path = f"characters/{character}/default/{expression}.png"
    record = json.loads((ROOT / "docs/images" / batch / "reviews.json").read_text(encoding="utf-8"))["items"][path]
    source = archive / batch / path
    if record["status"] != "APPROVED" or hashlib.sha256(source.read_bytes()).hexdigest() != record["sha256"]:
        raise SystemExit(f"{source} 不是核准的表情")
    return prepared, checks.on_canvas(np.asarray(Image.open(source).convert("RGBA")), prepared)


def polygon(points: list, size: tuple[int, int], soft: float = 0) -> np.ndarray:
    mask = Image.new("L", size)
    ImageDraw.Draw(mask).polygon([tuple(point) for point in points], fill=255)
    return np.asarray(mask.filter(ImageFilter.GaussianBlur(soft)) if soft else mask).astype(np.float64) / 255


def cut_out(sheet: Image.Image) -> Image.Image:
    """由造型稿去背。背景是平滑的漸層，以左右兩側逐列內插。邊緣很粗略，只供模擬。"""
    part = np.asarray(sheet.convert("RGB").crop(FIGURE)).astype(np.float64)
    left, right = part[:, 2:8].mean(axis=1), part[:, -8:-2].mean(axis=1)
    ramp = np.linspace(0, 1, part.shape[1])[None, :, None]
    gap = np.abs(part - (left[:, None] * (1 - ramp) + right[:, None] * ramp)).max(axis=-1)
    # 人物右側有背光的光暈，腳邊有地面的陰影，門檻要高一些。
    limit = np.where(np.arange(part.shape[0])[:, None] > 795, 44, 26)
    # 肩膀上方的光暈是灰的，外套是紅的。
    glow = (np.arange(part.shape[1])[None] > 880 - FIGURE[0]) & (np.arange(part.shape[0])[:, None] < 230) & (part[..., 0] - part[..., 2] < 22) & (part.mean(axis=-1) > 85)
    gap = np.where(glow, 0, gap)
    solid = Image.fromarray(((gap > limit) * 255).astype(np.uint8)).filter(ImageFilter.MaxFilter(5)).filter(ImageFilter.MinFilter(5))
    outside = solid.convert("L")
    ImageDraw.floodfill(outside, (0, 0), 128)
    ImageDraw.floodfill(outside, (outside.width - 1, 0), 128)
    # 兩腿之間的背景沒有和外側相連。
    for point in ((921 - FIGURE[0], 795), (921 - FIGURE[0], 770)):
        if outside.getpixel(point) == 0:
            ImageDraw.floodfill(outside, point, 128)
    inside = Image.fromarray(np.where(np.asarray(outside) == 128, 0, 255).astype(np.uint8)).filter(ImageFilter.MinFilter(3)).filter(ImageFilter.GaussianBlur(0.6))
    alpha = np.asarray(inside).copy()
    # 鞋底以下是地面的陰影。
    alpha[834:] = 0
    return Image.fromarray(np.dstack([part.astype(np.uint8), alpha]))


def drawn(archive: pathlib.Path, scale: float, face: tuple[float, float]) -> Image.Image:
    """造型稿的整個 growth3 放大到正式立繪的大小，頭部對在 SHIFT 之後的位置。face 是稿上的臉部中心。"""
    figure = cut_out(Image.open(archive / measure.SHEET))
    head = measure.grid(measure.Head().face).mean(axis=0)
    size = (round(figure.width / scale), round(figure.height / scale))
    large = figure.resize(size, Image.LANCZOS)
    place = (round(head[0] + SHIFT[0] - (face[0] - FIGURE[0]) / scale), round(head[1] + SHIFT[1] - (face[1] - FIGURE[1]) / scale))
    result = Image.new("RGBA", checks.SIZE)
    result.paste(large, place)
    return result


def simulated_base(archive: pathlib.Path, whole: Image.Image, scale: float, face: tuple[float, float]) -> Image.Image:
    """方案 D 的模擬立繪：核准 default 的頭部原樣平移，下面接造型稿的身體。"""
    head = measure.grid(measure.Head().face).mean(axis=0) + SHIFT
    points = [((x - face[0]) / scale + head[0], (y - face[1]) / scale + head[1]) for x, y in CUT]
    body = np.asarray(whole).astype(np.float64).copy()
    body[..., 3] *= polygon(points, checks.SIZE)
    source = Image.new("RGBA", checks.SIZE)
    reference = Image.open(measure.Head().body.reference).convert("RGBA")
    # 沿用原圖的 Alpha。再去背一次會改變半透明的髮絲邊緣，立繪比對就不是 0。
    source.paste(reference, SHIFT)
    top = np.asarray(source).astype(np.float64)
    # 只在脖子的下緣羽化。頭髮與臉不受影響。
    moved = [(x + SHIFT[0], y + SHIFT[1]) for x, y in HEAD]
    weight = np.where(np.arange(checks.SIZE[1])[:, None] < 219 + SHIFT[1], polygon(moved, checks.SIZE), polygon(moved, checks.SIZE, 1.6) * polygon(moved, checks.SIZE))
    over = top[..., 3] / 255 * weight
    # 造型稿的脖子配合核准立繪的膚色，否則接合處會有一條線。
    joint = np.s_[222 + SHIFT[1]:229 + SHIFT[1], 492 + SHIFT[0]:520 + SHIFT[0]]
    below = np.s_[238 + SHIFT[1]:246 + SHIFT[1], 492 + SHIFT[0]:520 + SHIFT[0]]
    gain = top[joint][..., :3].mean(axis=(0, 1)) / body[below][..., :3].mean(axis=(0, 1))
    skin = (body[..., 0] > body[..., 2] + 35) & (body[..., 0] > 120) & (np.arange(checks.SIZE[1])[:, None] < 275)
    body[skin, :3] = (body[skin, :3] * gain).clip(0, 255)
    alpha = over + body[..., 3] / 255 * (1 - over)
    colour = (top[..., :3] * over[..., None] + body[..., :3] * (body[..., 3] / 255 * (1 - over))[..., None]) / np.maximum(alpha, 1e-6)[..., None]
    result = np.dstack([colour.round(), (alpha * 255).round()]).clip(0, 255).astype(np.uint8)
    # 完全屬於頭部的像素原樣複製，不經過混合，連 1 階的捨入誤差都不能有。
    exact = (weight == 1) & ((top[..., 3] >= 240) | (body[..., 3] == 0)) & (top[..., 3] > 0)
    result[exact] = np.asarray(source)[exact]
    return Image.fromarray(result)


def register(picture: Image.Image, path: pathlib.Path, prepared: checks.Prepared) -> checks.Prepared:
    """以新的基礎立繪建立驗收用的資料。臉部輪廓與五官只做整數平移，覆蓋範圍重新對齊 16 像素的格線。"""
    picture.save(path)
    old, foot = prepared.body, FOOT
    dx = SHIFT[0] + old.foot[0] - foot[0]
    dy = SHIFT[1] + old.foot[1] - foot[1]
    face = tuple((x + dx, y + dy) for x, y in old.face)
    middle = (min(x for x, _ in face) + max(x for x, _ in face)) // 2
    area = (round((middle - 96) / overlays.GRID) * overlays.GRID, old.patch[1], 192, 192)
    overlays._check_area(list(area), "growth3")
    overlays._check_face([list(point) for point in face], list(area), "growth3")
    body = dataclasses.replace(old, name="char_yuan_growth3_body", reference=path, foot=foot, patch=area, face=face, boxes=tuple((a + dx, b + dy, c + dx, d + dy) for a, b, c, d in old.boxes))
    return checks.Prepared.load(body)


def recoloured(prepared: checks.Prepared) -> checks.Prepared:
    """其他三位沒有首發造型的素材，把下巴以下換色代替另一套服裝。頭部完全不變。"""
    canvas, source = prepared.canvas.copy(), prepared.source.copy()
    chin = max(y for _, y in prepared.body.face) + LOCK + 1
    for pixels, start in ((canvas, chin), (source, chin - prepared.body.offset[1])):
        pixels[start:, :, :3] = pixels[start:, :, :3][..., [2, 0, 1]]
    return dataclasses.replace(prepared, canvas=canvas, source=source)


# ---- 三道檢查 ----

def differs(prepared: checks.Prepared, first: np.ndarray, second: np.ndarray) -> np.ndarray:
    """臉部輪廓附近 40 像素內看得到的差異。反例都不會改到更遠的地方，整張畫布比較會慢 20 倍。"""
    columns, rows = [x for x, _ in prepared.body.face], [y for _, y in prepared.body.face]
    near = np.s_[max(0, min(rows) - 40):max(rows) + 40, max(0, min(columns) - 40):max(columns) + 40]
    result = np.zeros(prepared.face.shape)
    result[near] = overlays.difference(first[near], second[near])
    return result


def offset_between(old: checks.Prepared, new: checks.Prepared) -> tuple[int, int]:
    return new.body.face[0][0] - old.body.face[0][0], new.body.face[0][1] - old.body.face[0][1]


def moved_to(pixels: np.ndarray, shift: tuple[int, int]) -> np.ndarray:
    return np.roll(pixels, (shift[1], shift[0]), axis=(0, 1))


def lock_zone(face: np.ndarray, reach: int = LOCK) -> np.ndarray:
    """臉部輪廓以內，加上直線距離 reach 像素以內。方形的膨脹在斜角會多到 11 像素，碰到許知遠的領子。"""
    rows, columns = np.nonzero(face)
    top, left = max(0, rows.min() - reach), max(0, columns.min() - reach)
    part = face[top:rows.max() + reach + 1, left:columns.max() + reach + 1]
    result = part.copy()
    for dy in range(-reach, reach + 1):
        for dx in range(-reach, reach + 1):
            if dy * dy + dx * dx <= reach * reach:
                shifted = np.zeros_like(part)
                shifted[max(0, dy):part.shape[0] + min(0, dy), max(0, dx):part.shape[1] + min(0, dx)] = part[max(0, -dy):part.shape[0] - max(0, dy), max(0, -dx):part.shape[1] - max(0, dx)]
                result |= shifted
    whole = np.zeros_like(face)
    whole[top:top + part.shape[0], left:left + part.shape[1]] = result
    return whole


def head_lock(old: checks.Prepared, new: checks.Prepared, canvas: np.ndarray | None = None) -> int:
    """兩套基礎立繪，臉部輪廓以內與往外 LOCK 像素，看得到的差異有幾個像素。必須是 0。"""
    shown = new.canvas if canvas is None else canvas
    near = lock_zone(new.face)
    return int((differs(new, moved_to(old.canvas, offset_between(old, new)), shown)[near] > 0).sum())


def expected(old: checks.Prepared, approved: np.ndarray, new: checks.Prepared) -> np.ndarray:
    """方案 D 的成品只有一個正確答案：新立繪，臉部輪廓以內換成已核准的表情。"""
    return overlays.target(new.canvas, moved_to(approved, offset_between(old, new)), new.face)


def provenance(prepared: checks.Prepared, wanted: np.ndarray, delivered: np.ndarray) -> int:
    return int((differs(prepared, wanted, delivered) > 0).sum())


def official(prepared: checks.Prepared, canvas: np.ndarray) -> dict:
    """現行的正式表情驗收，與 accept_delivery.py 呼叫同一個函式。門檻完全沿用。"""
    dx, dy = prepared.body.offset
    source = prepared.source.copy()
    top, left = max(0, dy), max(0, dx)
    part = canvas[top:top + source.shape[0], left:left + source.shape[1]]
    shown = source[top - dy:top - dy + part.shape[0], left - dx:left - dx + part.shape[1]]
    face = prepared.face[top:top + part.shape[0], left:left + part.shape[1]]
    shown[face, :3] = part[face, :3]
    outside = (differs(prepared, prepared.canvas, canvas) > 0) & ~prepared.face
    shown[outside[top:top + part.shape[0], left:left + part.shape[1]]] = part[outside[top:top + part.shape[0], left:left + part.shape[1]]]
    item = checks.Item("study", "study/study", "study")
    checks.check_expression(item, source, prepared)
    return {"decision": item.decision, "codes": sorted({note.code for note in item.notes if note.level == checks.REJECT}), "review": sorted({note.code for note in item.notes if note.level == checks.REVIEW}), "confirm": len(item.confirm)}


# ---- 反例 ----

def faults(old: checks.Prepared, approved: np.ndarray, new: checks.Prepared) -> dict[str, tuple[checks.Prepared, np.ndarray, np.ndarray]]:
    """名稱: (基礎立繪, 交付圖, 正確答案)。前半是表情做錯，後半是基礎立繪做錯。"""
    good, face = expected(old, approved, new), new.face
    neutral, source = new.canvas, moved_to(approved, offset_between(old, new))
    boxes = dict(zip(overlays.FEATURES, new.body.boxes))
    result = {"正確的沿用": (new, good, good)}

    def inside(pixels: np.ndarray, where: np.ndarray = face) -> np.ndarray:
        shown = good.copy()
        shown[where & face, :3] = pixels[where & face, :3].round().clip(0, 255).astype(np.uint8) if pixels.dtype != np.uint8 else pixels[where & face, :3]
        return shown

    for label, shift in (("左 1", (-1, 0)), ("右 1", (1, 0)), ("上 1", (0, -1)), ("下 1", (0, 1))):
        result[f"整張臉偏移：{label}"] = (new, inside(moved_to(source, shift)), good)
    result["整張臉偏移：右 0.5"] = (new, inside((source.astype(np.float64) + moved_to(source, (1, 0))) / 2), good)

    def box_mask(name: str, grow: int = 2) -> np.ndarray:
        left, top, right, bottom = boxes[name]
        mask = np.zeros(face.shape, bool)
        mask[top - grow:bottom + grow, left - grow:right + grow] = True
        return mask

    brow, rows, columns = boxes["brow_r"], *np.nonzero(box_mask("brow_r"))
    outer = np.zeros(face.shape, bool)
    keep = columns > brow[2] - (brow[2] - brow[0]) // 3
    outer[rows[keep], columns[keep]] = True
    skin = np.median(good[brow[3] + 1:brow[3] + 4, brow[0]:brow[2], :3].reshape(-1, 3), axis=0)
    flat = np.broadcast_to(np.append(skin, 255.0), (*face.shape, 4))
    result["眉毛截斷：右眉外側三分之一"] = (new, inside(flat, outer), good)
    result["眉毛缺少：右眉"] = (new, inside(flat, box_mask("brow_r", 0)), good)
    for step in (1, 2, 4):
        result[f"眼睛錯位：右眼右移 {step}"] = (new, inside(moved_to(source, (step, 0)), box_mask("eye_r")), good)
    left, top, right, bottom = boxes["mouth"]
    corner = np.zeros(face.shape, bool)
    corner[top - 6:bottom, right - 14:right + 6] = True
    result["雙重嘴角：保留普通的右嘴角"] = (new, inside(np.minimum(source, neutral), corner), good)
    for levels in (1, 3, 10):
        result[f"膚色不一致：整張臉亮 {levels} 階"] = (new, inside(source.astype(np.float64) + levels), good)
    middle = (min(y for _, y in new.body.face) + max(y for _, y in new.body.face)) / 2
    ramp = ((middle - np.arange(face.shape[0])) / 60).clip(0, 1)[:, None, None] * 10
    result["膚色不一致：額頭亮 10 階，往下漸弱"] = (new, inside(source.astype(np.float64) + ramp), good)
    changed = differs(new, neutral, good) > 2
    # 只換上五官的中央，周圍 3 像素留著原本的臉。
    core = np.asarray(Image.fromarray(changed).convert("L").filter(ImageFilter.MaxFilter(5)).filter(ImageFilter.MinFilter(11))) > 0
    result["邊緣殘影：只換五官中央"] = (new, inside(neutral, ~core), good)
    result["邊緣殘影：與普通混合 30%"] = (new, inside(source * 0.7 + neutral * 0.3), good)
    wide = np.asarray(Image.fromarray(face).convert("L").filter(ImageFilter.MaxFilter(3))) > 0
    leak = good.copy()
    leak[wide & ~face, :3] = (leak[wide & ~face, :3].astype(int) + 20).clip(0, 255).astype(np.uint8)
    result["改到輪廓外 1 像素"] = (new, leak, good)

    def other_base(canvas: np.ndarray, shown: np.ndarray | None = None) -> tuple:
        """基礎立繪本身就和 default 不同，表情照樣沿用。"""
        source_pixels = new.source.copy()
        dx, dy = new.body.offset
        area = np.s_[dy:dy + source_pixels.shape[0], dx:dx + source_pixels.shape[1]] if dx >= 0 and dy >= 0 else None
        part = canvas[area]
        source_pixels[:part.shape[0], :part.shape[1]] = part
        base = dataclasses.replace(new, canvas=canvas, source=source_pixels)
        # 正確答案應該跟著新立繪的頭，這裡沒有，因此只和「臉應該與立繪對齊」的答案比較。
        return base, overlays.target(canvas, source, face), overlays.target(canvas, source, face) if shown is None else shown

    def head_moved(shift: tuple[int, int]) -> np.ndarray:
        """整個頭移動，身體不動。"""
        limit = max(y for _, y in new.body.face) + LOCK + 4
        canvas = new.canvas.copy()
        canvas[:limit] = moved_to(new.canvas, shift)[:limit]
        return canvas

    for label, shift in (("左 1", (-1, 0)), ("右 1", (1, 0)), ("上 1", (0, -1)), ("下 1", (0, 1))):
        canvas = head_moved(shift)
        result[f"立繪的頭偏移：{label}"] = other_base(canvas, overlays.target(canvas, moved_to(source, shift), face))
    strand = Image.fromarray(new.canvas.copy())
    first = min(new.body.face, key=lambda point: point[1])
    ends = [(first[0] - 8, first[1] - 24), (first[0] - 14, first[1] + 4), (first[0] - 10, first[1] + 30)]
    ImageDraw.Draw(strand).line(ends, fill=(40, 30, 28, 255), width=3, joint="curve")
    canvas = np.asarray(strand).copy()
    canvas[..., 3] = new.canvas[..., 3]
    with_strand = overlays.target(canvas, source, face)
    hair = differs(new, canvas, new.canvas) > 0
    with_strand[hair] = canvas[hair]
    result["瀏海遮擋：新造型多一束瀏海"] = other_base(canvas, with_strand)
    brighter = new.canvas.astype(np.float64)
    brighter[..., :3][near_head(new)] += 3
    brighter = brighter.round().clip(0, 255).astype(np.uint8)
    lit = source.copy()
    lit[..., :3] = (lit[..., :3].astype(int) + 3).clip(0, 255)
    result["立繪的頭亮 3 階"] = other_base(brighter, overlays.target(brighter, lit, face))
    return result


def near_head(prepared: checks.Prepared) -> np.ndarray:
    """臉部輪廓往外 24 像素，代表整顆頭一起變色。"""
    return np.asarray(Image.fromarray(prepared.face).convert("L").filter(ImageFilter.MaxFilter(49))) > 0


def study_artist(character: str, archive: pathlib.Path) -> tuple[str, dict]:
    old, approved = pictures(character, archive)
    if character == "yuan":
        new = checks.Prepared.load(dataclasses.replace(json_body(old), reference=WORK / "growth3-simulated.png"))
    else:
        new = recoloured(old)
    rows = {}
    for label, (base, delivered, wanted) in faults(old, approved, new).items():
        found = official(base, delivered)
        # 基礎立繪已經不同時，provenance 仍以「新立繪加上已核准的臉」為準，因此看不出立繪的問題。
        wrong = differs(base, wanted, delivered)
        rows[label] = {"official": found["decision"], "codes": found["codes"], "review": found["review"], "head_lock": head_lock(old, base), "provenance": provenance(base, expected(old, approved, base), delivered),
                       "truth": int((wrong > 0).sum()), "largest": round(float(wrong.max()), 1)}
    return character, {"rows": rows, "share_file": overlays.check_sharing(moved_to(old.canvas, offset_between(old, new)), new.canvas, list(new.body.patch)).values, "confirm": official(new, expected(old, approved, new))["confirm"]}


def json_body(old: checks.Prepared) -> checks.Body:
    """register() 存下的座標，平行處理時各自讀取。"""
    record = json.loads((WORK / "growth3-body.json").read_text(encoding="utf-8"))
    return dataclasses.replace(old.body, name="char_yuan_growth3_body", foot=tuple(record["foot"]), patch=tuple(record["patch"]), face=tuple(map(tuple, record["face"])), boxes=tuple(map(tuple, record["boxes"])))


def prepare(archive: pathlib.Path) -> dict:
    """產生模擬的 growth3。回傳造型稿頭部的量測。"""
    WORK.mkdir(parents=True, exist_ok=True)
    (ROOT / "build/.gdignore").touch()
    row = json.loads((WORK / "measure.json").read_text(encoding="utf-8"))["outfits"]["growth3"]
    whole = drawn(archive, row["scale"], (row["x"], row["y"]))
    whole.save(WORK / "growth3-sheet.png")
    old, _ = pictures("yuan", archive)
    new = register(simulated_base(archive, whole, row["scale"], (row["x"], row["y"])), WORK / "growth3-simulated.png", old)
    (WORK / "growth3-body.json").write_text(json.dumps({"foot": new.body.foot, "patch": new.body.patch, "face": new.body.face, "boxes": new.body.boxes}), encoding="utf-8")
    return row


def main() -> int:
    archive = pathlib.Path(sys.argv[1]).resolve()
    if not (WORK / "measure.json").exists():
        raise SystemExit("請先執行 outfit_measure.py")
    prepare(archive)
    with concurrent.futures.ProcessPoolExecutor(4) as pool:
        # 每位藝人約兩分鐘，退件的反例會再嘗試自動對齊，最花時間。
        report = dict(pool.map(study_artist, APPROVED, [archive] * 4))
    (WORK / "study.json").write_text(json.dumps(report, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    for character, result in report.items():
        print(NAMES[character], "共用檔案", result["share_file"], "人工確認", result["confirm"], "項")
        for label, row in result["rows"].items():
            print(f"  {label}｜正式 {row['official']} {','.join(row['codes'] + row['review'])}｜立繪比對 {row['head_lock']}｜來源比對 {row['provenance']}｜實際錯 {row['truth']} 像素，最多 {row['largest']} 階")
    return 0


if __name__ == "__main__":
    sys.exit(main())
