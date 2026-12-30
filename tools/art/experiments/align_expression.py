#!/usr/bin/env python3
"""把「整張重畫」的表情圖對齊核准的立繪，只取臉部合成，修不好的退件。需要 Pillow 與 numpy。

AI 工具常在只要求改表情時重畫整張圖。這裡的流程固定而且沒有亂數，同樣的輸入必得同樣的輸出：
1. 只用臉部以外的像素估計相似變換（平移、等比縮放、旋轉），取樣回立繪的座標。
2. 由臉部外圍的一圈估計整體色偏，每個色版各一組倍率與位移。
3. 立繪原封不動，只在臉部輪廓內換上交付圖，Alpha 沿用立繪。有改變的地方完整換上，不與立繪混合，否則會留下原本五官的殘影。
4. 依量測值決定可用、需人工確認或退件。臉部以外的差異不會進入成品，但一律量測並列在報告。
   差異明顯時不算通過，必須有人看過熱圖才能採用。

門檻都在 LIMITS，理由寫在旁邊。圖片不通過時應退回重畫，不可為了通過而放寬。
main() 以核准的立繪加上已知的變形產生**模擬圖**來驗證，那些圖不是美術，也不可放進遊戲。
用法：python3 tools/art/experiments/align_expression.py，約一分鐘，結果在 build/art/align/
處理一張交付圖：python3 tools/art/experiments/align_expression.py mu 交付圖.png 輸出目錄
"""
from __future__ import annotations

import cmath
import concurrent.futures
import functools
import json
import math
import os
import pathlib
import shutil
import sys
import time
import traceback
from typing import NamedTuple

# 必須在載入 numpy 之前設定。矩陣運算只用一個執行緒，結果不會隨核心數改變，四個行程也不會互相搶核心。
os.environ.setdefault("OPENBLAS_NUM_THREADS", "1")

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, UnidentifiedImageError

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1]))
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from build_official_art import ALPHA_CEILING, ALPHA_FLOOR, CANVAS, FOOT, FOOT_IN_SOURCE, ROOT  # noqa: E402
from compare_image_quality import finite, luma, psnr  # noqa: E402
from compression_sheets import TILE, heat, sheet  # noqa: E402
from layering import CHARACTERS, EXPRESSIONS, FEATHER, warp  # noqa: E402
from overlays import silhouette_masks  # noqa: E402

WORK = ROOT / "build/art/align"
# ART-OPT-004 當時的結果保留在 docs/images/art-opt-004，不再覆寫。
EVIDENCE = ROOT / "docs/images/art-opt-006"
# 原圖座標的臉部範圍（左、上、右、下）。對齊與色偏只看範圍以外。它是矩形，包含瀏海與耳環，不等於可以改變的地方。
FACES = {"mu": (439, 67, 579, 219), "yuan": (433, 63, 573, 221)}
# 原圖座標的臉部輪廓，只有輪廓以內可以隨表情改變並進入成品。避開耳朵、耳環、髮夾與頸部。
OUTLINES = {
    "mu": ((451, 115), (459, 95), (483, 93), (497, 85), (517, 81), (539, 83), (549, 99), (557, 125), (560, 147), (559, 167), (549, 187), (533, 201), (513, 207), (493, 204), (479, 192), (468, 177), (459, 159), (453, 139)),
    "yuan": ((447, 123), (455, 103), (483, 101), (501, 91), (523, 85), (539, 91), (547, 111), (553, 133), (553, 163), (547, 187), (533, 205), (517, 215), (501, 217), (485, 211), (471, 199), (461, 183), (454, 165), (449, 145)),
}
# 沒有改變的皮膚，由輪廓往內混合的寬度，避免重畫的膚色在輪廓上出現接縫。輪廓以外一律沿用立繪，瀏海與耳環才不會帶進成品。
BLEND = 4
# 看得到的差超過這個色階就是改變，與 overlays.CHANGED 相同。改變的地方連同周圍 SPREAD 像素完整換上。
CHANGED, SPREAD = 12, 2
NAMES = {"mu": "江沐禾", "yuan": "許知遠"}
# 色偏與接縫都看臉部外圍這麼寬的一圈。羽化佔內側 10 像素，再往外的部分讓頸部與髮絲有足夠的樣本。
RING = 24
# 對齊先看臉部外 WIDE 的距離內，也就是頭部與肩膀，再只看 CLOSE 的距離內細調，因為覆蓋圖只會落在那裡。
# 兩個數字分別是權重開始下降與降為 0 的距離。只用近處不易找到大幅平移，只用遠處則頭歪了也會遷就肩膀。
WIDE, CLOSE = (40, 160), (24, 56)
# 差異先以這個標準差平滑。單一像素的雜訊與取樣造成的銳利度變化不是接縫，錯位的髮絲與色塊才是。
SMOOTH = 1.5
# 逐格統計的邊長。整圈的平均會掩蓋只錯一處的情形，例如耳環移位。
CELL = 16
PYRAMID = (8, 4, 2, 1)
GREY = 128.0
# 透明像素的色彩沒有意義，因此一律在預乘 Alpha 並墊上中灰後比較。

# 退件門檻。「實測」指 main() 的模擬案例，兩位角色中較差的一位，數字見 results.json。
# 可修：平移、縮放、旋轉、色偏、換衣與髮絲重畫 1 px。不可修：髮絲重畫 2 px 以上、翻轉與換人。
LIMITS = {
    # 前三項不是能力的極限，實測平移 90 px 與放大 1.10 倍仍能對準。偏離這麼多代表構圖已經不同，應該請美術重出。
    # 誤差已在平移 22 px、縮放 0.98～1.03 與旋轉 3° 內驗證，上限略寬一些。
    "shift_px": 32.0,
    "scale_change": 0.05,
    "rotation_deg": 4.0,
    # 最後一步仍大於這個距離就是沒有收斂。0.05 px 的位移造成的差異看不出來。
    "last_step_px": 0.05,
    # 臉部外圍與立繪的相關係數。可修最低 0.96，翻轉與換人最高 0.66，取中間。
    "correlation": 0.82,
    # 最佳解與另一個位置的相關係數差距，太小代表不知道哪一個位置才對。可修最低 0.98，翻轉與換人最高 0.12。
    "margin": 0.3,
    # 棋盤格兩半各自估計的位置差。可修最大 0.30，髮絲重畫 2 px 以上最小 0.51，取中間偏嚴。
    "disagreement_px": 0.35,
    # 頭部輪廓平均移動的距離。可修最大 0.49，髮絲重畫 2 px 以上最小 0.80，取中間。
    "outline_shift_px": 0.65,
    # 輪廓差異最厚的地方。可修最厚 3，髮絲重畫 6 px 為 7。
    "outline_thickness_px": 3,
    # 修正後的外圍殘差，整圈平均與最差的一格。可修最大 4.2 與 15.2，髮絲重畫 2 px 以上最小 7.4 與 32.4，取中間偏嚴。
    # 兩項都要看：平均抓整圈不合，最差一格抓只錯一處的情形。
    "ring_mean": 5.5,
    "ring_worst_cell": 22.0,
    # 臉部色彩的修正量。驗證到 8 階，留一半的餘裕。更大的色偏代表光線不同，倍率與坡度修得了外圍，不保證修得了五官的陰影。
    "colour_shift": 12.0,
    # 外圍的細節強度相對於立繪。輕微模糊加雜訊為 0.50，標準差 2 px 的模糊為 0.12。太低時臉部會比頭髮糊。
    "sharpness": 0.35,
    # 頭部相對於肩膀移動的距離。正式立繪固定頭部位置，因此移動就退件，即使臉部對得準。
    # 沒有重畫的案例最大 0.51，只有頭歪 1° 時最小 1.18，取幾何平均。髮絲重畫 1 px 時量不準，可能因此退件。
    "head_moved_px": 0.8,
    # 換上去的範圍不可有透明像素，否則會露出原本的五官。
    "face_transparent_pixels": 0,
    # 頭部被畫布切掉的比例。切掉的部分無從比對。
    "outside_canvas_share": 0.02,
    # 外圍可比對的像素太少時，色偏與接縫都沒有依據。
    "ring_pixels": 2000,
    # 臉部輪廓內，成品與完整換上交付圖相差超過 CHANGED 的像素，也就是原本五官的殘影。2026-12-30 核准所有藝人一律為 0。
    "ghost_pixels": 0,
}

