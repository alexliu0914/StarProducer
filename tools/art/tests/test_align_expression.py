"""整張重畫的表情圖：對齊、修色、局部合成與退件。需要 Pillow 與 numpy，缺少時的處理與 test_layering.py 相同。"""
import contextlib
import hashlib
import io
import json
import math
import os
import pathlib
import struct
import sys
import unittest
import zlib
from unittest import mock

import support

sys.path.insert(0, str(support.TOOLS / "experiments"))
try:
    import numpy as np
    from PIL import Image, ImageFilter

    import align_expression as tool
except ImportError:
    if os.environ.get("ART_REQUIRE_PILLOW"):
        raise
    raise unittest.SkipTest("未驗證：沒有 Pillow 與 numpy，略過表情對齊的測試")

SIZE = (256, 320)
FACE = (98, 60, 158, 130)
CENTER = (128, 95)


def scene(dx=0.0, dy=0.0, scale=1.0, rotation=0.0, smile=False, clothes=False, phase=0.0, earring=0.0):
    """以算式畫出的人物，依變換後的座標直接計算，不經內插，因此變換的正確答案是已知的。"""
    x, y = np.meshgrid(np.arange(SIZE[0]) + 0.5, np.arange(SIZE[1]) + 0.5)
    points = ((x + 1j * y) - complex(*CENTER) - complex(dx, dy)) / (scale * np.exp(1j * math.radians(rotation)))
    x, y = points.real + CENTER[0], points.imag + CENTER[1]
    head = 56 - np.hypot((x - 128) * 0.95, (y - 88) * 0.8)
    shoulders = np.minimum(y - 150 - np.abs(x - 118) * 0.35, 100 - np.abs(x - 122))
    neck = np.minimum(20 - np.abs(x - 128), y - 110)
    alpha = np.clip(np.maximum(np.maximum(head, shoulders), neck) + 0.5, 0, 1)
    # 頻率互不成比例，畫面才不會有第二個同樣吻合的位置。
    strands = 26 * np.sin(x / 3.1 + y / 17 + phase) + 22 * np.sin(y / 5.3 - x / 11 + phase * 1.7) + 14 * np.sin((x + 2 * y) / 8.7)
    colour = np.stack([118 + strands, 96 + strands * 0.8, 84 + strands * 0.6], axis=-1)
    skin = np.clip(np.minimum(18 - np.abs(x - CENTER[0]), 23 - np.abs(y - CENTER[1])) / 3, 0, 1)[..., None]
    colour = colour * (1 - skin) + np.array([214, 172, 148]) * skin
    spot = np.clip(6.5 - np.hypot(x - 170 - earring, y - 112), 0, 1)[..., None]
    colour = colour * (1 - spot) + np.array([240, 220, 60]) * spot
    if smile:
        mouth = np.clip(7 - np.hypot((x - 128) * 0.6, y - 112), 0, 1)[..., None]
        colour = colour * (1 - mouth) + np.array([150, 40, 50]) * mouth
    if clothes:
        colour = np.where((y > 175)[..., None], colour[..., ::-1] * 0.7 + 60, colour)
    return np.clip(np.rint(np.dstack([colour, alpha * 254])), 0, 255).astype(np.uint8)


def recolour(pixels, change):
    result = pixels.copy()
    result[..., :3] = np.clip(np.rint(pixels[..., :3] + np.asarray(change, float)), 0, 255)
    return result


BASE = scene()
IDEAL = scene(smile=True)


