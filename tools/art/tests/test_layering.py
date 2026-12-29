"""表情圖層的重組與對齊。需要 Pillow 與 numpy，缺少時的處理與 test_compare_image_quality.py 相同。"""
import os
import sys
import unittest

import support

sys.path.insert(0, str(support.TOOLS / "experiments"))
try:
    import numpy as np
    from PIL import Image

    import layering
except ImportError:
    if os.environ.get("ART_REQUIRE_PILLOW"):
        raise
    raise unittest.SkipTest("未驗證：沒有 Pillow 與 numpy，略過圖層的測試")

SIZE = 200
FEATURES = {"eye_l": (80, 90, 12, 8), "mouth": (100, 130, 14, 8)}
AREA = (32, 48, 128, 128)


def body():
    """有紋理的圓形人物，外緣半透明。"""
    y, x = np.mgrid[:SIZE, :SIZE]
    pixels = np.stack([x % 256, y % 256, (x * 7 + y * 3) % 256], axis=-1).astype(np.uint8)
    alpha = np.clip((95 - np.hypot(x - 100, y - 100)) * 40, 0, 255).astype(np.uint8)
    return np.dstack([pixels, alpha])


def stack(base, patch, position):
    result = Image.fromarray(base)
    result.alpha_composite(Image.fromarray(patch), position)
    return np.asarray(result)


def patch_of(full, mask):
    left, top, width, height = AREA
    patch = full[top:top + height, left:left + width].copy()
    patch[..., 3] = mask
    return patch


class Recomposition(unittest.TestCase):
    def setUp(self):
        self.base = body()
        self.full = layering.warp(self.base, FEATURES, (0, 0.6, 3, 1.4))
        left, top, width, height = AREA
        self.mask = layering.patch_masks(self.base[top:top + height, left:left + width, 3])[1]

    def difference(self, image):
        return int(np.abs(image.astype(int) - self.full.astype(int)).max())

    def test_a_feathered_patch_rebuilds_the_expression(self):
        self.assertGreater(self.difference(self.base), 20)
        self.assertLessEqual(self.difference(stack(self.base, patch_of(self.full, self.mask), AREA[:2])), 1)

    def test_a_patch_in_the_wrong_place_is_visible(self):
        self.assertGreater(self.difference(stack(self.base, patch_of(self.full, self.mask), (AREA[0] + 1, AREA[1]))), 20)

    def test_transparent_overlays_let_the_old_face_show_through(self):
        left, top, width, height = AREA
        thin = np.zeros((height, width), np.uint8)
        for cx, cy, rx, ry in FEATURES.values():
            thin = np.maximum(thin, layering.ellipse_mask((height, width), (cx - left, cy - top, rx, ry), 0.6, 0.5))
        self.assertGreater(self.difference(stack(self.base, patch_of(self.full, thin), AREA[:2])), 10)

    def test_the_outline_is_untouched(self):
        self.assertTrue((self.full[..., 3] == self.base[..., 3]).all())
        self.assertTrue((stack(self.base, patch_of(self.full, self.mask), AREA[:2])[..., 3] == self.base[..., 3]).all())

    def test_covering_the_soft_outline_would_thicken_it(self):
        naive = layering.feather_mask(AREA[2:], layering.FEATHER)
        self.assertGreater(self.difference(stack(self.base, patch_of(self.full, naive), AREA[:2])), 10)

    def test_neutral_changes_nothing(self):
        self.assertTrue((layering.warp(self.base, FEATURES, layering.EXPRESSIONS["neutral"]) == self.base).all())


class Alignment(unittest.TestCase):
    def test_aligned_areas_cover_the_original_on_the_grid(self):
        for area in ((547, 179, 151, 149), (16, 32, 16, 48), (1, 1, 1, 1)):
            left, top, width, height = layering.align(area)
            self.assertEqual([value % 16 for value in (left, top, width, height)], [0, 0, 0, 0])
            self.assertTrue(left <= area[0] and top <= area[1] and left + width >= area[0] + area[2] and top + height >= area[1] + area[3])

    def test_the_face_patch_is_on_the_grid(self):
        self.assertEqual(tuple(layering.align(layering.PATCH)), layering.PATCH)

    def test_seams_are_measured(self):
        truth = np.full((90, 90, 3), 100, np.uint8)
        shifted = truth.copy()
        shifted[20:70, 20:70] += 6
        self.assertEqual((layering.seam_step(truth, truth), layering.seam_step(truth, shifted)), (0.0, 6.0))


if __name__ == "__main__":
    unittest.main()