# 臉部以外改變的像素比例（差 8 階以上）。超過就要有人看過，不可自動通過。
REVIEW = {
    # 沒有問題的案例最大 0.006，衣服換色最小 0.25。
    "body": 0.02,
    # 沒有重畫的案例都是 0，髮絲重畫 1 px 最小 0.16。
    "around_head": 0.005,
    # 臉部範圍內、輪廓以外的頭髮、髮夾、耳環與頸部。沒有問題的案例最大 0.003，耳環被塗掉時最小 0.028。
    "beside_face": 0.005,
    # 臉部輪廓內緊貼人物輪廓的像素，例如許知遠的下巴。這裡的黑邊、色暈與表情分不出來，有改變就要有人看過。
    "near_silhouette": 0.005,
    # 臉部輪廓內沿用立繪的像素。
    "face_not_replaced": 0.005,
    # 輪廓內側的混合帶。眉毛上揚時本來就會有一些改變，正常最大 0.14。五官整體移動 3 px 時最小 0.30，代表五官跨到輪廓，取幾何平均。
    "blend_band": 0.2,
    # 輪廓以外最差的一格（16×16）的平均差。比例會掩蓋很小的改變，例如浮水印、切掉的鞋尖與耳環。
    # 沒有問題的案例最大 8.6，淡色浮水印最小 15.6，取幾何平均。更淡的仍抓不到。
    "worst_cell": 12.0,
    # 立繪空白處多出來的像素數。細線在一格內只佔幾個像素，不能用每格的平均判斷。
    "stray_pixels": 20,
}
# 臉部改變的比例低於這個值，代表表情沒有改變，可能交錯檔案。
UNCHANGED = 0.02


class Similarity(NamedTuple):
    """立繪座標 p 對應到交付圖的 turn × (p − center) + center + shift。

    以複數表示平面座標，turn 同時含縮放與旋轉。像素 i 的中心是 i + 0.5，縮小各層時座標只要等比縮放。
    center 取臉部中心，平移與旋轉的誤差才不會互相混淆。
    """
    turn: complex
    shift: complex
    center: complex

    def at(self, points: np.ndarray) -> np.ndarray:
        return self.turn * (points - self.center) + self.center + self.shift

    def inverse(self) -> Similarity:
        return Similarity(1 / self.turn, -self.shift / self.turn, self.center)

    def values(self) -> dict:
        return {"dx": self.shift.real, "dy": self.shift.imag, "scale": abs(self.turn), "rotation_deg": math.degrees(cmath.phase(self.turn))}


def similarity(face: tuple, dx: float = 0, dy: float = 0, scale: float = 1, rotation_deg: float = 0) -> Similarity:
    return Similarity(cmath.rect(scale, math.radians(rotation_deg)), complex(dx, dy), complex(face[0] + face[2], face[1] + face[3]) / 2)


def distance(first: Similarity, second: Similarity, face: tuple) -> float:
    """兩個變換在臉部四角的最大位置差，單位為像素。四個參數的誤差合成一個看得懂的數字。"""
    corners = np.array([complex(x, y) for x in (face[0], face[2]) for y in (face[1], face[3])])
    return float(np.abs(first.at(corners) - second.at(corners)).max())


def grow(box: tuple, margin: int, size: tuple[int, int]) -> tuple[int, int, int, int]:
    return max(0, box[0] - margin), max(0, box[1] - margin), min(size[0], box[2] + margin), min(size[1], box[3] + margin)


def window(box: tuple) -> tuple[slice, slice]:
    return slice(box[1], box[3]), slice(box[0], box[2])


def premultiply(pixels: np.ndarray) -> np.ndarray:
    """色彩乘上不透明度，單位仍為 0～255，第四個色版為 0～1。空白處的零星雜訊視為全透明，與 build_official_art.py 相同。"""
    alpha = pixels[..., 3].astype(np.float32)
    alpha = np.where(alpha < ALPHA_FLOOR, 0, alpha) / 255
    return np.dstack([pixels[..., :3] * alpha[..., None], alpha]).astype(np.float32)


def on_grey(planes: np.ndarray) -> np.ndarray:
    return planes[..., :3] + (1 - planes[..., 3:]) * np.float32(GREY)


def resample(plane: np.ndarray, transform: Similarity, box: tuple, factor: int = 1) -> np.ndarray:
    """以雙三次內插取出 box 範圍，畫布以外為 0。Pillow 的 F 模式全程浮點，不會先捨入成 8 位元。"""
    offset = (transform.center + transform.shift - transform.turn * transform.center) / factor + transform.turn * complex(box[0], box[1])
    turn = transform.turn
    data = (turn.real, -turn.imag, offset.real, turn.imag, turn.real, offset.imag)
    size = (box[2] - box[0], box[3] - box[1])
    return np.asarray(Image.fromarray(plane).transform(size, Image.Transform.AFFINE, data, Image.Resampling.BICUBIC))


def resample_sharp(plane: np.ndarray, transform: Similarity, box: tuple, times: int = 3) -> np.ndarray:
    """與 resample 相同，但先以 Lanczos 放大再取樣，髮絲較不會變模糊。用於成品，對齊時不需要。"""
    corners = transform.at(np.array([complex(x, y) for x in (box[0], box[2]) for y in (box[1], box[3])]))
    # 只放大會用到的部分，外加 Lanczos 與雙三次內插會碰到的邊緣。
    left, top = max(0, math.floor(corners.real.min()) - 6), max(0, math.floor(corners.imag.min()) - 6)
    right, bottom = min(plane.shape[1], math.ceil(corners.real.max()) + 6), min(plane.shape[0], math.ceil(corners.imag.max()) + 6)
    if right <= left or bottom <= top:
        return np.zeros((box[3] - box[1], box[2] - box[0]), np.float32)
    # 奇數倍時，放大後的格點包含原本的像素中心，因此沒有位移就一階都不會變。
    large = np.asarray(Image.fromarray(plane[top:bottom, left:right]).resize(((right - left) * times, (bottom - top) * times), Image.Resampling.LANCZOS))
    # 座標先減去裁切的起點，再換成放大後的格距。輸出的格距維持 1，因此 resample 的 factor 用不上。
    offset, turn = (transform.at(complex(box[0], box[1])) - complex(left, top)) * times, transform.turn * times
    data = (turn.real, -turn.imag, offset.real, turn.imag, turn.real, offset.imag)
    return np.asarray(Image.fromarray(large).transform((box[2] - box[0], box[3] - box[1]), Image.Transform.AFFINE, data, Image.Resampling.BICUBIC))


def inside_canvas(transform: Similarity, size: tuple[int, int], box: tuple, factor: int = 1) -> np.ndarray:
    """交付圖實際有內容的位置。主體被畫布切掉的部分沒有證據，不能當成相同，也不能當成不同。"""
    x = np.arange(box[0], box[2]) + 0.5
    y = np.arange(box[1], box[3]) + 0.5
    corners = transform.at(np.array([complex(a, b) for a in x[[0, -1]] for b in y[[0, -1]]]) * factor) / factor
    if corners.real.min() >= 0 and corners.imag.min() >= 0 and corners.real.max() < size[0] / factor and corners.imag.max() < size[1] / factor:
        return np.ones((len(y), len(x)), bool)  # 四角都在畫布內，其餘必然也在。
    points = transform.at((x[None] + 1j * y[:, None]) * factor) / factor
    return (points.real >= 0) & (points.real < size[0] / factor) & (points.imag >= 0) & (points.imag < size[1] / factor)


def bounds(mask: np.ndarray) -> tuple[int, int, int, int]:
    rows, columns = np.nonzero(mask)
    return int(columns.min()), int(rows.min()), int(columns.max()) + 1, int(rows.max()) + 1


def smooth(pixels: np.ndarray, sigma: float = SMOOTH) -> np.ndarray:
    radius = math.ceil(sigma * 3)
    kernel = np.exp(-(np.arange(-radius, radius + 1) ** 2) / (2 * sigma**2)).astype(np.float32)
    kernel /= kernel.sum()
    for axis in (0, 1):
        padding = [(radius, radius) if axis == other else (0, 0) for other in range(pixels.ndim)]
        wide = np.pad(pixels, padding, "edge")
        length = pixels.shape[axis]
        pixels = sum(weight * wide[(slice(None),) * axis + (slice(step, step + length),)] for step, weight in enumerate(kernel))
    return pixels


# ---- 對齊 ----

def neighbourhood(size: tuple[int, int], face: tuple, reach: tuple[int, int]) -> np.ndarray:
    """對齊的權重。臉部連同內插會碰到的 2 像素為 0，表情再誇張也不影響對齊。"""
    x, y = np.arange(size[0]) + 0.5, np.arange(size[1]) + 0.5
    gap = np.hypot(np.maximum(np.maximum(face[0] - x, x - face[2]), 0)[None], np.maximum(np.maximum(face[1] - y, y - face[3]), 0)[:, None])
    return (np.clip((reach[1] - gap) / (reach[1] - reach[0]), 0, 1) * (gap > 2)).astype(np.float32)


def shrink(plane: np.ndarray, factor: int) -> np.ndarray:
    return np.asarray(Image.fromarray(plane).reduce(factor)) if factor > 1 else plane


def signal(planes: np.ndarray) -> np.ndarray:
    """對齊用的亮度，背景為 0。畫布以外同樣是 0，因此輪廓也能提供線索。"""
    return (luma(planes) - GREY * planes[..., 3]).astype(np.float32)


