"""側臉與統一的覆蓋方案：遮罩、透明邊緣、交付檢查、重組、試作登記，以及畫面驗收的判定。需要 Pillow 與 numpy，缺少時的處理與 test_overlays.py 相同。"""
import copy
import json
import os
import sys
import unittest
from unittest import mock

import support

sys.path.insert(0, str(support.TOOLS / "experiments"))
try:
    import numpy as np

    import edge_acceptance
    import legacy_overlay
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
RESULTS = overlays.ROOT / "docs/images/art-opt-006/acceptance-results.json"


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
        old, new = legacy_overlay.check_expression(body(), expression(), AREA, face()), overlays.check_expression(body(), expression(), AREA, face(), BOXES)
        self.assertIn("show-through", codes(old))
        self.assertEqual((codes(new), new.values["uncovered_pixels"], new.values["human_review"]), (set(), 0, True))
        # 沒有登記碰到輪廓的五官時沒有例外，與現行相同。
        self.assertIn("show-through", codes(overlays.check_expression(body(), expression(), AREA, face())))

    def test_the_result_is_the_expression_and_the_alpha_is_untouched(self):
        shown = overlays.compose(body(), overlays.build_patch(body(), expression(), AREA, face()), AREA)
        visible = body()[..., 3] >= overlays.BORDER_ALPHA
        np.testing.assert_array_equal(shown[visible], expression()[visible])
        np.testing.assert_array_equal(shown[..., 3], body()[..., 3])

    def test_changes_outside_the_face_never_reach_the_patch(self):
        full = expression()
        full[60:70, 80:90, :3] = 0
        full[150:, :, 3] = 0
        np.testing.assert_array_equal(overlays.build_patch(body(), full, AREA, face()), overlays.build_patch(body(), expression(), AREA, face()))

    def test_the_outer_ring_is_never_drawn_and_every_registered_face_is_inside(self):
        weight = overlays.patch_masks(np.zeros((192, 192), np.uint8))[1]
        self.assertEqual((weight[:overlays.INSET].max(), weight[:, -overlays.INSET:].max()), (0, 0))
        self.assertTrue((weight[overlays.REACH:-overlays.REACH, overlays.REACH:-overlays.REACH] == 255).all())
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
        np.testing.assert_array_equal(overlays.fix_border(pixels), expected)


