"""側臉覆蓋圖原型：遮罩、透明邊緣、交付檢查與畫面驗收的判定。需要 Pillow 與 numpy，缺少時的處理與 test_overlays.py 相同。"""
import copy
import json
import os
import sys
import unittest

import support

sys.path.insert(0, str(support.TOOLS / "experiments"))
try:
    import numpy as np

    import edge_acceptance
    import edge_overlay as edge
    import overlays
except ImportError:
    if os.environ.get("ART_REQUIRE_PILLOW"):
        raise
    raise unittest.SkipTest("未驗證：沒有 Pillow 與 numpy，略過側臉覆蓋圖的測試")

SIZE, AREA = 224, [16, 48, 128, 128]
# 人物的左緣在 x = 60，臉部輪廓一直畫到那裡，與側臉相同。
OUTLINE = [[60, 80], [110, 80], [110, 144], [60, 144]]
EYE = np.s_[100:110, 60:76]
BOXES = [(60, 100, 76, 110)]
RESULTS = overlays.ROOT / "docs/images/art-opt-005/acceptance-results.json"


def body() -> np.ndarray:
    """左緣為直線的人物，外側 2 像素半透明，更外面完全透明而且是無意義的顏色。"""
    y, x = np.mgrid[:SIZE, :SIZE]
    pixels = np.stack([170 + x % 16, 120 + y % 16, 100 + (x + y) % 16], axis=-1).astype(np.uint8)
    alpha = np.where(x >= 60, 255, 0).astype(np.uint8)
    alpha[:, 58], alpha[:, 59] = 90, 190
    pixels[alpha == 0] = (0, 255, 0)
    return np.dstack([pixels, alpha])


def face() -> np.ndarray:
    return overlays.face_mask(OUTLINE, (SIZE, SIZE))


def expression(where=EYE) -> np.ndarray:
    image = body()
    image[where][..., :3] = image[where][..., :3] - 80
    return image


def codes(check) -> set[str]:
    return {problem.code for problem in check.problems}


class Mask(unittest.TestCase):
    def test_features_on_the_silhouette_are_fully_covered(self):
        old, new = overlays.check_expression(body(), expression(), AREA, face()), edge.check_expression(body(), expression(), AREA, face(), BOXES)
        self.assertIn("show-through", codes(old))
        self.assertEqual((codes(new), new.values["uncovered_pixels"], new.values["human_review"]), (set(), 0, True))
        # 沒有登記碰到輪廓的五官時沒有例外，與現行相同。
        self.assertIn("show-through", codes(edge.check_expression(body(), expression(), AREA, face())))

    def test_the_result_is_the_expression_and_the_alpha_is_untouched(self):
        shown = overlays.compose(body(), edge.build_patch(body(), expression(), AREA, face()), AREA)
        visible = body()[..., 3] >= edge.BORDER_ALPHA
        np.testing.assert_array_equal(shown[visible], expression()[visible])
        np.testing.assert_array_equal(shown[..., 3], body()[..., 3])

    def test_changes_outside_the_face_never_reach_the_patch(self):
        full = expression()
        full[60:70, 80:90, :3] = 0
        full[150:, :, 3] = 0
        np.testing.assert_array_equal(edge.build_patch(body(), full, AREA, face()), edge.build_patch(body(), expression(), AREA, face()))

    def test_the_outer_ring_is_never_drawn_and_every_registered_face_is_inside(self):
        weight = edge.edge_masks(np.zeros((192, 192), np.uint8))[1]
        self.assertEqual((weight[:edge.INSET].max(), weight[:, -edge.INSET:].max()), (0, 0))
        self.assertTrue((weight[edge.REACH:-edge.REACH, edge.REACH:-edge.REACH] == 255).all())
        for record in overlays.load_sets()["sets"]:
            left, top, width, height = record["patch"]
            for x, y in record["face"]:
                self.assertEqual(weight[y - top, x - left], 255, record["id"])

    def test_transparent_colours_match_the_importer(self):
        """逐像素依 Godot 的 Image::fix_alpha_edges 計算。畫面驗收另外以實際匯入的圖確認。"""
        pixels = np.random.default_rng(5).integers(0, 256, (24, 30, 4), np.uint8)
        pixels[..., 3] = np.where(np.random.default_rng(6).random((24, 30)) < 0.9, 5, 200)
        expected = pixels.copy()
        for y in range(24):
            for x in range(30):
                if pixels[y, x, 3] < 20:
                    near = [((y - v) ** 2 + (x - u) ** 2, v, u) for v in range(max(0, y - 4), min(24, y + 5)) for u in range(max(0, x - 4), min(30, x + 5)) if pixels[v, u, 3] >= 20]
                    if near:
                        expected[y, x, :3] = pixels[min(near)[1:]][:3]
        np.testing.assert_array_equal(edge.fix_border(pixels), expected)


