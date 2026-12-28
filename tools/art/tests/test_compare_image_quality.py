"""需要 Pillow 與 numpy。CI 設定 ART_REQUIRE_PILLOW=1，缺少時視為失敗而不是略過。"""
import contextlib
import io
import json
import math
import os
import unittest

import support

try:
    import numpy as np
    from PIL import Image

    import compare_image_quality as quality
except ImportError:
    if os.environ.get("ART_REQUIRE_PILLOW"):
        raise
    raise unittest.SkipTest("未驗證：沒有 Pillow 與 numpy，略過畫質工具的測試")


def scene(mode="RGB", size=(64, 48)):
    """固定的漸層加細線，不使用亂數。"""
    y, x = np.mgrid[:size[1], :size[0]]
    pixels = np.stack([x * 3 % 256, y * 5 % 256, (x + y) * 2 % 256], axis=-1).astype(np.uint8)
    pixels[::8] = 240
    image = Image.fromarray(pixels)
    if mode == "RGBA":
        alpha = np.zeros((size[1], size[0]), np.uint8)
        alpha[14:34, 14:50] = 255
        alpha[13, 14:50] = 128
        image.putalpha(Image.fromarray(alpha))
    return image


class Metrics(unittest.TestCase):
    def test_identical_images(self):
        result = quality.compare(scene(), scene())
        self.assertEqual((result["surfaces"]["opaque"]["psnr"], result["surfaces"]["opaque"]["changed_share"], result["alpha"]), (math.inf, 0.0, None))
        self.assertAlmostEqual(result["surfaces"]["opaque"]["ssim"], 1.0)
        json.dumps(quality.finite(result), allow_nan=False)

    def test_psnr_matches_the_definition(self):
        first = np.full((20, 20, 3), 100, np.uint8)
        self.assertAlmostEqual(quality.psnr(first, first + 10), 10 * math.log10(255**2 / 100))

    def test_ssim_matches_a_direct_calculation(self):
        """以逐點套用論文公式的結果對照可分離的版本。"""
        first, second = quality.luma(np.asarray(scene())), quality.luma(np.asarray(scene().transpose(Image.Transpose.FLIP_LEFT_RIGHT)))
        axis = np.arange(11) - 5
        window = np.exp(-(axis[:, None] ** 2 + axis[None] ** 2) / 4.5)
        window /= window.sum()
        a, b = first[7:18, 9:20], second[7:18, 9:20]
        mean_a, mean_b = (window * a).sum(), (window * b).sum()
        var_a, var_b = (window * (a - mean_a) ** 2).sum(), (window * (b - mean_b) ** 2).sum()
        covariance = (window * (a - mean_a) * (b - mean_b)).sum()
        c1, c2 = 6.5025, 58.5225
        expected = (2 * mean_a * mean_b + c1) * (2 * covariance + c2) / ((mean_a**2 + mean_b**2 + c1) * (var_a + var_b + c2))
        self.assertAlmostEqual(quality.ssim_map(first, second)[7, 9], expected)

    def test_lower_quality_scores_lower(self):
        scores = []
        for level in (95, 60, 10):
            stream = io.BytesIO()
            scene().save(stream, "WEBP", quality=level)
            scores.append(quality.compare(scene(), Image.open(stream).convert("RGB"))["surfaces"]["opaque"])
        self.assertTrue(scores[0]["psnr"] > scores[1]["psnr"] > scores[2]["psnr"])
        self.assertTrue(scores[0]["ssim"] > scores[1]["ssim"] > scores[2]["ssim"])


    def test_local_damage_shows_up_in_the_detailed_scores(self):
        dark = np.asarray(scene(size=(120, 120))).copy()
        dark[:60] = dark[:60] // 8
        damaged = dark.copy()
        damaged[20:32, 20:32] += 12
        result = quality.compare(Image.fromarray(dark), Image.fromarray(damaged))["surfaces"]["opaque"]
        self.assertLess(result["dark_psnr"], result["psnr"])
        self.assertLess(result["ssim_worst_1pct"], result["ssim"] - 0.02)


class Transparency(unittest.TestCase):
    def test_compares_on_every_backdrop(self):
        result = quality.compare(scene("RGBA"), scene("RGBA"), {"theatre": Image.new("RGB", (10, 10), "red")})
        self.assertEqual(set(result["surfaces"]), {"white", "black", "theatre"})
        # 半透明像素變亮時，在黑底上最明顯。
        brighter = np.asarray(scene("RGBA")).copy()
        brighter[13, 14:50, 3] = 200
        worst = quality.compare(scene("RGBA"), Image.fromarray(brighter))
        self.assertEqual(worst["surfaces"][worst["worst"]]["psnr"], min(item["psnr"] for item in worst["surfaces"].values()))
        self.assertEqual(result["alpha"], {"max_difference": 0, "changed_pixels": 0, "edge_pixels": 36})

    def test_alpha_changes_are_counted(self):
        changed = scene("RGBA")
        changed.putpixel((20, 20), (*changed.getpixel((20, 20))[:3], 55))
        result = quality.compare(scene("RGBA"), changed)
        self.assertEqual((result["alpha"]["max_difference"], result["alpha"]["changed_pixels"]), (200, 1))
        self.assertLess(result["surfaces"][result["worst"]]["psnr"], math.inf)

    def test_colour_hidden_by_full_transparency_does_not_count(self):
        changed = scene("RGBA")
        changed.putpixel((0, 0), (255, 0, 0, 0))
        self.assertEqual(quality.compare(scene("RGBA"), changed)["surfaces"]["white"]["psnr"], math.inf)

    def test_empty_space_does_not_inflate_the_score(self):
        noisy = np.asarray(scene("RGBA")).copy()
        noisy[14:34, 14:50, 0] ^= 8
        small = quality.compare(scene("RGBA"), Image.fromarray(noisy))["surfaces"]["black"]["psnr"]
        canvas = [Image.new("RGBA", (400, 400)) for _ in range(2)]
        for target, image in zip(canvas, (scene("RGBA"), Image.fromarray(noisy))):
            target.paste(image, (100, 100))
        self.assertAlmostEqual(quality.compare(*canvas)["surfaces"]["black"]["psnr"], small)

    def test_a_fully_transparent_image(self):
        empty = Image.new("RGBA", (32, 32))
        self.assertEqual(quality.compare(empty, empty)["surfaces"]["white"]["psnr"], math.inf)


class CommandLine(support.FolderCase):
    def test_unreadable_and_mismatched_images(self):
        good = self.folder / "原圖 一.png"
        scene().save(good)
        other = self.folder / "小.png"
        scene(size=(32, 32)).save(other)
        broken = self.write("壞.png", support.png()[:-20])
        with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
            self.assertEqual(quality.main([str(good), str(good), "--json", str(self.folder / "結果.json")]), 0)
            self.assertEqual(json.loads((self.folder / "結果.json").read_text(encoding="utf-8"))["surfaces"]["opaque"]["psnr"], "inf")
            for bad in (other, broken, self.folder / "missing.png"):
                self.assertEqual(quality.main([str(good), str(bad)]), 2)


if __name__ == "__main__":
    unittest.main()