class Checks(unittest.TestCase):
    def test_nothing_rejected_before_is_accepted_now(self):
        """遮罩改變後，原本會退件的都還要退件。五官離輪廓夠遠，因此沒有瑕疵時兩者都通過。"""
        clean = expression(np.s_[100:110, 80:96])
        self.assertEqual((codes(legacy_overlay.check_expression(body(), clean, AREA, face())), codes(overlays.check_expression(body(), clean, AREA, face()))), (set(), set()))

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
            old, new = legacy_overlay.check_expression(body(), full, AREA, face()), overlays.check_expression(body(), full, AREA, face())
            with self.subTest(change.__name__):
                self.assertTrue(codes(old))
                self.assertLessEqual(codes(old), codes(new))
        self.assertEqual(codes(overlays.check_expression(body(), expression()[:-1], AREA, face())), {"size"})

    def test_a_skin_shift_inside_the_face_is_rejected(self):
        for levels, expected in ((1, False), (3, True)):
            full = expression()
            full[face(), :3] += np.uint8(levels)
            self.assertEqual("skin-colour" in codes(overlays.check_expression(body(), full, AREA, face())), expected, levels)

    def test_every_delivery_fault_is_rejected(self):
        """整圈的色暈、白邊，以及只染到半張臉的膚色，都不可只靠人發現。"""
        person = {"base": body(), "face": face()}
        for image in (body(), expression()):
            for fault, spoiled in edge_acceptance.delivery_faults(person, image).items():
                with self.subTest(fault):
                    self.assertTrue(codes(overlays.check_expression(body(), spoiled, AREA, face(), BOXES)))

    def test_a_faint_glow_beside_a_feature_needs_a_person(self):
        """不到 12 階的改變，舊遮罩不畫也不檢查。出現在五官旁時工具分不出來，至少要標示。"""
        full = body()
        full[95:115, 60:63, :3] += 11
        check = overlays.check_expression(body(), full, AREA, face(), BOXES)
        self.assertEqual((codes(check), check.values["human_review"]), (set(), True))
        full[82:86, 60:63, :3] += 11
        self.assertIn("outline-colour", codes(overlays.check_expression(body(), full, AREA, face(), BOXES)))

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
            old, new = legacy_overlay.check_expression(body(), full, AREA, face()), overlays.check_expression(body(), full, AREA, face(), BOXES)
            if old.problems and not new.problems:
                accepted += 1
                self.assertTrue(new.values["human_review"])
        self.assertGreater(accepted, 0)

    def test_a_side_face_needs_a_person_whatever_changed(self):
        """以立繪判斷，不看這張圖改了什麼。沒有碰到輪廓的五官時不需要。"""
        for image in (body(), expression(np.s_[100:110, 80:96]), expression()):
            self.assertTrue(overlays.check_expression(body(), image, AREA, face(), BOXES).values["human_review"])
            self.assertFalse(overlays.check_expression(body(), image, AREA, face(), [(80, 100, 96, 110)]).values["human_review"])

    def test_registered_front_faces_have_no_exception(self):
        for record in overlays.load_sets()["sets"]:
            character = record["id"].split("_")[0]
            base = np.asarray(edge_acceptance.Image.open(overlays.ROOT / f"assets/art/characters/{character}/default/body.webp").convert("RGBA"))
            self.assertEqual(overlays.side_zones(base, record["patch"], overlays.face_mask(record["face"], base.shape[:2]), record["features"].values()), [], character)

    def test_the_official_tool_draws_the_approved_prototype(self):
        """ART-OPT-005 核准的是這些像素。唐心妍與周以辰的立繪不在 main，由畫面驗收核對。"""
        approved = json.loads(edge_acceptance.PROTOTYPE.read_text(encoding="utf-8"))["patches"]
        self.assertEqual({character: set(names) for character, names in approved.items()}, {character: set(overlays.EXPRESSIONS) for character in edge_acceptance.NAMES})
        for character in ("mu", "yuan"):
            person = edge_acceptance.load(character, overlays.ROOT)
            inside = overlays.face_mask(person["points"], person["base"].shape[:2])
            patches = {name: overlays.build_patch(person["base"], person["base"] if name == "neutral" else edge_acceptance.simulate(person, name), person["area"], inside) for name in overlays.EXPRESSIONS}
            self.assertEqual(edge_acceptance.different_from_prototype(character, patches), [], character)
            patches["smile"] = patches["smile"] ^ 1
            self.assertEqual(edge_acceptance.different_from_prototype(character, patches), ["smile"])

    def test_a_finished_set(self):
        good = {"neutral": overlays.build_patch(body(), body(), AREA, face()), "smile": overlays.build_patch(body(), expression(), AREA, face())}
        self.assertEqual(overlays.check_delivered(body(), good, AREA, face(), BOXES), ([], ["smile"]))
        self.assertEqual(overlays.check_delivered(body(), {}, AREA, face()), ([], []))

        # 臉部輪廓包含透明像素時，修補過的顏色不可以被當成美術的改變。
        wide = overlays.face_mask([[55, 60], [130, 60], [130, 170], [55, 170]], body().shape[:2])
        self.assertTrue((body()[..., 3][wide] < overlays.BORDER_ALPHA).any())
        same = {name: overlays.build_patch(body(), body(), AREA, wide) for name in ("neutral", "smile")}
        self.assertEqual(overlays.check_delivered(body(), same, AREA, wide, BOXES), ([], ["smile"]))
        # 畫布的 (56, 100) 是透明的。改掉它的顏色仍然要退件。
        same["smile"][100 - AREA[1], 56 - AREA[0], 0] ^= 64
        self.assertEqual({problem.code for problem in overlays.check_delivered(body(), same, AREA, wide, BOXES)[0]}, {"outside-change"})

        def broken(name, where, value):
            patches = copy.deepcopy(good)
            patches[name][where] = value
            return {problem.code for problem in overlays.check_delivered(body(), patches, AREA, face(), BOXES)[0]}

        self.assertEqual(broken("smile", np.s_[5, 90, 0], 1), {"outside-change"})
        self.assertEqual(broken("neutral", np.s_[60, 60, 0], 1), {"neutral-differs"})
        self.assertEqual(broken("smile", np.s_[60, 60, 3], 9), {"mask"})
        self.assertEqual({problem.code for problem in overlays.check_delivered(body(), {"smile": good["smile"]}, AREA, face(), BOXES)[0]}, {"neutral-missing"})
        self.assertEqual({problem.code for problem in overlays.check_delivered(body(), good | {"grin": good["smile"]}, AREA, face(), BOXES)[0]}, {"unknown-expression"})


