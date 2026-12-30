"""表情覆蓋圖：設定檔、差異範圍、遮罩、合成與檢查。需要 Pillow 與 numpy。

圖片一律是 1136×1704 畫布上的 RGBA 陣列。基礎立繪與完整表情圖都經過相同的去背與平移，因此逐像素對齊。
所有門檻集中在 LIMITS。它們由 experiments/overlay_acceptance.py 的正反例決定，不可為了讓某張圖通過而調整。
"""
from __future__ import annotations

import json
import pathlib
from dataclasses import dataclass, field

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

from build_official_art import CANVAS, FOOT, clean_alpha

ROOT = pathlib.Path(__file__).resolve().parents[2]
SETS = ROOT / "tools/art/expression_sets.json"
MANIFEST = ROOT / "data/art_manifest.json"
EXPRESSIONS = ("neutral", "smile", "happy", "confident", "determined", "tired", "disappointed", "troubled", "surprised")
NEUTRAL = "neutral"
FEATHER = 10
# mipmap 逐層減半。位置與大小不是這個數的倍數時，縮小顯示會與立繪錯開。
GRID = 16
# 差值超過這個色階才算改變。低於它的多半是重新存檔的雜訊。
CHANGED = 12

LIMITS = {
    "alpha": 2,  # 輪廓：任何像素的 Alpha 最多差幾階
    "ring_mean": 1.8,  # 羽化帶：與立繪的平均差。膚色整體差 2 階就會超過
    "ring_p99": 8.0,  # 羽化帶：99% 的像素不超過
    "outside_pixels": 0,  # 臉部輪廓以外改變的像素數，包含覆蓋範圍內的頭髮、耳環與領口
    "outside_mean": 1.8,  # 臉部輪廓以外的平均差，擋下低於 CHANGED 但遍布整張的色差
    "beside_mean": 1.8,  # 覆蓋圖會畫到的頭髮、耳朵與配件的平均差。人物很大，整張平均看不出這一小塊
    "beside_p99": 8.0,  # 同一範圍 99% 的像素不超過
    "uncovered_pixels": 0,  # 改變了卻沒有完全蓋住的像素數，大於 0 就會看到原本的五官
    "shared_pixels": 0,  # 共用的服裝之間，作用範圍內不同的像素數，差 1 階也算。覆蓋圖會把臉旁的配件一起換成擁有者的版本
    "neutral": 2,  # 交付的普通表情與核准立繪的最大差
}


class InvalidSets(ValueError):
    """表情設定不合法。"""


@dataclass(frozen=True)
class Problem:
    code: str
    message: str


@dataclass
class Check:
    """一張完整表情圖的檢查結果。values 是量到的數字，沒有問題時也會保留。"""

    values: dict = field(default_factory=dict)
    problems: list[Problem] = field(default_factory=list)

    def limit(self, name: str, value: float, code: str, message: str) -> None:
        self.values[name] = round(float(value), 3)
        if value > LIMITS[name]:
            self.problems.append(Problem(code, f"{message}：{value:.4g}，上限 {LIMITS[name]}"))