def correlation(first: np.ndarray, second: np.ndarray, weight: np.ndarray) -> float:
    total = weight.sum()
    if total <= 0:
        return 0.0
    first = first - (weight * first).sum() / total
    second = second - (weight * second).sum() / total
    scale = math.sqrt(float((weight * first**2).sum()) * float((weight * second**2).sum()))
    return float((weight * first * second).sum() / scale) if scale > 0 else 0.0


def coarse_search(base: np.ndarray, delivery: np.ndarray, weight: np.ndarray, face: tuple, factor: int) -> list[Similarity]:
    """在最小的一層逐一嘗試平移 ±64、旋轉 ±10° 與縮放 0.88～1.12，回傳相關最高而且彼此不同的三個。

    範圍刻意比可接受的上限寬。太偏的圖要能認出偏了多少，而不是只說無法對齊。
    """
    box = bounds(weight)
    reach = 64 // factor
    wide = (box[0] - reach, box[1] - reach, box[2] + reach, box[3] + reach)
    w, b = weight[window(box)], base[window(box)]
    w = w / w.sum()
    b = b - (w * b).sum()
    b = b / math.sqrt((w * b * b).sum())
    found = []
    for scale in np.arange(0.88, 1.13, 0.04):
        for rotation in np.arange(-10, 10.1, 2.5):
            turned = similarity(face, 0, 0, scale, rotation)
            views = np.lib.stride_tricks.sliding_window_view(resample(delivery, turned, wide, factor), w.shape)
            mean = np.tensordot(views, w, 2)
            spread = np.sqrt(np.maximum(np.tensordot(views * views, w, 2) - mean**2, 1e-6))
            score = np.tensordot(views, w * b, 2) / spread
            for row, column in np.argwhere(score >= np.sort(score, axis=None)[-3]):
                # 取樣點由 p 移到 p + d，等於平移 turn × d。
                step = turned.turn * complex(column - reach, row - reach) * factor
                found.append((float(score[row, column]), turned._replace(shift=step)))
    found.sort(key=lambda item: -item[0])
    chosen: list[Similarity] = []
    for _, candidate in found:
        if all(distance(candidate, other, face) > 16 for other in chosen):
            chosen.append(candidate)
        if len(chosen) == 3:
            break
    return chosen


def refine(base: np.ndarray, alpha: np.ndarray, delivery: np.ndarray, weight: np.ndarray, start: Similarity, face: tuple, factor: int,
           rounds: int = 25) -> tuple[Similarity, float, float]:
    """高斯－牛頓法。同時解出亮度的倍率與位移，色偏才不會被誤認成位移。回傳變換、最後一步的大小與相關係數。

    離群值以 Cauchy 權重壓低，換了顏色的衣服與重畫的髮絲不會把結果拉走。
    """
    size = (delivery.shape[1], delivery.shape[0])
    box = bounds(weight)
    w, b, a = weight[window(box)], base[window(box)], alpha[window(box)]
    # 除以 100 讓各參數的量級相近，方程式較穩定。
    x = ((np.arange(box[0], box[2]) + 0.5) * factor - start.center.real)[None] / 100
    y = ((np.arange(box[1], box[3]) + 0.5) * factor - start.center.imag)[:, None] / 100
    transform, step, damping = start, math.inf, 1.0
    for _ in range(rounds):
        moved = resample(delivery, transform, box, factor)
        valid = w * inside_canvas(transform, (size[0] * factor, size[1] * factor), box, factor)
        down, right = (slope / factor for slope in np.gradient(moved))
        used = valid > 0
        design = np.stack([column[used] for column in (right * x + down * y, down * x - right * y, right, down, moved, a)], axis=-1).astype(np.float64)
        target, trust = b[used].astype(np.float64), valid[used].astype(np.float64)
        # 重新加權解兩次。第一次以現在的位置估計殘差大小。
        answer = np.array([0, 0, 0, 0, 1, 0], float)
        for _ in range(2):
            left = np.abs(target - design @ answer)
            spread = max(1.0, 1.4826 * float(np.median(left)))
            robust = trust / (1 + (left / (2.385 * spread)) ** 2)
            normal = design.T @ (design * robust[:, None])
            answer = np.linalg.lstsq(normal, design.T @ (target * robust), rcond=None)[0]
        gain = answer[4]
        if not 0.2 < gain < 5:
            return transform, math.inf, 0.0
        turn, shift = complex(answer[0], answer[1]) / gain / 100, complex(answer[2], answer[3]) / gain
        # 一次最多移動 4 格，避免內容不符時直接飛出畫面。
        limit = min(damping, 4 * factor / max(abs(shift) + 100 * abs(turn), 1e-9))
        update = Similarity(transform.turn * (1 + turn * limit), transform.shift + transform.turn * shift * limit, transform.center)
        # step 記的是完整的步伐。只看縮短後的步伐，會把「走得慢」誤認成「已經到了」。
        previous, step, transform = step, distance(update, transform, face) / limit, update
        # 細髮絲的斜率會被低估，步伐因而過大並在答案兩側來回跳。接近答案而步伐沒有縮小時就減半。
        if step > 0.7 * previous and limit == damping:
            damping = max(0.25, damping / 2)
        if step < 0.002 * factor:
            break
        if abs(transform.shift) > 200 or not 0.7 < abs(transform.turn) < 1.4:
            return transform, math.inf, 0.0
    return transform, step, correlation(b, resample(delivery, transform, box, factor), w * inside_canvas(transform, (size[0] * factor, size[1] * factor), box, factor))


def estimate(base: np.ndarray, delivery: np.ndarray, face: tuple) -> dict:
    """由粗到細估計交付圖相對於立繪的變換。base 與 delivery 為 premultiply() 的結果。"""
    size = (base.shape[1], base.shape[0])
    wide, close = neighbourhood(size, face, WIDE), neighbourhood(size, face, CLOSE)
    planes = signal(base), base[..., 3], signal(delivery)
    levels = {factor: [shrink(plane, factor) for plane in planes] for factor in PYRAMID}
    top, second = PYRAMID[0], PYRAMID[1]
    starts = coarse_search(levels[top][0], levels[top][2], shrink(wide, top), face, top)
    tries = []
    for start in starts:
        whole = start
        for factor in (top, second):
            whole, step, score = refine(*levels[factor], shrink(wide, factor), whole, face, factor)
            if not math.isfinite(step):
                break
        else:
            head, step, score = refine(*levels[second], shrink(close, second), whole, face, second)
            if math.isfinite(step):
                tries.append((score, head, whole))
    failed = {"transform": similarity(face), "last_step_px": math.inf, "correlation": 0.0, "margin": 0.0,
              "head_vs_shoulders_px": math.inf, "disagreement_px": math.inf}
    if not tries:
        return failed
    tries.sort(key=lambda item: -item[0])
    score, best, whole = tries[0]
    # 走到不同位置的其他起點也同樣吻合時，代表答案不只一個。
    margin = score - max((other[0] for other in tries[1:] if distance(other[1], best, face) > 4), default=0.0)
    for factor in PYRAMID[2:]:
        best, step, score = refine(*levels[factor], shrink(close, factor), best, face, factor)
        if not math.isfinite(step):
            return failed
    result = {"transform": best, "last_step_px": step, "correlation": score, "margin": margin,
              "head_vs_shoulders_px": distance(whole, best, face), "disagreement_px": math.inf}
    # 真正的交付圖沒有正確答案可比。把像素依棋盤格分成兩半各自估計，兩者的差距就是不確定度。
    x, y = np.arange(size[0]) // 16, np.arange(size[1]) // 16
    board = (x[None] + y[:, None]) % 2
    halves = [refine(*levels[1], close * (board == side), best, face, 1) for side in (0, 1)]
    if all(math.isfinite(half[1]) for half in halves):
        result["disagreement_px"] = distance(halves[0][0], halves[1][0], face)
    return result


# ---- 色偏 ----

def colour_terms(source: np.ndarray, x: np.ndarray, y: np.ndarray) -> np.ndarray:
    return np.stack([source, np.ones_like(source), x, y], axis=-1)


def fit_colour(target: np.ndarray, source: np.ndarray, x: np.ndarray, y: np.ndarray) -> np.ndarray:
    """每個色版的倍率、位移與左右、上下的明暗坡度，使結果最接近 target。同樣以 Cauchy 權重忽略少數不符的像素。

    一圈外圍包住臉部，因此坡度在臉部內是內插。更高次的光影變化無法由外圍得知，刻意不修正。
    """
    result = []
    for channel in range(3):
        design = colour_terms(source[:, channel], x, y).astype(np.float64)
        wanted, answer = target[:, channel].astype(np.float64), np.array([1.0, 0.0, 0.0, 0.0])
        for _ in range(12):
            left = np.abs(wanted - design @ answer)
            robust = 1 / (1 + (left / (2.385 * max(1.0, 1.4826 * float(np.median(left))))) ** 2)
            answer = np.linalg.lstsq(design.T @ (design * robust[:, None]), design.T @ (wanted * robust), rcond=None)[0]
        result.append(answer)
    return np.array(result)


# ---- 量測與判定 ----