class Pixels(unittest.TestCase):
    """直接以像素呼叫 analyse 與 judge。"""

    def check(self, delivery):
        result = tool.analyse(BASE, delivery, FACE)
        return result, [item["code"] for item in tool.judge(result["measured"])]

    def used(self, result):
        """合成與理想結果在換上範圍內的平均差。"""
        area = result["mask"] == 255
        return float(np.abs(result["composite"][area][:, :3].astype(int) - IDEAL[area][:, :3]).mean())

    def test_known_transforms_are_recovered(self):
        for move in ((1.5, -0.6, 0.98, 0), (-14, 9.3, 1, 0), (3.2, 2, 1.03, -3)):
            with self.subTest(move=move):
                result, codes = self.check(scene(*move, smile=True))
                self.assertEqual(codes, [])
                self.assertLess(tool.distance(result["transform"], tool.similarity(FACE, *move), FACE), 0.1)
                self.assertLess(self.used(result), 1.5)

    def test_the_expression_does_not_pull_the_alignment(self):
        # 臉部範圍整塊位移，比任何表情都極端。對齊一旦用到臉部的像素就會被拉走。
        delivery, area = IDEAL.copy(), tool.window(FACE)
        delivery[area] = scene(2, 1.5)[area]
        self.assertLess(tool.distance(self.check(delivery)[0]["transform"], tool.similarity(FACE), FACE), 0.02)
        # 離群值的權重也擋得住上面的例子，因此另外確認臉部與緊鄰的像素真的沒有權重。
        for reach in (tool.WIDE, tool.CLOSE):
            weight = tool.neighbourhood(SIZE, FACE, reach)
            self.assertEqual(float(weight[tool.window(tool.grow(FACE, 1, SIZE))].max()), 0)
            self.assertGreater(float(weight[FACE[1] - 4, CENTER[0]]), 0.9)

    def test_recoloured_clothes_are_ignored_but_reported(self):
        result, codes = self.check(scene(3.4, 1.2, smile=True, clothes=True))
        self.assertEqual(codes, [])
        self.assertLess(tool.distance(result["transform"], tool.similarity(FACE, 3.4, 1.2), FACE), 0.2)
        self.assertIn("ignored_body", [item["code"] for item in tool.remarks(result["measured"])])
        worst = result["measured"]["outside_face_worst_cells"][0]
        self.assertGreater(worst["mean"], 20)
        self.assertGreaterEqual(worst["y"] + 64, 175)

    def test_a_moved_head_is_rejected_even_when_the_face_fits(self):
        """只有頭移動，肩膀留在原位。"""
        self.assertNotIn("head_moved", self.check(scene(smile=True))[1])
        share = np.clip((150 - np.arange(SIZE[1])) / 12, 0, 1)[:, None, None]
        delivery = np.rint(scene(5, 0, smile=True) * share + IDEAL * (1 - share)).astype(np.uint8)
        result, codes = self.check(delivery)
        self.assertGreater(result["measured"]["head_vs_shoulders_px"], tool.LIMITS["head_moved_px"])
        self.assertIn("head_moved", codes)

    def test_hair_and_earrings_beside_the_face_keep_the_approved_pixels(self):
        """反例：矩形範圍包含耳環與瀏海，只看矩形就會把錯的內容換進成品，而且不回報。"""
        points = ((106, 80), (150, 80), (150, 128), (106, 128))
        clean = tool.analyse(BASE, IDEAL, FACE, points)["measured"]
        self.assertEqual((tool.judge(clean), [item["code"] for item in tool.remarks(clean) if item["review"]]), ([], []))
        delivery = IDEAL.copy()
        delivery[62:80, 100:156, :3] = 20
        result = tool.analyse(BASE, delivery, FACE, points)
        outside = ~tool.inside_outline(points, BASE.shape[:2])
        self.assertTrue((result["composite"][outside] == BASE[outside]).all(), "緊鄰輪廓的髮絲也不可帶進成品")
        self.assertEqual(result["mask"][95, 128], 255)
        self.assertIn("ignored_beside_face", [item["code"] for item in tool.remarks(result["measured"]) if item["review"]])

    def test_a_small_mark_on_the_clothes_is_not_averaged_away(self):
        delivery = IDEAL.copy()
        delivery[250:262, 110:126, :3] = 255
        measured = self.check(delivery)[0]["measured"]
        self.assertLess(measured["outside_face"]["body"]["changed_share"], tool.REVIEW["body"])
        self.assertIn("ignored_spot", [item["code"] for item in tool.remarks(measured) if item["review"]])

    def test_a_thin_line_in_the_empty_area_is_found(self):
        delivery = IDEAL.copy()
        delivery[20, 200:245] = 255
        measured = self.check(delivery)[0]["measured"]
        self.assertEqual(measured["stray_pixels"], 45)
        self.assertEqual([item["code"] for item in tool.remarks(measured) if item["review"]], ["ignored_stray"])

    def test_identical_images_only_lack_an_expression(self):
        result, codes = self.check(BASE)
        self.assertEqual((codes, [item["code"] for item in tool.remarks(result["measured"])]), ([], ["face_unchanged"]))
        self.assertTrue((result["composite"] == BASE).all())

    def test_colour_drift_is_measured_and_removed(self):
        for change in ([8, 3, -8], np.linspace(-12, 12, SIZE[0])[None, :, None]):
            result, codes = self.check(recolour(IDEAL, change))
            ring = result["measured"]["ring"]
            self.assertEqual(codes, [])
            self.assertGreater(ring["aligned"]["mean"], 2)
            self.assertLess(ring["corrected"]["mean"], 0.5)
            self.assertLess(self.used(result), 0.8)
        self.assertGreater(result["measured"]["colour"]["shift"], 1)

    def test_everything_outside_the_mask_is_the_approved_picture(self):
        result, _ = self.check(recolour(scene(5, 3, 1.02, 1, smile=True, clothes=True), [6, 0, -6]))
        composite, mask = result["composite"], result["mask"]
        self.assertTrue((composite[..., 3] == BASE[..., 3]).all())
        self.assertTrue((composite[mask == 0] == BASE[mask == 0]).all())
        self.assertGreater(int((composite != BASE).any(axis=-1).sum()), 100)
        outer = np.zeros(mask.shape, bool)
        outer[FACE[1] - tool.FEATHER:FACE[3] + tool.FEATHER, FACE[0] - tool.FEATHER:FACE[2] + tool.FEATHER] = True
        self.assertFalse((mask[~outer] > 0).any())

    def test_the_half_transparent_outline_keeps_its_alpha(self):
        """側臉的五官緊貼半透明的輪廓。顏色跟著表情改變，Alpha 一律沿用立繪。"""
        base, delivery = BASE.copy(), IDEAL.copy()
        base[70:90, 100:104, 3] = delivery[70:90, 100:104, 3] = 120
        delivery[76:84, 100:112, :3] = 20
        result = tool.analyse(base, delivery, FACE)
        self.assertTrue((result["composite"][..., 3] == base[..., 3]).all())
        self.assertTrue((result["composite"][76:84, 100:112, :3] == 20).all())
        self.assertEqual(result["measured"]["ghost"], {"pixels": 0, "max": 0.0})

    def test_a_feature_at_the_edge_of_the_face_leaves_no_ghost(self):
        """反例：ART-OPT-004 在輪廓內側一律與立繪混合，靠近輪廓的五官會留下殘影，而且沒有退件。"""
        points = ((106, 80), (150, 80), (150, 128), (106, 128))
        spot = np.s_[100:108, 106:118]
        ideal = IDEAL.copy()
        ideal[spot][..., :3] = 20
        moved = np.roll(ideal, 5, axis=1)
        result = tool.analyse(BASE, moved, FACE, points)
        self.assertEqual((result["measured"]["ghost"]["pixels"], [item["code"] for item in tool.judge(result["measured"])]), (0, []))
        self.assertLess(int(np.abs(result["composite"][spot][..., :3].astype(int) - 20).max()), 2)
        with mock.patch.object(tool, "replacement_mask", lambda base, pixels, opacity, allowed: tool.blend_mask(allowed)):
            old = tool.analyse(BASE, moved, FACE, points)["measured"]
        self.assertGreater(old["ghost"]["pixels"], 0)
        self.assertEqual([item["code"] for item in tool.judge(old)], ["ghost"])
        self.assertEqual(tool.LIMITS["ghost_pixels"], 0)

    def test_a_change_beside_the_silhouette_needs_a_person(self):
        """反例：許知遠的下巴緊貼人物輪廓。那裡變暗時分不出是陰影還是黑邊，不可自動判定為符合。"""
        base = tool.approved()["yuan"]
        delivery = tool.expression_of(base, "yuan", "tired")
        face, points = tool.FACES["yuan"], tool.OUTLINES["yuan"]

        def reviews(pixels):
            measured = tool.analyse(base, pixels, face, points)["measured"]
            return [item["code"] for item in tool.remarks(measured) if item["review"]]

        self.assertEqual(reviews(delivery), [])
        near = np.zeros(base.shape[:2], bool)
        area = tool.window(tool.grow(face, 16, (base.shape[1], base.shape[0])))
        near[area] = tool.silhouette_masks(np.where(base[area][..., 3] >= tool.ALPHA_CEILING, 255, 0))[1] < 255
        near &= tool.inside_outline(points, base.shape[:2]) & (base[..., 3] >= tool.ALPHA_CEILING)
        rows = np.arange(base.shape[0])[:, None]
        near &= (rows > face[1] + 60)
        self.assertGreater(int(near.sum()), 100)
        for levels in (15, 30):
            darker = delivery.copy()
            darker[near, :3] = np.clip(darker[near, :3].astype(int) - levels, 0, 255)
            with self.subTest(levels=levels):
                self.assertIn("ignored_near_silhouette", reviews(darker))

    def test_unchanged_skin_is_still_blended_at_the_edge(self):
        """沒有改變的皮膚繼續漸層混合，重畫造成的些微色差才不會在輪廓上出現接縫。"""
        points = ((106, 80), (150, 80), (150, 128), (106, 128))
        result = tool.analyse(BASE, recolour(IDEAL, [3, 1, -3]), FACE, points)
        band = tool.inside_outline(points, BASE.shape[:2]) & (tool.blend_mask(tool.inside_outline(points, BASE.shape[:2])) < 255)
        self.assertTrue((result["mask"][band] < 255).any())
        self.assertEqual(result["measured"]["ghost"]["pixels"], 0)

    def test_pictures_that_cannot_be_repaired_are_rejected(self):
        hole = IDEAL.copy()
        hole[80:86, 120:126, 3] = 0
        blurred = np.asarray(Image.fromarray(IDEAL).filter(ImageFilter.GaussianBlur(2.5)))
        cases = {
            "平移過大且切到頭": (scene(dy=-41, smile=True), {"transform_out_of_range", "head_cropped"}),
            "旋轉過大": (scene(rotation=7, smile=True), {"transform_out_of_range"}),
            "翻轉": (BASE[:, ::-1], {"low_correlation", "ring_mismatch"}),
            "髮絲重畫": (scene(phase=0.9, smile=True), {"ring_mismatch"}),
            "色偏過大": (recolour(IDEAL, [28, 10, -28]), {"colour_out_of_range"}),
            "模糊": (blurred, {"too_soft"}),
            "臉上有洞": (hole, {"face_transparent"}),
        }
        for name, (delivery, expected) in cases.items():
            with self.subTest(name=name):
                self.assertLessEqual(expected, set(self.check(delivery)[1]))

    def test_a_single_misplaced_detail_is_not_averaged_away(self):
        result, codes = self.check(scene(smile=True, earring=7))
        self.assertLess(result["measured"]["ring"]["corrected"]["mean"], tool.LIMITS["ring_mean"])
        self.assertIn("ring_mismatch", codes)

    def test_a_changed_head_outline_is_rejected(self):
        bigger = IDEAL.copy()
        bigger[30:60, 62:74] = (118, 96, 84, 254)
        self.assertIn("outline_differs", self.check(bigger)[1])

    def test_every_limit_is_enforced_and_unknown_numbers_fail(self):
        good = tool.analyse(BASE, IDEAL, FACE)["measured"]
        self.assertEqual(tool.judge(good), [])
        for name in tool.LIMITS:
            with self.subTest(name=name), mock.patch.dict(tool.LIMITS, {name: math.nan}):
                self.assertEqual(len(tool.judge(good)), 1)
        for name in ("last_step_px", "correlation", "margin", "disagreement_px"):
            with self.subTest(name=name):
                self.assertTrue(tool.judge({**good, name: math.nan}))

    def test_a_face_without_surroundings_is_refused(self):
        with self.assertRaises(ValueError):
            tool.analyse(BASE, IDEAL, (98, 10, 158, 80))