def load_sets(path: pathlib.Path = SETS, manifest: pathlib.Path = MANIFEST) -> dict:
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
        bodies = {asset["id"]: asset for asset in json.loads(manifest.read_text(encoding="utf-8"))["assets"] if asset["category"] == "character_body"}
    except (OSError, UnicodeDecodeError, json.JSONDecodeError, KeyError) as error:
        raise InvalidSets(f"無法讀取表情設定：{error}") from error
    _require(isinstance(data, dict) and set(data) == {"schema", "canvas", "expressions", "sets"} and data["schema"] == 1, "根節點的欄位或版本不符")
    _require(data["canvas"] == list(CANVAS), "畫布與 build_official_art.py 不同")
    _check_expressions(data["expressions"])
    owners: dict[str, str] = {}
    for record in data["sets"]:
        name = record.get("id")
        _require(set(record) == {"id", "patch", "face", "patches", "full", "bodies"}, f"{name} 的欄位不符")
        _check_area(record["patch"], name)
        _check_face(record["face"], record["patch"], name)
        _require(bool(record["bodies"]), f"{name} 沒有任何服裝")
        for body, source in record["bodies"].items():
            _require(body in bodies, f"{name} 的 {body} 不在美術清單")
            _require(body not in owners, f"{body} 同時屬於 {owners.get(body)} 與 {name}")
            owners[body] = name
            _require(set(source) == {"reference", "foot"} and len(source["foot"]) == 2, f"{body} 需要 reference 與 foot")
            _require(covers_face(record["patch"], bodies[body]), f"{name} 的覆蓋範圍沒有包含 {body} 的臉部與羽化")
        for expression in record["patches"]:
            _require(expression in EXPRESSIONS, f"{name} 的表情 {expression} 未定義")
        _require(not record["patches"] or NEUTRAL in record["patches"], f"{name} 有覆蓋圖時必須包含 neutral，否則切換表情時皮膚會閃動")
        for body, expressions in record["full"].items():
            _require(body in record["bodies"], f"{name} 的 full 列出了不屬於這組的 {body}")
            _require(set(expressions) <= set(EXPRESSIONS) - {NEUTRAL}, f"{name} 的 full 含有未定義的表情或 neutral")
            _require(not set(expressions) & set(record["patches"]), f"{name} 的同一種表情不可同時是覆蓋圖與整張立繪")
    _require(len({record["id"] for record in data["sets"]}) == len(data["sets"]), "組別 ID 重複")
    return data


def _check_expressions(records: list[dict]) -> None:
    _require([record.get("id") for record in records] == list(EXPRESSIONS), "表情必須剛好是九種，順序固定")
    fallbacks = {record["id"]: record.get("fallback") for record in records}
    _require(fallbacks[NEUTRAL] is None, "neutral 沒有回退對象")
    for name in EXPRESSIONS[1:]:
        _require(fallbacks[name] == NEUTRAL, f"{name} 只能直接回到 neutral，各表情不可互相替代")


def _check_area(area: list, name: str) -> None:
    _require(isinstance(area, list) and len(area) == 4 and all(type(value) is int and value % GRID == 0 for value in area), f"{name} 的 patch 必須是四個 {GRID} 的倍數")
    left, top, width, height = area
    _require(left >= 0 and top >= 0 and width > 2 * FEATHER and height > 2 * FEATHER and left + width <= CANVAS[0] and top + height <= CANVAS[1], f"{name} 的 patch 超出畫布")


def _check_face(points: list, area: list[int], name: str) -> None:
    """臉部輪廓的每一點都要在羽化帶以內，五官才會完全蓋住。"""
    _require(isinstance(points, list) and len(points) >= 3 and all(isinstance(point, list) and len(point) == 2 and all(type(value) is int for value in point) for point in points),
             f"{name} 的 face 必須是三個以上的整數座標")
    left, top, width, height = area
    _require(all(left + FEATHER <= x < left + width - FEATHER and top + FEATHER <= y < top + height - FEATHER for x, y in points), f"{name} 的 face 超出 patch 扣除羽化後的範圍")


def _require(condition: bool, message: str) -> None:
    if not condition:
        raise InvalidSets(message)


def covers_face(area: list[int], body: dict) -> bool:
    x, y, width, height = (value * size for value, size in zip(body["face"], body["size"] * 2))
    left, top, right, bottom = area[0] + FEATHER, area[1] + FEATHER, area[0] + area[2] - FEATHER, area[1] + area[3] - FEATHER
    return left <= x and top <= y and x + width <= right and y + height <= bottom


def to_canvas(source: Image.Image, foot: list[int]) -> np.ndarray:
    """與 build_official_art.py 相同的去背與平移，不縮放。"""
    canvas = Image.new("RGBA", CANVAS)
    offset = tuple(round(size * ratio) - at for size, ratio, at in zip(CANVAS, FOOT, foot))
    canvas.paste(clean_alpha(source), offset)
    return np.asarray(canvas)