def cells(values: np.ndarray, mask: np.ndarray, size: int, least: float = 0.25) -> list[tuple[float, int, int]]:
    """每格在遮罩內的平均值，由大到小，附左上角座標。遮罩內像素太少的格子不列，避免單一像素被放大。"""
    rows, columns = -(-values.shape[0] // size), -(-values.shape[1] // size)
    place = (np.arange(values.shape[0]) // size)[:, None] * columns + (np.arange(values.shape[1]) // size)[None]
    count = np.bincount(place[mask], minlength=rows * columns)
    total = np.bincount(place[mask], values[mask], minlength=rows * columns)
    used = np.flatnonzero(count >= least * size * size)
    return sorted(((float(total[cell] / count[cell]), int(cell % columns * size), int(cell // columns * size)) for cell in used), key=lambda item: (-item[0], item[1:]))


def spread_of(values: np.ndarray, mask: np.ndarray) -> dict:
    inside = values[mask]
    if not inside.size:
        return {"mean": 0.0, "p95": 0.0, "max": 0.0}
    return {"mean": float(inside.mean()), "p95": float(np.percentile(inside, 95)), "max": float(inside.max())}


def outline(base: np.ndarray, moved: np.ndarray, valid: np.ndarray) -> dict:
    """頭部輪廓的差異。面積除以輪廓長度，得到輪廓平均移動幾個像素。厚度則找出局部的大塊差異。"""
    first, second = base > 0.5, moved > 0.5
    edge = first & (np.asarray(Image.fromarray(first).convert("L").filter(ImageFilter.MinFilter(3))) == 0)
    difference = (first != second) & valid
    thickness, remaining = 0, Image.fromarray(difference).convert("L")
    while np.asarray(remaining).any() and thickness < 64:
        thickness, remaining = thickness + 1, remaining.filter(ImageFilter.MinFilter(3))
    return {"mean_shift_px": float(difference.sum() / max(1, edge.sum())), "thickness_px": max(0, 2 * thickness - 1), "pixels": int(difference.sum())}


def detail(pixels: np.ndarray, mask: np.ndarray) -> float:
    """細節的強度：與平滑後影像的差的均方根。"""
    if not mask.any():
        return 0.0
    area = window(grow(bounds(mask), 4, (mask.shape[1], mask.shape[0])))
    bright, mask = luma(pixels[area]).astype(np.float32), mask[area]
    return float(np.sqrt(np.mean((bright - smooth(bright, 1.0))[mask] ** 2)))


def compose(base: np.ndarray, face_pixels: np.ndarray, mask: np.ndarray) -> np.ndarray:
    """遮罩為 0 的像素與整個 Alpha 都直接取自立繪，不經任何運算。"""
    share = mask[..., None].astype(np.float32) / 255
    mixed = base[..., :3] * (1 - share) + face_pixels[..., :3] * share
    result = base.copy()
    result[..., :3] = np.where(mask[..., None] > 0, np.clip(np.rint(mixed), 0, 255), base[..., :3]).astype(np.uint8)
    return result


def inside_outline(points: tuple, shape: tuple[int, int]) -> np.ndarray:
    """臉部輪廓以內，包含邊線。"""
    result = Image.new("1", (shape[1], shape[0]))
    ImageDraw.Draw(result).polygon(points, fill=1, outline=1)
    return np.asarray(result)


def blend_mask(allowed: np.ndarray) -> np.ndarray:
    """輪廓往內 BLEND 像素起為 255，到輪廓漸淡，以外一律為 0。只適用於沒有改變的皮膚。"""
    # 先縮小一半再平均，漸層剛好落在輪廓以內。
    narrow = Image.fromarray(allowed).convert("L").filter(ImageFilter.MinFilter(BLEND + 1)).filter(ImageFilter.BoxBlur(BLEND // 2))
    return np.where(allowed, np.asarray(narrow), 0).astype(np.uint8)


def visible_gap(first: np.ndarray, second: np.ndarray, alpha: np.ndarray) -> np.ndarray:
    """Alpha 相同的兩份顏色，畫在任何背景上看得到的最大差。"""
    return np.abs(first[..., :3].astype(np.float32) - second[..., :3].astype(np.float32)).max(axis=-1) * (alpha / np.float32(255))


def replacement_mask(base: np.ndarray, face_pixels: np.ndarray, opacity: np.ndarray, allowed: np.ndarray) -> np.ndarray:
    """有改變的地方完整換上，其餘在輪廓內側與立繪混合。opacity 是交付圖對齊後的不透明度，幾乎透明的地方沒有顏色可用。"""
    changed = allowed & (visible_gap(np.rint(face_pixels), base, base[..., 3]) > CHANGED)
    spread = np.asarray(Image.fromarray(changed).convert("L").filter(ImageFilter.MaxFilter(2 * SPREAD + 1))) > 0
    return np.where(opacity > 0.04, np.where(allowed & spread, 255, blend_mask(allowed)), 0).astype(np.uint8)


def ghost_of(base: np.ndarray, face_pixels: np.ndarray, composite: np.ndarray, allowed: np.ndarray) -> dict:
    """成品與正確重組畫面的差。正確的畫面是臉部輪廓以內完整換上交付圖，以外與 Alpha 沿用立繪。"""
    gap = np.where(allowed, visible_gap(np.clip(np.rint(face_pixels), 0, 255), composite, base[..., 3]), 0)
    return {"pixels": int((gap > CHANGED).sum()), "max": float(gap.max())}


def analyse(base: np.ndarray, delivery: np.ndarray, face: tuple, points: tuple | None = None) -> dict:
    """對齊、修正色偏、合成並量測。只計算，不讀寫檔案，也不改動傳入的陣列。points 是臉部輪廓，省略時為整個矩形。"""
    size = (base.shape[1], base.shape[0])
    ring_box = grow(face, RING, size)
    if (ring_box[2] - ring_box[0], ring_box[3] - ring_box[1]) != (face[2] - face[0] + 2 * RING, face[3] - face[1] + 2 * RING):
        raise ValueError(f"臉部範圍 {face} 離畫布邊緣不到 {RING} 像素，沒有完整的外圍可以比對")
    everywhere = (0, 0, *size)
    first, second = premultiply(base), premultiply(delivery)
    found = estimate(first, second, face)
    transform = found.pop("transform")
    moved = np.dstack([resample_sharp(second[..., channel], transform, everywhere) for channel in range(4)])
    # 雙三次內插在明暗交界會略微超出範圍。
    moved[..., 3] = np.clip(moved[..., 3], 0, 1)
    valid = inside_canvas(transform, size, everywhere)

    in_face = np.zeros(valid.shape, bool)
    in_face[window(face)] = True
    allowed = in_face & inside_outline(points, valid.shape) if points else in_face
    solid = base[..., 3] >= ALPHA_CEILING
    inner = np.asarray(Image.fromarray(solid).convert("L").filter(ImageFilter.MinFilter(5))) > 0
    ring = np.zeros_like(in_face)
    ring[window(ring_box)] = True
    ring &= ~in_face & inner

    colour = np.clip(moved[..., :3] / np.maximum(moved[..., 3:], 0.05), 0, 255)
    near = window(grow(ring_box, 8, size))
    # 臉部中心為 0，臉部邊緣約為 ±1。
    x = np.broadcast_to((np.arange(size[0], dtype=np.float32) + 0.5 - transform.center.real) * 2 / (face[2] - face[0]), valid.shape)
    y = np.broadcast_to((np.arange(size[1], dtype=np.float32)[:, None] + 0.5 - transform.center.imag) * 2 / (face[3] - face[1]), valid.shape)
    sample = (ring & (moved[..., 3] > 0.9))[near]
    correction = np.tile([1.0, 0.0, 0.0, 0.0], (3, 1))
    if sample.sum() >= 500:
        # 先平滑再估計。髮絲錯開半個像素就會讓倍率偏低。
        correction = fit_colour(smooth(base[near][..., :3].astype(np.float32))[sample], smooth(colour[near])[sample], x[near][sample], y[near][sample])
    corrected = colour.copy()
    # 只有臉部附近有依據，坡度不可外插到腳底，因此其餘部分只套用倍率與位移。
    for channel, terms in enumerate(correction.astype(np.float32)):
        slope = np.clip(x, -1.5, 1.5) * terms[2] + np.clip(y, -1.5, 1.5) * terms[3]
        corrected[..., channel] = np.clip(colour[..., channel] * terms[0] + terms[1] + slope, 0, 255)

    mask = replacement_mask(base, corrected, moved[..., 3], allowed)
    composite = compose(base, corrected, mask)

    reference = on_grey(first)
    stages = {"base": reference, "raw": on_grey(second), "aligned": on_grey(moved), "corrected": on_grey(np.dstack([corrected * moved[..., 3:], moved[..., 3]]))}
    after = np.abs(smooth(stages["corrected"] - reference)).max(axis=-1)
    rings = {}
    for name in ("raw", "aligned", "corrected"):
        values = np.abs(smooth(stages[name][near] - reference[near])).max(axis=-1)
        worst = cells(values, ring[near], CELL)
        rings[name] = {**spread_of(values, ring[near]), "worst_cell": worst[0][0] if worst else 0.0,
                       "worst_cell_at": [worst[0][1] + near[1].start, worst[0][2] + near[0].start] if worst else None}

    head = np.zeros_like(in_face)
    head[window((max(0, face[0] - 70), 0, min(size[0], face[2] + 70), face[3]))] = True
    visible = (first[..., 3] > 0) | (moved[..., 3] > 0.04)
    ignored = visible & (mask < 255)
    edge = allowed & (blend_mask(allowed) < 255)
    # 覆蓋圖不再避開人物輪廓，因此輪廓旁的改變會直接進入成品，要另外量。
    beside_outline = np.zeros_like(allowed)
    near_face = window(grow(face, 16, size))
    beside_outline[near_face] = silhouette_masks(np.where(base[near_face][..., 3] >= ALPHA_CEILING, 255, 0))[1] < 255
    # silhouette_masks 在矩形的四邊也有羽化，那不是人物輪廓。
    beside_outline[near_face] &= silhouette_masks(np.full(base[near_face].shape[:2], 255, np.uint8))[1] == 255
    zones = {"near_silhouette": beside_outline & allowed & visible, "face_not_replaced": ignored & allowed & ~edge, "blend_band": edge & visible, "beside_face": visible & in_face & ~allowed, "around_head": ignored & head & ~in_face, "body": ignored & ~head & ~in_face}
    # 離人物 4 像素以內可能是取樣的邊緣，不算。
    stray = (np.asarray(Image.fromarray(first[..., 3] > 0).convert("L").filter(ImageFilter.MaxFilter(9))) == 0) & (moved[..., 3] > 0.04)
    skin = allowed & solid
    native = resample(skin.astype(np.float32), transform.inverse(), everywhere) > 0.99
    round_trip = 0.0
    if native.any():
        there = resample_sharp(signal(second), transform, grow(face, 16, size))
        # 換成以裁切範圍為準的座標，才能再取樣回去。
        corner = complex(face[0] - 16, face[1] - 16)
        back = resample_sharp(there, transform.inverse()._replace(shift=transform.inverse().shift - corner), native_box := bounds(native))
        round_trip = float(np.sqrt(np.mean((back - signal(second[window(native_box)]))[native[window(native_box)]] ** 2)))
    replaced = mask > 0
    recoloured = np.abs(corrected - colour)[replaced]
    measured = {
        "transform": transform.values(), **found,
        "outside_canvas_share": float((~valid & head & (first[..., 3] > 0.5)).sum() / max(1, (head & (first[..., 3] > 0.5)).sum())),
        "face_transparent_pixels": int((allowed & solid & (moved[..., 3] < 0.9)).sum()),
        "ghost": ghost_of(base, corrected, composite, allowed),
        "outline": outline(np.where(head, first[..., 3], 0), np.where(head, moved[..., 3], 0), valid),
        "colour": {"gain": correction[:, 0].tolist(), "offset": correction[:, 1].tolist(), "slope_x": correction[:, 2].tolist(), "slope_y": correction[:, 3].tolist(),
                   "shift": float(np.percentile(recoloured, 95, axis=0).max()) if replaced.any() else 0.0},
        "ring_pixels": int(ring.sum()),
        "ring": rings,
        # 取樣的代價以一去一回的誤差衡量，單位為色階。細節強度的比值看不出來，因為內插會同時抹平與過衝。
        "sharpness": {"round_trip_rms": round_trip,
                      "resampled_detail": detail(stages["aligned"], skin) / max(1e-6, detail(stages["raw"], native)),
                      "ring_vs_base": detail(stages["corrected"], ring) / max(1e-6, detail(reference, ring))},
        # 這些差異不會進入成品，但必須讓審查的人看到。
        "outside_face": {name: {**spread_of(after, zone), "changed_share": float((after[zone] > 8).mean()) if zone.any() else 0.0, "pixels": int(zone.sum())}
                         for name, zone in zones.items()},
        "outside_face_worst_cells": [{"mean": value, "x": x, "y": y} for value, x, y in cells(after, visible & ~allowed, CELL)[:8]],
        "stray_pixels": int((stray & valid).sum()),
        "face_changed_share": float((after[skin] > 8).mean()) if skin.any() else 0.0,
    }
    return {"measured": measured, "transform": transform, "mask": mask, "composite": composite, "images": stages, "face_pixels": corrected, "allowed": allowed}


def reason(code: str, message: str, value=None, limit=None) -> dict:
    return {"code": code, "message": message, "value": value, "limit": limit}


def inspect(base: Image.Image, delivery: Image.Image) -> list[dict]:
    """對齊之前就能判定的問題。不自動縮放或轉換格式，那會掩蓋交付錯誤。"""
    found = []
    if delivery.size != base.size:
        found.append(reason("wrong_size", "尺寸與立繪不同", list(delivery.size), list(base.size)))
    if delivery.mode != "RGBA":
        found.append(reason("wrong_mode", "不是 RGBA", delivery.mode, "RGBA"))
    elif not 0.05 < np.mean(np.asarray(delivery)[..., 3] < ALPHA_FLOOR) < 0.99:
        found.append(reason("no_transparency", "沒有去背，或整張透明", float(np.mean(np.asarray(delivery)[..., 3] < ALPHA_FLOOR))))
    return found


def judge(measured: dict) -> list[dict]:
    """列出所有超過門檻的項目，空的才是可用。沒有對準時其餘數字沒有意義，但仍一併列出供查看。"""
    transform, outer = measured["transform"], measured["ring"]["corrected"]
    checks = [
        ("transform_out_of_range", "平移過大", math.hypot(transform["dx"], transform["dy"]), "shift_px", True),
        ("transform_out_of_range", "縮放過大", abs(transform["scale"] - 1), "scale_change", True),
        ("transform_out_of_range", "旋轉過大", abs(transform["rotation_deg"]), "rotation_deg", True),
        ("not_converged", "對齊沒有收斂", measured["last_step_px"], "last_step_px", True),
        ("low_correlation", "臉部外圍與立繪不像", measured["correlation"], "correlation", False),
        ("ambiguous", "有兩個同樣吻合的位置", measured["margin"], "margin", False),
        ("uncertain", "兩半像素估計的位置不一致", measured["disagreement_px"], "disagreement_px", True),
        ("outline_differs", "頭部輪廓不同", measured["outline"]["mean_shift_px"], "outline_shift_px", True),
        ("outline_differs", "頭部輪廓有大塊差異", measured["outline"]["thickness_px"], "outline_thickness_px", True),
        ("ring_mismatch", "臉部外圍的髮絲或頸部對不上", outer["mean"], "ring_mean", True),
        ("ring_mismatch", "臉部外圍有一處對不上", outer["worst_cell"], "ring_worst_cell", True),
        ("colour_out_of_range", "色偏過大", measured["colour"]["shift"], "colour_shift", True),
        ("too_soft", "比立繪模糊", measured["sharpness"]["ring_vs_base"], "sharpness", False),
        ("face_transparent", "臉部範圍有透明像素", measured["face_transparent_pixels"], "face_transparent_pixels", True),
        ("head_cropped", "頭部被畫布切掉", measured["outside_canvas_share"], "outside_canvas_share", True),
        ("head_moved", "頭部相對於肩膀移動", measured["head_vs_shoulders_px"], "head_moved_px", True),
        ("ghost", "原本的五官沒有完全換掉，留下殘影", measured["ghost"]["pixels"], "ghost_pixels", True),
        ("ring_too_small", "臉部外圍可比對的像素太少", measured["ring_pixels"], "ring_pixels", False),
    ]
    # 以「沒有符合」判定，NaN 才會退件而不是通過。
    return [reason(code, message, value, LIMITS[name]) for code, message, value, name, upper in checks
            if not (value <= LIMITS[name] if upper else value >= LIMITS[name])]


def remarks(measured: dict) -> list[dict]:
    """沒有超過退件門檻、但不可隱瞞的差異。review 為真的必須由人確認。"""
    zones = {"near_silhouette": "臉部緊貼人物輪廓的地方有改變，請確認沒有黑邊、白邊或色暈", "face_not_replaced": "臉部有地方沿用立繪，與交付圖不同", "blend_band": "臉部改變延伸到輪廓邊緣，請確認五官沒有被截斷", "beside_face": "臉旁的頭髮、配件或頸部與立繪不同",
             "around_head": "頭部其餘部分與立繪不同，未採用", "body": "身體與立繪不同，未採用"}
    shares = {name: measured["outside_face"][name]["changed_share"] for name in zones}
    found = [reason(f"ignored_{name}", zones[name], share, REVIEW[name]) | {"review": not share <= REVIEW[name]} for name, share in shares.items() if share > 0]
    worst = measured["outside_face_worst_cells"][:1]
    if worst and not worst[0]["mean"] <= REVIEW["worst_cell"]:
        found.append(reason("ignored_spot", f"臉部以外有一處明顯不同，位於 ({worst[0]['x']}, {worst[0]['y']})", worst[0]["mean"], REVIEW["worst_cell"]) | {"review": True})
    if not measured["stray_pixels"] <= REVIEW["stray_pixels"]:
        found.append(reason("ignored_stray", "人物以外的空白處有東西", measured["stray_pixels"], REVIEW["stray_pixels"]) | {"review": True})
    if not measured["face_changed_share"] >= UNCHANGED:
        found.append(reason("face_unchanged", "臉部幾乎沒有改變", measured["face_changed_share"], UNCHANGED) | {"review": True})
    return found


def decide(reasons: list[dict], notes: list[dict]) -> str:
    """accept 只代表量測符合。神情、長相與五官位置無法量測，任何情況都要由人確認。"""
    if reasons:
        return "reject"
    return "review" if any(note["review"] for note in notes) else "accept"


# ---- 檔案 ----

OUTPUTS = ("composite.png", "heat-before.jpg", "heat-after.jpg", "report.json")


def safe_folder(folder: pathlib.Path, inputs: list[pathlib.Path]) -> pathlib.Path:
    """解析符號連結之後再檢查，核准的原圖與正式素材才不會被繞路覆蓋。任何工作區的這兩個資料夾都不行。"""
    folder = folder.resolve()
    if {part.lower() for part in folder.parts} & {"art_sources", "assets"}:
        raise ValueError(f"不可輸出到原圖或正式素材的資料夾：{folder}")
    for name in OUTPUTS:
        target = folder / name
        if any(target.resolve() == path.resolve() or target.exists() and path.exists() and target.samefile(path) for path in inputs):
            raise ValueError(f"輸出會覆蓋輸入：{target}")
        if target.is_symlink():
            raise ValueError(f"輸出位置是符號連結：{target}")
    return folder


def eight_bit(pixels: np.ndarray) -> np.ndarray:
    return np.clip(np.rint(pixels), 0, 255).astype(np.uint8)


def heat_images(result: dict) -> dict[str, np.ndarray]:
    """與立繪的差異熱圖。之前是直接相減，之後是對齊並修正色偏的結果。都不遮住臉部以外的差異。"""
    images = {name: eight_bit(image) for name, image in result["images"].items()}
    return {"heat-before": heat(images["base"], images["raw"]), "heat-after": heat(images["base"], images["corrected"])}


def process(base_path: pathlib.Path, delivery_path: pathlib.Path, face: tuple, folder: pathlib.Path, points: tuple | None = None) -> tuple[dict, dict | None]:
    """處理一張交付圖。輸入只讀取，結果另外寫到 folder。退件時不產生 composite.png，也會移除上一次留下的。"""
    folder = safe_folder(folder, [base_path, delivery_path])
    folder.mkdir(parents=True, exist_ok=True)
    for name in OUTPUTS:
        (folder / name).unlink(missing_ok=True)
    result = None
    with Image.open(base_path) as image:
        if image.mode != "RGBA":
            raise ValueError(f"立繪不是 RGBA：{base_path}")
        base = image.copy()
    try:
        with Image.open(delivery_path) as image:
            delivery = image.copy()
        reasons = inspect(base, delivery)
        # Pillow 會默默把 16 位元讀成 8 位元，只能由 PNG 的檔頭判斷。
        header = delivery_path.read_bytes()[:25]
        if header[:4] != b"\x89PNG" or header[24] != 8:
            reasons.append(reason("wrong_format", "不是 8 位元的 PNG"))
    except (UnidentifiedImageError, Image.DecompressionBombError, OSError, SyntaxError, ValueError) as error:
        reasons = [reason("unreadable", f"無法解碼：{error}")]
    report = {"decision": "reject", "reasons": reasons, "remarks": [], "face": list(face),
              "not_measured": "神情、長相，以及五官在臉上的位置。任何結果都要由人確認。", "measured": None}
    if not reasons:
        result = analyse(np.asarray(base), np.asarray(delivery), face, points)
        report.update(reasons=judge(result["measured"]), remarks=remarks(result["measured"]), measured=result["measured"])
        for name, pixels in heat_images(result).items():
            Image.fromarray(pixels).save(folder / f"{name}.jpg", quality=88)
        report["decision"] = decide(report["reasons"], report["remarks"])
        if report["decision"] != "reject":
            Image.fromarray(result["composite"]).save(folder / "composite.png", compress_level=3)
    report = finite(report)
    (folder / "report.json").write_text(json.dumps(report, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    return report, result


# ---- 模擬實驗 ----

def field_sample(planes: np.ndarray, x: np.ndarray, y: np.ndarray) -> np.ndarray:
    """任意位移場的雙線性取樣，只用來製造模擬圖。x 與 y 為陣列索引。"""
    height, width = planes.shape[:2]
    x, y = np.clip(x, 0, width - 1.001), np.clip(y, 0, height - 1.001)
    left, top = x.astype(int), y.astype(int)
    u, v = (x - left)[..., None].astype(np.float32), (y - top)[..., None].astype(np.float32)
    return (planes[top, left] * (1 - u) + planes[top, left + 1] * u) * (1 - v) + (planes[top + 1, left] * (1 - u) + planes[top + 1, left + 1] * u) * v


def expression_of(base: np.ndarray, character: str, expression: str) -> np.ndarray:
    """由核准的立繪以小幅位移產生的模擬表情。位移只在臉部附近，因此只算這一塊。"""
    offset = [round(size * ratio) - at for size, ratio, at in zip(CANVAS, FOOT, FOOT_IN_SOURCE[character])]
    box = grow(FACES[character], 30, (base.shape[1], base.shape[0]))
    features = {name: (cx - offset[0] - box[0], cy - offset[1] - box[1], rx, ry) for name, (cx, cy, rx, ry) in CHARACTERS[character].items()}
    result = base.copy()
    result[window(box)] = warp(base[window(box)], features, EXPRESSIONS[expression])
    # 交付規格只允許臉部輪廓以內改變，位移若帶到旁邊的髮絲就還原。
    return np.where(inside_outline(OUTLINES[character], base.shape[:2])[..., None], result, base)


def ripple(planes: np.ndarray, face: tuple, amount: float, inward: bool = False) -> np.ndarray:
    """以固定的波形扭動髮絲，沒有亂數。五官不動，由臉部邊緣往內 10 像素開始漸增，邊緣以外全幅。

    重畫的髮絲不會剛好在臉部邊緣停住，因此羽化範圍內必須也有位移，否則模擬過於樂觀。inward 時相反，只移動臉部中央。
    """
    x, y = np.meshgrid(np.arange(planes.shape[1], dtype=np.float32), np.arange(planes.shape[0], dtype=np.float32))
    if inward:
        gap = np.minimum(np.minimum(x - face[0], face[2] - x), np.minimum(y - face[1], face[3] - y))
        return field_sample(planes, x, y - amount * np.clip(gap / 40, 0, 1))
    gap = np.hypot(np.maximum(np.maximum(face[0] + 10 - x, x - face[2] + 10), 0), np.maximum(np.maximum(face[1] + 10 - y, y - face[3] + 10), 0))
    strength = amount * np.clip(gap / 10, 0, 1) * np.clip((260 - gap) / 60, 0, 1)
    return field_sample(planes, x + strength * np.sin(y / 9 + x / 31), y + strength * np.sin(x / 11 - y / 27))


def tilt(planes: np.ndarray, face: tuple, degrees: float) -> np.ndarray:
    """頭部繞著頸部旋轉，身體不動，頸部之間平滑過渡。"""
    x, y = np.meshgrid(np.arange(planes.shape[1], dtype=np.float32), np.arange(planes.shape[0], dtype=np.float32))
    pivot_x, pivot_y = (face[0] + face[2]) / 2, face[3] + 5
    part = np.clip((face[3] + 45 - y) / 60, 0, 1)
    angle = -math.radians(degrees) * part * part * (3 - 2 * part)
    dx, dy = x - pivot_x, y - pivot_y
    return field_sample(planes, pivot_x + np.cos(angle) * dx - np.sin(angle) * dy, pivot_y + np.sin(angle) * dx + np.cos(angle) * dy)


def to_pixels(planes: np.ndarray) -> np.ndarray:
    alpha = np.clip(planes[..., 3:], 0, 1)
    colour = np.where(alpha > 0.002, planes[..., :3] / np.maximum(alpha, 0.002), 0)
    return np.clip(np.rint(np.dstack([colour, alpha * 255])), 0, 255).astype(np.uint8)


# 名稱: (說明, 變換 dx dy 縮放 旋轉, 其他變形, 預期)。caught 代表不可通過，需人工確認或退件都算抓到。預期為 None 表示邊界案例或已知的盲點，只記錄結果。
CASES = {
    "none": ("只改臉", (0, 0, 1, 0), {}, "accept"),
    "shift_1_5": ("平移 1.5 px", (1.5, -0.6, 1, 0), {}, "accept"),
    "shift_6": ("平移 6 px", (6, 2.3, 1, 0), {}, "accept"),
    "shift_20": ("平移 20 px", (-20, 4.4, 1, 0), {}, "accept"),
    "scale_0_98": ("縮放 0.98", (0, 0, 0.98, 0), {}, "accept"),
    "scale_1_03": ("縮放 1.03，鞋底超出畫布", (0, 0, 1.03, 0), {}, "review"),
    "rotate_1": ("旋轉 1°", (0, 0, 1, 1), {}, "accept"),
    "rotate_3": ("旋轉 3°", (0, 0, 1, -3), {}, "accept"),
    "combined": ("綜合變形與色偏", (7.3, -4.6, 0.985, 1.5), {"cast": 3, "noise": 1.5}, "accept"),
    "cast_3": ("色偏 3 階", (0, 0, 1, 0), {"cast": 3}, "accept"),
    "cast_8": ("色偏 8 階", (0, 0, 1, 0), {"cast": 8}, "accept"),
    "blur_noise": ("輕微模糊與雜訊", (0, 0, 1, 0), {"blur": 0.7, "noise": 3}, "accept"),
    "clothes": ("衣服換色", (3.4, 1.2, 1, 0), {"clothes": True}, "review"),
    "hair_small": ("髮絲重畫 1 px", (2.5, 1, 1, 0), {"hair": 1}, "caught"),
    "hair_medium": ("髮絲重畫 2 px", (2.5, 1, 1, 0), {"hair": 2}, None),
    "hair_3": ("髮絲重畫 3 px", (2.5, 1, 1, 0), {"hair": 3}, None),
    "gradient": ("左右明暗差 16 階", (0, 0, 1, 0), {"gradient": 16}, None),
    "tilt_1": ("只有頭歪 1°", (0, 0, 1, 0), {"tilt": 1}, "reject"),
    "tilt_3": ("只有頭歪 3°", (0, 0, 1, 0), {"tilt": 3}, "reject"),
    "face_moved": ("五官整體下移 5 px", (0, 0, 1, 0), {"face_moved": 5}, None),
    "face_moved_3": ("五官整體下移 3 px", (0, 0, 1, 0), {"face_moved": 3}, None),
    "mouth_moved": ("只有嘴下移 6 px", (0, 0, 1, 0), {"mouth_moved": 6}, None),
    "unchanged": ("表情沒有改變", (0, 0, 1, 0), {"unchanged": True}, "review"),
    "earring": ("耳環或耳朵被塗掉", (0, 0, 1, 0), {"erase": "ear"}, "caught"),
    "bangs": ("一撮瀏海移動 8 px", (0, 0, 1, 0), {"erase": "bangs"}, "caught"),
    "watermark": ("褲子上有浮水印", (0, 0, 1, 0), {"erase": "watermark"}, "caught"),
    "faint_mark": ("褲子上有淡色浮水印", (0, 0, 1, 0), {"erase": "faint_mark"}, "caught"),
    "stray_line": ("空白處有一條細線", (0, 0, 1, 0), {"erase": "stray_line"}, "caught"),
    "feet": ("鞋底被切掉", (0, 0, 1, 0), {"erase": "feet"}, "caught"),
    "shadow": ("畫了地面陰影", (0, 0, 1, 0), {"erase": "shadow"}, "caught"),
    "blur_2": ("模糊，標準差 2 px", (0, 0, 1, 0), {"blur": 2}, "reject"),
    "hair_large": ("髮絲重畫 6 px", (2.5, 1, 1, 0), {"hair": 6}, "reject"),
    "cast_30": ("色偏 30 階", (0, 0, 1, 0), {"cast": 30}, "reject"),
    "shift_90": ("平移 90 px", (90, 0, 1, 0), {}, "reject"),
    "scale_1_10": ("縮放 1.10", (0, 0, 1.1, 0), {}, "reject"),
    "tilt_6": ("只有頭歪 6°", (0, 0, 1, 0), {"tilt": 6}, "reject"),
    "mirrored": ("左右翻轉", (0, 0, 1, 0), {"mirrored": True}, "reject"),
    "other_person": ("換成另一位角色", (0, 0, 1, 0), {"other": True}, "reject"),
    "white_background": ("去背遺失，白底", (0, 0, 1, 0), {"white": True}, "reject"),
}
# 只錯一小處的反例要動的位置，原圖座標（左、上、右、下）。
SPOTS = {"mu": {"ear": (567, 146, 578, 166), "bangs": (441, 69, 500, 90)}, "yuan": {"ear": (555, 110, 569, 160), "bangs": (440, 65, 500, 95)}}


MOUTHS = {"mu": (484, 160, 532, 188), "yuan": (482, 168, 536, 196)}


def spoil(pixels: np.ndarray, character: str, kind: str) -> np.ndarray:
    """臉部以外的一處小錯誤，面積都小到平均值看不出來。"""
    result = pixels.copy()
    if kind == "ear":
        area = window(SPOTS[character]["ear"])
        result[area] = np.roll(pixels, -40, axis=0)[area]
    elif kind == "bangs":
        area = window(SPOTS[character]["bangs"])
        result[area] = np.roll(pixels, 8, axis=1)[area]
    elif kind == "watermark":
        picture = Image.fromarray(result)
        ImageDraw.Draw(picture).text((400, 1000), "SAMPLE", fill=(255, 255, 255, 255), font_size=40)
        return np.asarray(picture)
    elif kind == "faint_mark":
        picture = Image.fromarray(result)
        mark = Image.new("RGBA", picture.size)
        ImageDraw.Draw(mark).text((400, 1000), "SAMPLE", fill=(255, 255, 255, 45), font_size=40)
        picture.alpha_composite(mark)
        return np.asarray(picture)
    elif kind == "stray_line":
        picture = Image.fromarray(result)
        ImageDraw.Draw(picture).line((40, 1480, 180, 1470), fill=(255, 255, 255, 255))
        return np.asarray(picture)
    elif kind == "feet":
        result[1500:] = 0
    elif kind == "shadow":
        shade = Image.new("L", (result.shape[1], result.shape[0]))
        ImageDraw.Draw(shade).ellipse((330, 1490, 640, 1534), fill=150)
        empty = result[..., 3] == 0
        result[empty] = np.dstack([np.zeros(result.shape, np.uint8)[..., :3], np.asarray(shade)])[empty]
    return result


SIMULATED_EXPRESSION = {"mu": "surprised", "yuan": "tired"}


def simulate(sources: dict[str, np.ndarray], character: str, case: str) -> tuple[np.ndarray, Similarity]:
    """核准的立繪加上模擬表情與已知的變形。回傳交付圖與正確的變換。"""
    _, move, change, _ = CASES[case]
    face = FACES[character]
    truth = similarity(face, *move)
    if change.get("other"):
        return next(pixels for name, pixels in sources.items() if name != character).copy(), truth
    pixels = sources[character].copy() if change.get("unchanged") else expression_of(sources[character], character, SIMULATED_EXPRESSION[character])
    if "erase" in change:
        pixels = spoil(pixels, character, change["erase"])
    if "mouth_moved" in change:
        # 嘴巴連同周圍的皮膚一起往下，仍在臉部輪廓以內。
        left, top, right, bottom = MOUTHS[character]
        pixels[top + change["mouth_moved"]:bottom + change["mouth_moved"], left:right] = pixels[top:bottom, left:right].copy()
    if change.get("clothes"):
        # 紅藍互換。臉部以下 40 像素才開始，頸部維持原色。
        pixels[face[3] + 40:, :, :3] = pixels[face[3] + 40:, :, 2::-1]
    if change.get("mirrored"):
        pixels = pixels[:, ::-1].copy()
    planes = np.dstack([pixels[..., :3] * (pixels[..., 3:].astype(np.float32) / 255), pixels[..., 3].astype(np.float32) / 255]).astype(np.float32)
    for name, bend in (("hair", ripple), ("tilt", tilt)):
        if name in change:
            planes = bend(planes, face, change[name])
    if "face_moved" in change:
        planes = ripple(planes, face, change["face_moved"], inward=True)
    if move != (0, 0, 1, 0):
        # 放大的倍數與工具還原時不同，誤差才不會剛好互相抵銷。
        planes = np.dstack([resample_sharp(planes[..., channel], truth.inverse(), (0, 0, planes.shape[1], planes.shape[0]), 2) for channel in range(4)])
    if "blur" in change:
        planes = smooth(planes, change["blur"])
    result = to_pixels(planes) if move != (0, 0, 1, 0) or change.keys() & {"hair", "tilt", "face_moved", "blur"} else pixels
    colour = result[..., :3].astype(np.float32)
    if "cast" in change:
        colour += np.array([1, 0.4, -1], np.float32) * change["cast"]
    if "gradient" in change:
        # 以臉部中心為準，左右各約 100 像素的範圍內由暗到亮。
        colour += (np.clip((np.arange(colour.shape[1]) - truth.center.real) / 200, -0.5, 0.5) * change["gradient"])[None, :, None]
    if "noise" in change:
        colour += np.random.default_rng(1).normal(0, change["noise"], colour.shape)
    result = np.dstack([np.clip(np.rint(colour), 0, 255).astype(np.uint8), result[..., 3]])
    if change.get("white"):
        flat = Image.new("RGBA", (result.shape[1], result.shape[0]), "white")
        flat.alpha_composite(Image.fromarray(result))
        result = np.asarray(flat)
    return result, truth


SHEET = (("mu", "combined"), ("yuan", "clothes"), ("mu", "hair_small"), ("yuan", "tilt_3"), ("mu", "hair_large"), ("yuan", "mirrored"))
COLUMNS = ["交付圖", "差異 12 倍，對齊前", "差異 12 倍，修正後", "只取臉部的合成"]


def tiles_of(base: np.ndarray, delivery: np.ndarray, result: dict, face: tuple) -> list[Image.Image]:
    """頭部與肩膀的正方形範圍。熱圖上的線是臉部輪廓，只有線以內進入成品。"""
    side = 380
    left = min(max((face[0] + face[2] - side) // 2, 0), base.shape[1] - side)
    area = (left, 0, left + side, side)
    grey = [eight_bit(on_grey(premultiply(pixels))) for pixels in (delivery, result["composite"])]
    maps = heat_images(result)
    full = Image.fromarray(result["mask"] > 0).convert("L")
    edge = np.asarray(full.filter(ImageFilter.MaxFilter(3))) > np.asarray(full)
    for pixels in maps.values():
        pixels[edge] = (0, 255, 120)
    return [Image.fromarray(pixels).crop(area).resize((TILE, TILE), Image.Resampling.LANCZOS) for pixels in (grey[0], maps["heat-before"], maps["heat-after"], grey[1])]


@functools.cache
def approved() -> dict[str, np.ndarray]:
    """核准的立繪。每個行程只解碼一次。"""
    return {name: np.asarray(Image.open(ROOT / f"art_sources/p13b/characters/{name}/reference.png")) for name in FACES}


def run(task: tuple[str, str]) -> tuple[str, dict, list[Image.Image] | None]:
    character, case = task
    label, _, change, expected = CASES[case]
    sources = approved()
    base, face = sources[character], FACES[character]
    delivery, truth = simulate(sources, character, case)
    path = WORK / "deliveries" / f"{character}-{case}.png"
    Image.fromarray(delivery).save(path, compress_level=1)
    report, result = process(ROOT / f"art_sources/p13b/characters/{character}/reference.png", path, face, WORK / "results" / f"{character}-{case}", OUTLINES[character])
    row = {"label": label, "expected": expected, "decision": report["decision"],
           "reasons": sorted({item["code"] for item in report["reasons"]}), "measured": report["measured"],
           "truth": truth.values(), "transform_error_px": None, "composite_vs_ideal": None}
    # 翻轉與換人沒有正確的變換，也沒有理想的合成可比。
    if result and not change.keys() & {"mirrored", "other"}:
        if "tilt" in change:
            turned = cmath.rect(1, math.radians(change["tilt"]))
            pivot = complex((face[0] + face[2]) / 2, face[3] + 5) + 0.5 * (1 + 1j)
            truth = Similarity(turned, (truth.center - pivot) * (turned - 1), truth.center)
        # 理想的合成：同一個遮罩直接換上沒有變形的模擬表情。
        ideal = compose(base, expression_of(base, character, SIMULATED_EXPRESSION[character]).astype(np.float32), result["mask"])
        used = result["mask"] > 0
        first, second = ideal[used][:, :3], result["composite"][used][:, :3]
        difference = np.abs(first.astype(int) - second)
        row["truth"] = truth.values()
        row["transform_error_px"] = distance(truth, result["transform"], face)
        # 成品在輪廓以外必須與立繪完全相同，任何案例都不例外。
        row["outside_outline_changed"] = int((result["composite"] != base).any(axis=-1)[~inside_outline(OUTLINES[character], base.shape[:2])].sum())
        row["composite_vs_ideal"] = {"psnr": psnr(first, second), "mean": float(difference.mean()), "max": int(difference.max())}
    return f"{character}-{case}", finite(row), tiles_of(base, delivery, result, face) if result and task in SHEET else None


def write_guides(folder: pathlib.Path) -> None:
    """給美術端的臉部遮罩（白色是可以改變的範圍），以及標在核准立繪上的示意圖。"""
    tiles = []
    for character, base in approved().items():
        inside = inside_outline(OUTLINES[character], base.shape[:2])
        Image.fromarray(inside).convert("1").save(folder / f"mask-{character}.png", optimize=True)
        shown = eight_bit(on_grey(premultiply(base)))
        shown[~inside] = shown[~inside] // 3
        face = FACES[character]
        left, top = (face[0] + face[2]) // 2 - 110, (face[1] + face[3]) // 2 - 110
        tiles.append((f"{NAMES[character]}\n可變更區域", [Image.fromarray(shown).crop((left, max(0, top), left + 220, max(0, top) + 220)).resize((TILE, TILE), Image.Resampling.LANCZOS)]))
    sheet(tiles, ["亮的部分可以改變"], folder / "face-area.jpg")


def main() -> int:
    started = time.monotonic()
    shutil.rmtree(WORK, ignore_errors=True)
    (WORK / "deliveries").mkdir(parents=True)
    (ROOT / "build/.gdignore").touch()
    tasks = [(character, case) for case in CASES for character in FACES]
    rows, tiles = {}, {}
    with concurrent.futures.ProcessPoolExecutor(4) as pool:
        for name, row, pictures in pool.map(run, tasks):
            rows[name] = row
            if pictures:
                tiles[name] = pictures
            values, error, ideal = row["measured"], row["transform_error_px"], row["composite_vs_ideal"]
            line = f"{name:<22} {row['decision']:<6} "
            if error is not None:
                line += f"變換誤差 {error:.2f} px　"
            if values:
                before, final = values["ring"]["raw"], values["ring"]["corrected"]
                line += f"外圍 {before['mean']:.1f}→{final['mean']:.1f}（最差格 {before['worst_cell']:.0f}→{final['worst_cell']:.1f}）　"
            if ideal:
                line += f"合成 {float(ideal['psnr']):.1f} dB　"
            print(line + "、".join(row["reasons"]), flush=True)
    report = {"note": "SIMULATED：由核准的立繪以已知的變形產生，不是正式美術，也不是真正的 AI 交付圖。",
              "faces": FACES, "limits": LIMITS, "review": REVIEW, "cases": rows}
    text = json.dumps(finite(report), ensure_ascii=False, indent=1) + "\n"
    (WORK / "results.json").write_text(text, encoding="utf-8")
    EVIDENCE.mkdir(parents=True, exist_ok=True)
    # 保留四位小數並去掉空白，方便放進版本庫。
    compact = json.loads(text, parse_float=lambda value: round(float(value), 4))
    (EVIDENCE / "align-results.json").write_text(json.dumps(compact, ensure_ascii=False, separators=(",", ":")) + "\n", encoding="utf-8")
    write_guides(WORK)
    captions = []
    for character, case in SHEET:
        row = rows[f"{character}-{case}"]
        verdict = {"accept": "符合", "review": "需人工確認", "reject": "退件，僅供檢視"}[row["decision"]]
        captions.append((f"{NAMES[character]}\n{row['label']}\n{verdict}\n\n模擬圖\n非正式美術", tiles[f"{character}-{case}"]))
    sheet(captions, COLUMNS, EVIDENCE / "align-simulated.jpg")
    wrong = [name for name, row in rows.items() if row.get("outside_outline_changed")]
    wrong += [name for name, row in rows.items() if row["expected"] and (row["decision"] == "accept" if row["expected"] == "caught" else row["expected"] != row["decision"])]
    print(f"{len(rows)} 個模擬案例，{time.monotonic() - started:.0f} 秒。與預期不符：{'、'.join(wrong) or '無'}")
    return 1 if wrong else 0


def single(character: str, delivery: str, folder: str) -> int:
    """處理一張真正的交付圖。回傳 0 為符合，1 為需人工確認，2 為退件。參數錯誤或中斷為 3，不可與需人工確認混淆。"""
    report, _ = process(ROOT / f"art_sources/p13b/characters/{character}/reference.png", pathlib.Path(delivery), FACES[character], pathlib.Path(folder), OUTLINES[character])
    print(report["decision"], "。".join(f"{item['message']}（{item['value']}，上限 {item['limit']}）" for item in report["reasons"] + report["remarks"]))
    return ["accept", "review", "reject"].index(report["decision"])


def command(arguments: list[str]) -> int:
    if not arguments:
        return main()
    if len(arguments) != 3 or arguments[0] not in FACES:
        print(__doc__, file=sys.stderr)
        return 3
    try:
        return single(*arguments)
    except Exception:  # 任何中斷都不可變成 Python 預設的 1，那代表需人工確認。
        traceback.print_exc()
        return 3


if __name__ == "__main__":
    sys.exit(command(sys.argv[1:]))