class Verdict(unittest.TestCase):
    """畫面驗收太久，不在 CI 執行。以提交的結果確認全部符合，而且每一項判定都真的會失敗。"""

    @classmethod
    def setUpClass(cls):
        cls.report = json.loads(RESULTS.read_text(encoding="utf-8"))
        cls.baseline = edge_acceptance.load_baseline()

    def failures(self, change) -> str:
        report = copy.deepcopy(self.report)
        change(report)
        return "\n".join(edge_acceptance.verdict(report, self.baseline))

    def test_the_recorded_result_passes(self):
        self.assertEqual((self.report["failures"], edge_acceptance.verdict(self.report, self.baseline)), ([], []))
        self.assertEqual(set(self.report["characters"]), set(edge_acceptance.NAMES))
        self.assertEqual(set(self.report["display"]), {f"{character}-{quality}-{view}" for character in edge_acceptance.NAMES for quality in edge_acceptance.qualities(character) for view in edge_acceptance.VIEWS})
        for value in self.report["display"].values():
            self.assertEqual(set(value["new"]), set(overlays.EXPRESSIONS))

    def test_the_compression_of_every_portrait(self):
        """周以辰 V1 在品質 95 未達 40 dB，核准改用 98。ART-OPT-005 的紀錄保留當時不合格的結果。"""
        self.assertEqual({character: value["quality"] for character, value in self.report["characters"].items()}, {"tang": "q95", "mu": "q95", "yuan": "q95", "zhou": "q98"})
        self.assertEqual((self.report["base_failures"], edge_acceptance.base_failures(self.report)), ([], []))
        before = json.loads((overlays.ROOT / "docs/images/art-opt-005/acceptance-results.json").read_text(encoding="utf-8"))
        self.assertLess(before["characters"]["zhou"]["compression"]["psnr"], 40)
        report = copy.deepcopy(self.report)
        report["characters"]["zhou"]["compression"] = before["characters"]["zhou"]["compression"]
        report["characters"]["tang"]["compression"]["alpha"] = 1
        self.assertEqual([line[:3] for line in edge_acceptance.base_failures(report)], ["唐心妍", "周以辰"])

    def test_every_known_anomaly_has_its_own_place(self):
        """2026-12-30 核准：逐藝人、尺寸、色版、位置與品質記錄。沒有任何共用的容許值。"""
        found = {where: value for item in self.report["display"].values() for where, value in edge_acceptance.expand(item["anomalies"]).items()}
        registered = self.baseline["noise"] | self.baseline["added"]
        self.assertGreater(len(found), 0)
        self.assertEqual(registered, found, "基準必須與量測結果逐筆相同，不可灌大，也不可加入不存在的異常")
        self.assertEqual({name: edge_acceptance.expand(places) for name, places in edge_acceptance.propose(self.report).items()}, self.baseline)
        for where in registered:
            character, quality, view, source, expression, area, channel, position, measure = where.split("|")
            self.assertTrue(quality == edge_acceptance.qualities(character)[1] and view in edge_acceptance.VIEWS and channel in edge_acceptance.CHANNELS and expression in overlays.EXPRESSIONS, where)
        where, value = max(found.items(), key=lambda item: abs(item[1]))
        key = "-".join(where.split("|")[:3])
        worse, moved = round(value + (0.001 if value > 0 else -0.001), 3), where.replace(where.split("|")[7], "左99")
        for change in ({where: worse}, {where: -value}, {moved: value}, {where.replace(f"|{where.split('|')[1]}|", "|q90|"): value}):
            with self.subTest(change=change):
                self.assertIn(next(iter(change)), self.failures(lambda report: report["display"][key].update(anomalies=edge_acceptance.compact(change))))
        smaller = {where: round(value * 0.9, 3)}
        self.assertEqual(self.failures(lambda report: report["display"][key].update(anomalies=edge_acceptance.compact(smaller))), "", "變小不算新的異常")
        self.assertEqual(edge_acceptance.expand(edge_acceptance.compact(found)), found, "整理後的內容不變")

    def test_anomalies_added_by_the_overlay_are_kept_apart(self):
        """新方案增加的異常不可當成立繪原有的雜訊。"""
        grown = {where: value for item in self.report["display"].values() for where, value in edge_acceptance.expand(item["grown"]).items()}
        self.assertGreater(len(grown), 0)
        self.assertLessEqual(set(grown), set(self.baseline["added"]))
        self.assertFalse(set(grown) & set(self.baseline["noise"]))
        self.assertGreater(len(edge_acceptance.added_by_overlay(self.report)), 0)
        where, value = next(iter(self.baseline["noise"].items()))
        key = "-".join(where.split("|")[:3])
        self.assertIn("不可當成立繪原有的雜訊", self.failures(lambda report: report["display"][key].update(grown=edge_acceptance.compact({where: value}))))
        self.assertIn(where, self.failures(lambda report: report["display"][key].update(grown=edge_acceptance.compact({where: value * 20}), anomalies=edge_acceptance.compact({where: value * 20}))))

    def test_a_raised_quality_belongs_to_one_portrait(self):
        with self.assertRaises(SystemExit):
            edge_acceptance.check_quality_source("zhou", "0" * 64)
        edge_acceptance.check_quality_source("mu", "0" * 64)
        report = copy.deepcopy(self.report)
        self.assertLess(report["characters"]["zhou"]["default_compression"]["psnr"], 40)
        report["characters"]["zhou"]["default_compression"]["psnr"] = 40.1
        self.assertIn("不可另外調高品質", "".join(edge_acceptance.base_failures(report)))

    def test_the_search_starts_at_the_default_and_stops_at_the_first_pass(self):
        """找品質的工具：預設已達標時只量一次，未達標才往上，最高仍不達標時失敗。"""
        import body_quality
        for scores, expected in (({95: 43.7}, ["0.95"]), ({95: 39.2, 96: 39.6, 97: 39.8, 98: 40.05}, ["0.95", "0.96", "0.97", "0.98"]), ({95: 40.0}, ["0.95"])):
            self.assertEqual(list(body_quality.search(lambda quality: {"psnr": scores[round(quality * 100)], "alpha": 0}, 95)), expected)
        with self.assertRaises(overlays.InvalidSets):
            body_quality.search(lambda quality: {"psnr": 39.9, "alpha": 0}, 95)
        with self.assertRaises(overlays.InvalidSets):
            body_quality.search(lambda quality: {"psnr": 50.0, "alpha": 1}, 95)
        with self.assertRaises(overlays.InvalidSets):
            body_quality.record_of("tang/default", None)

    def test_the_acceptance_never_writes_the_baseline(self):
        before = edge_acceptance.BASELINE.read_bytes()
        with mock.patch.object(sys, "argv", ["edge_acceptance.py", str(overlays.ROOT), "--propose", str(edge_acceptance.BASELINE)]), self.assertRaises(SystemExit):
            edge_acceptance.main()
        self.assertEqual(edge_acceptance.BASELINE.read_bytes(), before)
        source = (support.TOOLS / "experiments/edge_acceptance.py").read_text(encoding="utf-8")
        self.assertNotIn("BASELINE.write", source)

    def test_no_picture_is_worse_than_the_prototype(self):
        """與 ART-OPT-005 相同的品質逐項比較。周以辰改用品質 98，只比較無損的部分。"""
        before = json.loads((overlays.ROOT / "docs/images/art-opt-005/acceptance-results.json").read_text(encoding="utf-8"))["display"]
        shared = set(before) & set(self.report["display"])
        self.assertEqual(len(shared), 35)
        for key in shared:
            for scheme in ("new", "imported_new"):
                for name, values in before[key][scheme].items():
                    for measure, value in values.items():
                        self.assertLessEqual(self.report["display"][key][scheme][name][measure], value, f"{key} {scheme} {name} {measure}")

    def test_the_old_mask_fails_on_the_side_face_only(self):
        for character, value in self.report["characters"].items():
            failed = [name for name, item in value["delivery"].items() if item["old"]]
            self.assertEqual(len(failed), 8 if character == "tang" else 0, character)

    def test_every_measure_is_enforced(self):
        for key, field, value in (("tang-lossless-bust720", "B", 3), ("tang-q95-bust720", "B", 5), ("mu-lossless-small", "edge", 3), ("zhou-q98-full720", "jump", 2.1), ("yuan-lossless-full1440", "offset", 1.9),
                                  ("mu-lossless-bust720", "channel_jump", 2.1), ("mu-lossless-bust720", "channel_offset", 1.9), ("mu-lossless-bust720", "inner_jump", 2.1), ("mu-lossless-bust720", "inner_channel_offset", 1.9), ("tang-q95-bust1440", "inner_jump", 2.1), ("tang-q95-bust1440", "switch", 3), ("tang-q95-bust1440", "switch_edge", 3)):
            with self.subTest(key=key, field=field):
                self.assertIn(key, self.failures(lambda report: report["display"][key]["new"]["tired"].update({field: value})))
        self.assertIn("switch", self.failures(lambda report: report["display"]["tang-q95-full720"]["imported_new"]["happy"].update(switch=3)))
        self.assertIn("fade50", self.failures(lambda report: report["display"]["tang-q95-full720"]["fade"].update(fade50=5)))
        self.assertIn("空的", self.failures(lambda report: report["display"]["tang-q95-full720"].update(measured=[0, 100])))
        self.assertIn("交付檢查", self.failures(lambda report: report["characters"]["tang"]["delivery"]["smile"].update(new=["fringe"])))
        self.assertIn("原型不同", self.failures(lambda report: report["characters"]["mu"].update(prototype_mismatch=["smile"])))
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
        for key in ("zhou-q98-bust720", "zhou-q98-small", "tang-q95-full720"):
            # 舊遮罩在這些畫面有 2.6～3.9 的瑕疵，不可以變成新的上限。各種背景合併的數字沒有例外。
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