def region(area: list[int]) -> tuple[slice, slice]:
    left, top, width, height = area
    return np.s_[top:top + height, left:left + width]


def face_mask(points: list[list[int]], shape: tuple[int, int]) -> np.ndarray:
    """臉部輪廓內側。只有這裡的像素可以隨表情改變。shape 為高與寬。"""
    mask = Image.new("1", (shape[1], shape[0]))
    ImageDraw.Draw(mask).polygon([tuple(point) for point in points], fill=1, outline=1)
    return np.asarray(mask)


def difference(first: np.ndarray, second: np.ndarray) -> np.ndarray:
    """玩家看得到的差異：合成到黑、白底色後，各通道差值的最大值。完全透明處的顏色不計。"""
    result = np.zeros(first.shape[:2])
    for back in (0.0, 255.0):
        shown = [image[..., :3] * (image[..., 3:] / 255) + back * (1 - image[..., 3:] / 255) for image in (first.astype(np.float64), second.astype(np.float64))]
        result = np.maximum(result, np.abs(shown[0] - shown[1]).max(axis=-1))
    return result


def changed_pixels(base: np.ndarray, full: np.ndarray) -> np.ndarray:
    return difference(base, full) > CHANGED


def clearance(changed: np.ndarray, weight: np.ndarray, reach: int = 16) -> int:
    """改變的像素離沒有完全蓋住的地方有多遠，最多量到 reach。

    縮小顯示時 mipmap 會平均相鄰的像素。五官太靠近羽化帶，兩者混在一起就會產生誤差。
    """
    if not changed.any():
        return reach
    partial = Image.fromarray(np.where(weight < 255, 255, 0).astype(np.uint8))
    for distance in range(reach):
        if (np.asarray(partial.filter(ImageFilter.MaxFilter(2 * distance + 1))) > 0)[changed].any():
            return distance
    return reach


def suggest_area(changed: np.ndarray) -> list[int] | None:
    """包含全部改變、羽化與對齊的最小範圍。沒有改變時為 None。"""
    rows, columns = np.flatnonzero(changed.any(axis=1)), np.flatnonzero(changed.any(axis=0))
    if not rows.size:
        return None
    return align([int(columns[0]) - FEATHER, int(rows[0]) - FEATHER, int(columns[-1] - columns[0]) + 1 + 2 * FEATHER, int(rows[-1] - rows[0]) + 1 + 2 * FEATHER])