class Files(support.FolderCase):
    def setUp(self):
        super().setUp()
        self.base, self.delivery = self.folder / "base.png", self.folder / "delivery.png"
        Image.fromarray(BASE).save(self.base)
        self.out = self.folder / "out"

    def run_with(self, delivery):
        delivery.save(self.delivery)
        return tool.process(self.base, self.delivery, FACE, self.out)[0]

    def digests(self):
        return {path.name: hashlib.sha256(path.read_bytes()).hexdigest() for path in (self.base, self.delivery)}

    def test_results_are_separate_repeatable_and_leave_the_inputs_alone(self):
        delivery = Image.fromarray(scene(2.3, 1.1, smile=True, clothes=True))
        delivery.save(self.delivery)
        before = self.digests()
        report = self.run_with(delivery)
        first = {name: (self.out / name).read_bytes() for name in tool.OUTPUTS}
        # 臉部可以合成，但衣服換了顏色，因此不能自動通過。
        self.assertEqual(report["decision"], "review")
        self.run_with(delivery)
        self.assertEqual(first, {name: (self.out / name).read_bytes() for name in tool.OUTPUTS})
        self.assertEqual(before, self.digests())
        self.assertEqual(json.loads(first["report.json"]), json.loads(json.dumps(report)))
        with Image.open(self.out / "composite.png") as composite:
            self.assertEqual((composite.mode, composite.size), ("RGBA", SIZE))

    def test_only_the_face_may_differ_to_pass_without_a_person(self):
        self.assertEqual(self.run_with(Image.fromarray(scene(2.3, 1.1, smile=True)))["decision"], "accept")
        note = {"review": True}
        self.assertEqual((tool.decide([], [note]), tool.decide([], [{"review": False}]), tool.decide([note], [])), ("review", "accept", "reject"))

    def test_exit_codes_do_not_mix_errors_with_review(self):
        with mock.patch.object(tool, "single", side_effect=RuntimeError("任何中斷")), contextlib.redirect_stderr(io.StringIO()):
            for arguments in (["mu", "a.png", "out"], ["tang", "a.png", "out"], ["mu"]):
                self.assertEqual(tool.command(arguments), 3)
        for decision, code in (("accept", 0), ("review", 1), ("reject", 2)):
            report = {"decision": decision, "reasons": [], "remarks": []}
            with mock.patch.object(tool, "process", return_value=(report, None)), contextlib.redirect_stdout(io.StringIO()):
                self.assertEqual(tool.command(["mu", "a.png", "out"]), code)

    def test_an_oversized_header_is_unreadable_not_a_crash(self):
        # 只改檔頭宣告的尺寸，不真的產生大圖。
        data = bytearray(support.png(4, 4, alpha=True))
        data[16:24] = struct.pack(">II", 20000, 20000)
        data[29:33] = struct.pack(">I", zlib.crc32(data[12:29]))
        self.delivery.write_bytes(bytes(data))
        self.assertEqual([item["code"] for item in tool.process(self.base, self.delivery, FACE, self.out)[0]["reasons"]], ["unreadable"])

    def test_the_outline_is_the_one_used_by_the_overlays(self):
        """ART-OPT-003 的設定檔使用遊戲畫布的座標，這裡使用原圖座標。兩邊必須是同一個範圍。"""
        path = tool.ROOT / "tools/art/expression_sets.json"
        if not path.exists():
            self.skipTest("未驗證：還沒有 ART-OPT-003 的設定檔")
        for record in json.loads(path.read_text(encoding="utf-8"))["sets"]:
            for body, source in record["bodies"].items():
                character = body.split("_")[1]
                offset = [round(size * ratio) - at for size, ratio, at in zip(tool.CANVAS, tool.FOOT, source["foot"])]
                self.assertEqual([(x - offset[0], y - offset[1]) for x, y in record["face"]], list(tool.OUTLINES[character]), body)

    def test_the_outline_stays_inside_the_box_used_for_alignment(self):
        for character, points in tool.OUTLINES.items():
            left, top, right, bottom = tool.FACES[character]
            self.assertTrue(all(left <= x < right and top <= y < bottom for x, y in points), character)

    def test_sixteen_bit_files_are_rejected(self):
        self.run_with(Image.fromarray(IDEAL))
        data = bytearray(self.delivery.read_bytes())
        data[24] = 16
        self.delivery.write_bytes(bytes(data))
        self.assertEqual(tool.process(self.base, self.delivery, FACE, self.out)[0]["decision"], "reject")

    def test_a_rejection_leaves_no_composite_even_from_an_earlier_run(self):
        self.out.mkdir()
        (self.out / "composite.png").write_bytes(b"previous")
        report = self.run_with(Image.fromarray(recolour(IDEAL, [28, 10, -28])))
        self.assertEqual(report["decision"], "reject")
        self.assertFalse((self.out / "composite.png").exists())
        self.assertTrue((self.out / "heat-after.jpg").exists())

    def test_wrong_files_are_rejected_before_alignment(self):
        flat = Image.new("RGBA", SIZE, "white")
        flat.alpha_composite(Image.fromarray(IDEAL))
        cases = {"wrong_size": Image.fromarray(IDEAL).resize((512, 640)), "wrong_mode": Image.fromarray(IDEAL).convert("RGB"), "no_transparency": flat}
        for code, delivery in cases.items():
            with self.subTest(code=code):
                report = self.run_with(delivery)
                self.assertEqual((report["decision"], [item["code"] for item in report["reasons"]]), ("reject", [code]))
        self.delivery.write_bytes(self.delivery.read_bytes()[:200])
        self.assertEqual(tool.process(self.base, self.delivery, FACE, self.out)[0]["reasons"][0]["code"], "unreadable")

    def test_approved_folders_and_inputs_cannot_be_overwritten(self):
        Image.fromarray(IDEAL).save(self.delivery)
        for folder in (self.folder / "art_sources/p13b", self.folder / "Assets/art", self.folder / "out/../assets", tool.ROOT / "art_sources"):
            with self.subTest(folder=str(folder)), self.assertRaises(ValueError):
                tool.process(self.base, self.delivery, FACE, folder)
        self.assertFalse((self.folder / "art_sources").exists())
        composite = self.folder / "composite.png"
        self.delivery.rename(composite)
        content = composite.read_bytes()
        with self.assertRaises(ValueError):
            tool.process(self.base, composite, FACE, self.folder)
        self.assertEqual(composite.read_bytes(), content)

    @unittest.skipIf(sys.platform == "win32", "Windows 建立符號連結需要額外權限")
    def test_links_do_not_get_around_the_protection(self):
        Image.fromarray(IDEAL).save(self.delivery)
        (self.folder / "assets").mkdir()
        (self.folder / "innocent").symlink_to(self.folder / "assets", target_is_directory=True)
        with self.assertRaises(ValueError):
            tool.process(self.base, self.delivery, FACE, self.folder / "innocent")
        self.out.mkdir()
        (self.out / "report.json").symlink_to(self.folder / "assets/report.json")
        with self.assertRaises(ValueError):
            tool.process(self.base, self.delivery, FACE, self.out)
        self.assertEqual(list(pathlib.Path(self.folder / "assets").iterdir()), [])


if __name__ == "__main__":
    unittest.main()