class Checks(unittest.TestCase):
    def test_nothing_rejected_before_is_accepted_now(self):
        """遮罩改變後，原本會退件的都還要退件。五官離輪廓夠遠，因此沒有瑕疵時兩者都通過。"""
        clean = expression(np.s_[100:110, 80:96])
        self.assertEqual((codes(overlays.check_expression(body(), clean, AREA, face())), codes(edge.check_expression(body(), clean, AREA, face()))), (set(), set()))

        def hair(image):
            image[84:90, 114:120, :3] = 0

        def faint_outline(image):
            # 只有輪廓旁的髮絲變色，而且低於「改變」的定義。其他項目的平均都看不出來。
            image[52:76, 64:67, :3] += 11

        def outline(image):
            image[90:100, 59, 3] = 30

        def everywhere(image):
            image[..., :3] = np.clip(image[..., :3].astype(int) + 3, 0, 255)

        for change in (hair, faint_outline, outline, everywhere):
            full = clean.copy()
            change(full)
            old, new = overlays.check_expression(body(), full, AREA, face()), edge.check_expression(body(), full, AREA, face())
            with self.subTest(change.__name__):
                self.assertTrue(codes(old))
                self.assertLessEqual(codes(old), codes(new))
        self.assertEqual(codes(edge.check_expression(body(), expression()[:-1], AREA, face())), {"size"})

    def test_a_skin_shift_inside_the_face_is_rejected(self):
        for levels, expected in ((1, False), (3, True)):
            full = expression()
            full[face(), :3] += np.uint8(levels)
            self.assertEqual("skin-colour" in codes(edge.check_expression(body(), full, AREA, face())), expected, levels)

    def test_every_delivery_fault_is_rejected(self):
        """整圈的色暈、白邊，以及只染到半張臉的膚色，都不可只靠人發現。"""
        person = {"base": body(), "face": face()}
        for image in (body(), expression()):
            for fault, spoiled in edge_acceptance.delivery_faults(person, image).items():
                with self.subTest(fault):
                    self.assertTrue(codes(edge.check_expression(body(), spoiled, AREA, face(), BOXES)))

    def test_a_faint_glow_beside_a_feature_needs_a_person(self):
        """不到 12 階的改變，現行遮罩不畫也不檢查。出現在五官旁時工具分不出來，至少要標示。"""
        full = body()
        full[95:115, 60:63, :3] += 11
        check = edge.check_expression(body(), full, AREA, face(), BOXES)
        self.assertEqual((codes(check), check.values["human_review"]), (set(), True))
        full[82:86, 60:63, :3] += 11
        self.assertIn("outline-colour", codes(edge.check_expression(body(), full, AREA, face(), BOXES)))

    def test_anything_newly_accepted_is_marked_for_a_person(self):
        """現行會退件、這裡卻通過的圖，一定用到例外。以隨機位置、大小與顏色的改變確認。"""
        random, accepted = np.random.default_rng(5), 0
        for _ in range(60):
            full = body()
            for _ in range(random.integers(1, 4)):
                y, x = random.integers(70, 140), random.integers(55, 100)
                part = full[y:y + random.integers(2, 30), x:x + random.integers(2, 30), :3]
                part[:] = np.clip(part.astype(int) + random.integers(-60, 60, 3) // random.integers(1, 12), 0, 255)
            full[~face()] = body()[~face()]
            old, new = overlays.check_expression(body(), full, AREA, face()), edge.check_expression(body(), full, AREA, face(), BOXES)
            if old.problems and not new.problems:
                accepted += 1
                self.assertTrue(new.values["human_review"])
        self.assertGreater(accepted, 0)

    def test_a_front_face_is_judged_exactly_as_before(self):
        for record in overlays.load_sets()["sets"]:
            character = record["id"].split("_")[0]
            base = np.asarray(edge_acceptance.Image.open(overlays.ROOT / f"assets/art/characters/{character}/default/body.webp").convert("RGBA"))
            boxes = edge_acceptance.load(character, overlays.ROOT)["boxes"].values()
            self.assertEqual(edge.side_zones(base, record["patch"], overlays.face_mask(record["face"], base.shape[:2]), boxes), [], character)

    def test_a_finished_set(self):
        good = {"neutral": edge.build_patch(body(), body(), AREA, face()), "smile": edge.build_patch(body(), expression(), AREA, face())}
        self.assertEqual(edge.check_delivered(body(), good, AREA, face(), BOXES), ([], ["smile"]))
        self.assertEqual(edge.check_delivered(body(), {}, AREA, face()), ([], []))

        # 臉部輪廓包含透明像素時，修補過的顏色不可以被當成美術的改變。
        wide = overlays.face_mask([[55, 60], [130, 60], [130, 170], [55, 170]], body().shape[:2])
        self.assertTrue((body()[..., 3][wide] < edge.BORDER_ALPHA).any())
        same = {name: edge.build_patch(body(), body(), AREA, wide) for name in ("neutral", "smile")}
        self.assertEqual(edge.check_delivered(body(), same, AREA, wide, BOXES), ([], []))
        # 畫布的 (56, 100) 是透明的。改掉它的顏色仍然要退件。
        same["smile"][100 - AREA[1], 56 - AREA[0], 0] ^= 64
        self.assertEqual({problem.code for problem in edge.check_delivered(body(), same, AREA, wide, BOXES)[0]}, {"outside-change"})

        def broken(name, where, value):
            patches = copy.deepcopy(good)
            patches[name][where] = value
            return {problem.code for problem in edge.check_delivered(body(), patches, AREA, face(), BOXES)[0]}

        self.assertEqual(broken("smile", np.s_[5, 90, 0], 1), {"outside-change"})
        self.assertEqual(broken("neutral", np.s_[60, 60, 0], 1), {"neutral-differs"})
        self.assertEqual(broken("smile", np.s_[60, 60, 3], 9), {"mask"})
        self.assertEqual({problem.code for problem in edge.check_delivered(body(), {"smile": good["smile"]}, AREA, face(), BOXES)[0]}, {"neutral-missing"})
        self.assertEqual({problem.code for problem in edge.check_delivered(body(), good | {"grin": good["smile"]}, AREA, face(), BOXES)[0]}, {"unknown-expression"})


class Verdict(unittest.TestCase):
    """畫面驗收太久，不在 CI 執行。以提交的結果確認全部符合，而且每一項判定都真的會失敗。"""

    @classmethod
    def setUpClass(cls):
        cls.report = json.loads(RESULTS.read_text(encoding="utf-8"))

    def failures(self, change) -> str:
        report = copy.deepcopy(self.report)
        change(report)
        return "\n".join(edge_acceptance.verdict(report))

    def test_the_recorded_result_passes(self):
        self.assertEqual((self.report["failures"], edge_acceptance.verdict(self.report)), ([], []))
        self.assertEqual(set(self.report["characters"]), set(edge_acceptance.NAMES))
        self.assertEqual(len(self.report["display"]), len(edge_acceptance.NAMES) * len(edge_acceptance.VIEWS) * len(edge_acceptance.QUALITIES))
        for value in self.report["display"].values():
            self.assertEqual(set(value["new"]), set(overlays.EXPRESSIONS))

    def test_the_compression_of_the_portrait_is_reported(self):
        """立繪壓縮不合格與遮罩無關，但不可省略。周以辰 V1 在品質 95 未達 40 dB。"""
        self.assertEqual(self.report["base_failures"], edge_acceptance.base_failures(self.report))
        self.assertEqual([line[:3] for line in self.report["base_failures"]], ["周以辰"])
        report = copy.deepcopy(self.report)
        report["characters"]["mu"]["compression"]["psnr"] = 39.9
        report["characters"]["tang"]["compression"]["alpha"] = 1
        self.assertEqual([line[:3] for line in edge_acceptance.base_failures(report)], ["唐心妍", "江沐禾", "周以辰"])

    def test_the_old_mask_fails_on_the_side_face_only(self):
        for character, value in self.report["characters"].items():
            failed = [name for name, item in value["delivery"].items() if item["old"]]
            self.assertEqual(len(failed), 8 if character == "tang" else 0, character)

    def test_every_measure_is_enforced(self):
        for key, field, value in (("tang-lossless-bust720", "B", 3), ("tang-q95-bust720", "B", 5), ("mu-lossless-small", "edge", 3), ("zhou-q95-full720", "jump", 2.1), ("yuan-lossless-full1440", "offset", 1.9),
                                  ("mu-lossless-bust720", "channel_jump", 2.1), ("mu-lossless-bust720", "channel_offset", 1.9), ("mu-lossless-bust720", "inner_jump", 2.1), ("mu-lossless-bust720", "inner_channel_offset", 1.9), ("tang-q95-bust1440", "inner_jump", 2.1), ("tang-q95-bust1440", "switch", 3), ("tang-q95-bust1440", "switch_edge", 3)):
            with self.subTest(key=key, field=field):
                self.assertIn(key, self.failures(lambda report: report["display"][key]["new"]["tired"].update({field: value})))
        self.assertIn("switch", self.failures(lambda report: report["display"]["tang-q95-full720"]["imported_new"]["happy"].update(switch=3)))
        self.assertIn("fade50", self.failures(lambda report: report["display"]["tang-q95-full720"]["fade"].update(fade50=5)))
        self.assertIn("空的", self.failures(lambda report: report["display"]["tang-q95-full720"].update(measured=[0, 100])))
        self.assertIn("交付檢查", self.failures(lambda report: report["characters"]["tang"]["delivery"]["smile"].update(new=["fringe"])))
        self.assertIn("80 KiB", self.failures(lambda report: report["characters"]["mu"]["bytes"]["new"].update(happy=81921)))

    def test_every_fault_must_be_caught(self):
        """把反例的數字換成沒有瑕疵的畫面，每一位都必須回報沒有抓到。"""
        for character in edge_acceptance.NAMES:
            for fault, measure in edge_acceptance.CAUGHT_BY.items():
                if fault in edge_acceptance.SIDE and character != "tang":
                    continue

                def silence(report):
                    for key, value in report["display"].items():
                        if key.startswith(character):
                            value["broken"][fault][measure] = value["new"]["surprised"][measure]
                with self.subTest(character=character, fault=fault):
                    self.assertIn(f"{character} 的反例 {fault} 沒有被抓到", self.failures(silence))
        self.assertIn("沒有退件", self.failures(lambda report: report["characters"]["tang"]["faults"]["整圈白邊 1 像素"].update(smile=[])))

    def test_compression_noise_never_raises_the_limit(self):
        """品質 95 的內側：只放行遊戲匯入檔裡，與現行遮罩在同一個位置相同的跳動，並且一定列出來。"""
        for key in ("zhou-q95-bust720", "zhou-q95-small", "tang-q95-full720"):
            # 現行遮罩在這些畫面有 2.6～3.9 的瑕疵，不可以變成新的上限。各種背景合併的數字沒有例外。
            self.assertIn(key, self.failures(lambda report: report["display"][key]["new"]["tired"].update(inner_jump=2.1)))
            self.assertIn(key, self.failures(lambda report: report["display"][key]["imported_new"]["tired"].update(inner_jump_own=2.1)))
            for scheme in ("new", "imported_new"):
                self.assertIn(key, self.failures(lambda report: report["display"][key][scheme]["tired"].update(inner_offset=1.9)))
        listed = "\n".join(self.report["compression_noise"])
        for key, value in self.report["display"].items():
            for name, item in value["imported_new"].items():
                if item["inner_jump"] > 2.0:
                    self.assertIn(f"{key} imported_{name}", listed)

    def test_noise_is_compared_position_by_position(self):
        """最大值相同但位置或方向不同時，是新的瑕疵，不是既有的雜訊。"""
        size, columns = 200, np.arange(200)
        skin, plain = np.ones((size, size), bool), np.zeros((size, size, 3))

        def step(row: int, height: float) -> np.ndarray:
            picture = plain.copy()
            picture[row:row + 16, columns >= edge_acceptance.study.MARGIN + 8] = height
            return picture

        first, second = edge_acceptance.study.MARGIN, edge_acceptance.study.MARGIN + 48
        measure = lambda shown, old: edge_acceptance.own_jump(shown, old, plain, skin, 1.0)
        self.assertEqual(measure(step(first, 3), step(first, 3)), 0)
        self.assertEqual(measure(step(second, 3), step(first, 3)), 3)
        self.assertEqual(measure(step(first, 2.5), step(first, 3)), 2.5)
        self.assertEqual(measure(step(first, -3), step(first, 3)), 3)


if __name__ == "__main__":
    unittest.main()