def align(area: list[int] | tuple[int, ...], step: int = GRID) -> list[int]:
    """擴大到 step 的格線，並限制在畫布內。"""
    left, top = max(0, area[0] // step * step), max(0, area[1] // step * step)
    right, bottom = (min(limit // step * step, -(-(start + length) // step) * step) for start, length, limit in zip(area[:2], area[2:], CANVAS))
    return [left, top, right - left, bottom - top]


def feather_mask(size: tuple[int, int], width: int = FEATHER) -> np.ndarray:
    """中央完全不透明，邊緣漸淡到 0。size 為寬與高。"""
    def ramp(length: int) -> np.ndarray:
        distance = np.minimum(np.arange(length), np.arange(length)[::-1])
        return np.clip(distance / width, 0, 1)
    return (np.minimum(ramp(size[1])[:, None], ramp(size[0])[None]) * 255).round().astype(np.uint8)


def patch_masks(alpha: np.ndarray) -> tuple[np.ndarray, np.ndarray]:
    """覆蓋圖的硬邊與羽化遮罩。

    髮絲與輪廓的半透明像素不可疊兩次，否則邊緣會變粗，因此只在人物完全不透明的內側作用。
    """
    solid = Image.fromarray(np.where(alpha == 255, 255, 0).astype(np.uint8)).filter(ImageFilter.MinFilter(9))
    hard = np.asarray(solid)
    inside = np.asarray(solid.filter(ImageFilter.BoxBlur(3))).astype(int) * hard // 255
    return hard, np.minimum(inside, feather_mask((alpha.shape[1], alpha.shape[0]))).astype(np.uint8)


def build_patch(base: np.ndarray, full: np.ndarray, area: list[int], face: np.ndarray | None = None) -> np.ndarray:
    """臉部輪廓以內取自完整表情圖，以外一律沿用立繪，Alpha 是遮罩。省略 face 只用來製造反例。"""
    crop = full[region(area)]
    weight = patch_masks(base[region(area)][..., 3])[1]
    if face is not None:
        # 遮罩為 0 的地方也用立繪。畫面上看不到，但縮小顯示時會混進旁邊的像素。
        crop = np.where((face[region(area)] & (weight > 0))[..., None], crop, base[region(area)])
    return np.dstack([crop[..., :3], weight])


def compose(base: np.ndarray, patch: np.ndarray, area: list[int]) -> np.ndarray:
    """與 Godot 原型的著色器相同的混合。立繪的 Alpha 完全不變。"""
    result = base.copy()
    weight = patch[..., 3:].astype(np.float64) / 255
    below = base[region(area)][..., :3].astype(np.float64)
    result[region(area)][..., :3] = (below * (1 - weight) + patch[..., :3] * weight).round().astype(np.uint8)
    return result


def check_expression(base: np.ndarray, full: np.ndarray, area: list[int], face: np.ndarray, masks=patch_masks) -> Check:
    """face 是 face_mask 的結果，輪廓以外的改變一律不允許，即使在覆蓋範圍內。

    完整表情圖能不能安全地做成覆蓋圖。每一項都量測並回報，不因為前面失敗就跳過後面。masks 只供實驗比較其他遮罩。"""
    check = Check()
    if base.shape != full.shape:
        check.problems.append(Problem("size", f"尺寸不同：{base.shape[1]}×{base.shape[0]} 與 {full.shape[1]}×{full.shape[0]}"))
        return check
    outline = np.abs(base[..., 3].astype(int) - full[..., 3].astype(int))
    check.values["alpha_pixels"] = int((outline > LIMITS["alpha"]).sum())
    check.limit("alpha", outline.max(), "silhouette", "輪廓改變，頭部或身體可能移動，不能只換臉")
    changed = changed_pixels(base, full)
    weight = np.zeros(changed.shape, np.uint8)
    weight[region(area)] = masks(base[region(area)][..., 3])[1]
    check.values["changed_area"] = suggest_area(changed & face)
    check.values["changed_pixels"] = int(changed.sum())
    outside = changed & ~face
    check.values["outside_area"] = suggest_area(outside)
    # 低於 CHANGED 的差異不算改變，但仍要列出，不可默默忽略。
    shown = difference(base, full)
    body = shown[~face & (base[..., 3] > 0)]
    check.values["outside_max"], check.values["face_mean"] = round(float(shown[~face].max(initial=0)), 1), round(float(shown[face].mean()), 2)
    check.limit("outside_pixels", int(outside.sum()), "outside-change", "臉部以外有改變的像素")
    check.limit("outside_mean", body.mean() if body.size else 0, "outside-change", "臉部以外的平均色差")
    beside = shown[~face & (weight > 0)]
    check.limit("beside_mean", beside.mean() if beside.size else 0, "outside-change", "臉旁的頭髮、耳朵或配件的平均色差")
    check.limit("beside_p99", np.percentile(beside, 99) if beside.size else 0, "outside-change", "臉旁的頭髮、耳朵或配件 99% 像素的色差")
    check.limit("uncovered_pixels", int((changed & face & (weight < 255)).sum()), "show-through", "有改變但沒有完全蓋住的像素，原本的五官會透出來")
    check.values["clearance"] = clearance((changed & face)[region(area)], weight[region(area)])
    ring = (weight > 0) & (weight < 255)
    drift = np.abs(full[ring][:, :3].astype(int) - base[ring][:, :3].astype(int)).max(axis=1) if ring.any() else np.zeros(1)
    check.limit("ring_mean", drift.mean(), "ring-colour", "羽化帶與立繪的平均色差")
    check.limit("ring_p99", np.percentile(drift, 99), "ring-colour", "羽化帶 99% 像素的色差")
    return check


def check_delivered(base: np.ndarray, patches: dict[str, np.ndarray], area: list[int], face: np.ndarray) -> list[Problem]:
    """一組已產生的覆蓋圖是否完整。base 是無損的基礎立繪，patches 以表情 ID 為鍵。

    一張都沒有是正常的，遊戲會顯示原始立繪。只要有其他表情，就必須有正確的 neutral，否則切換時皮膚會閃動。
    """
    problems = []
    if patches and NEUTRAL not in patches:
        problems.append(Problem("neutral-missing", "有其他表情的覆蓋圖，但沒有 neutral"))
    crop = base[region(area)]
    weight = patch_masks(crop[..., 3])[1]
    for name, patch in patches.items():
        if name not in EXPRESSIONS:
            problems.append(Problem("unknown-expression", f"{name} 不是定義的表情"))
        elif patch.shape != crop.shape:
            problems.append(Problem("size", f"{name} 必須是 {area[2]}×{area[3]} 的 RGBA"))
        elif (patch[..., 3] != weight).any():
            problems.append(Problem("mask", f"{name} 的遮罩與基礎立繪算出的不同"))
        else:
            # neutral 整張都是立繪，其他表情只有臉部輪廓以內可以不同。
            # 遮罩為 0 的顏色也要相同：縮小顯示時 mipmap 會把它混進羽化帶，看得出色差。
            fixed = np.ones(weight.shape, bool) if name == NEUTRAL else ~face[region(area)] | (weight == 0)
            if (patch[fixed][:, :3] != crop[fixed][:, :3]).any():
                problems.append(Problem("neutral-differs" if name == NEUTRAL else "outside-change", f"{name} 在{'覆蓋範圍' if name == NEUTRAL else '臉部輪廓以外'}與基礎立繪不同"))
            # 與產生時相同的條件：沒有完全蓋住的地方不可有明顯的改變。
            drift = np.abs(patch[..., :3].astype(int) - crop[..., :3]).max(axis=-1)
            if (drift[~fixed & (weight < 255)] > CHANGED).any():
                problems.append(Problem("show-through", f"{name} 有改變但沒有完全蓋住的像素"))
            ring = drift[(weight > 0) & (weight < 255)]
            if ring.size and (ring.mean() > LIMITS["ring_mean"] or np.percentile(ring, 99) > LIMITS["ring_p99"]):
                problems.append(Problem("ring-colour", f"{name} 的羽化帶與基礎立繪有色差"))
    return problems


def check_sharing(owner: np.ndarray, other: np.ndarray, area: list[int]) -> Check:
    """同一組覆蓋圖能不能用在另一套服裝。作用範圍內的臉與輪廓必須相同，領口、耳麥或髮型不同就不行。"""
    check = Check()
    first, second = owner[region(area)], other[region(area)]
    check.limit("alpha", np.abs(first[..., 3].astype(int) - second[..., 3].astype(int)).max(), "silhouette", "作用範圍內的輪廓不同")
    used = patch_masks(first[..., 3])[1] > 0
    # 遮罩為 0 的邊緣也要比較，縮小顯示時會混進旁邊的像素。
    check.limit("shared_pixels", int((difference(first, second) > 0).sum()), "face-differs", "覆蓋範圍內不同的像素，例如耳環或耳麥")
    drift = np.abs(first[used][:, :3].astype(int) - second[used][:, :3].astype(int)).max(axis=1) if used.any() else np.zeros(1)
    check.limit("ring_mean", drift.mean(), "face-differs", "作用範圍內的平均色差")
    check.limit("ring_p99", np.percentile(drift, 99), "face-differs", "作用範圍內 99% 像素的色差")
    return check
