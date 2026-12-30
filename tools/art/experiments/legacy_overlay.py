"""ART-OPT-003 的覆蓋圖：遮罩避開人物輪廓。正式工具已不使用，只保留給舊實驗、反例與新舊比較。"""
from __future__ import annotations

import numpy as np

import align_expression
import overlays


def build_patch(base: np.ndarray, full: np.ndarray, area: list[int], face: np.ndarray | None = None) -> np.ndarray:
    """臉部輪廓以內取自完整表情圖，以外一律沿用立繪，Alpha 是遮罩。省略 face 只用來製造反例。"""
    crop = full[overlays.region(area)]
    weight = overlays.silhouette_masks(base[overlays.region(area)][..., 3])[1]
    if face is not None:
        # 遮罩為 0 的地方也用立繪。畫面上看不到，但縮小顯示時會混進旁邊的像素。
        crop = np.where((face[overlays.region(area)] & (weight > 0))[..., None], crop, base[overlays.region(area)])
    return np.dstack([crop[..., :3], weight])


def alignment_mask(alpha: np.ndarray, allowed: np.ndarray) -> np.ndarray:
    """ART-OPT-004 自動對齊的合成遮罩：輪廓內側一律與立繪混合，並避開半透明的邊緣。五官靠近輪廓時會留下殘影。"""
    rows, columns = np.flatnonzero(allowed.any(axis=1)), np.flatnonzero(allowed.any(axis=0))
    near = np.s_[max(0, rows[0] - 32):rows[-1] + 33, max(0, columns[0] - 32):columns[-1] + 33]
    solid = np.zeros(alpha.shape, np.uint8)
    solid[near] = overlays.silhouette_masks(np.where(alpha[near] >= align_expression.ALPHA_CEILING, 255, 0))[1]
    return np.minimum(solid, align_expression.blend_mask(allowed))


def check_expression(base: np.ndarray, full: np.ndarray, area: list[int], face: np.ndarray) -> overlays.Check:
    return overlays.measure_with(base, full, area, face, overlays.silhouette_masks)
