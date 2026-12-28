"""表情覆蓋圖的設定、檢查、合成與產生工具。需要 Pillow 與 numpy，缺少時的處理與 test_compare_image_quality.py 相同。"""
import contextlib
import copy
import hashlib
import io
import json
import os
import sys
import unittest
from unittest import mock

import support

sys.path.insert(0, str(support.TOOLS / "experiments"))
try:
    import numpy as np
    from PIL import Image

    import build_overlays
    import overlay_acceptance
    import overlays
except ImportError:
    if os.environ.get("ART_REQUIRE_PILLOW"):
        raise
    raise unittest.SkipTest("未驗證：沒有 Pillow 與 numpy，略過覆蓋圖的測試")

SIZE = 224
AREA = [48, 48, 128, 128]
FACE = np.s_[90:130, 90:130]


def body() -> np.ndarray:
    """有紋理的圓形人物，外緣半透明。下半部是衣服。"""
    y, x = np.mgrid[:SIZE, :SIZE]
    pixels = np.stack([90 + x % 64, 70 + y % 64, 60 + (x * 7 + y * 3) % 64], axis=-1).astype(np.uint8)
    pixels[185:] = (40, 60, 120)
    alpha = np.clip((106 - np.hypot(x - 112, y - 112)) * 40, 0, 255).astype(np.uint8)
    return np.dstack([pixels, alpha])


def expression(levels: int = 60) -> np.ndarray:
    image = body()
    image[FACE][..., :3] = image[FACE][..., :3] + levels
    return image


def codes(check) -> set[str]:
    return {problem.code for problem in check.problems}


class Settings(support.FolderCase):
    def test_the_project_defines_nine_expressions(self):
        data = overlays.load_sets()
        self.assertEqual([record["id"] for record in data["expressions"]],
                         ["neutral", "smile", "happy", "confident", "determined", "tired", "disappointed", "troubled", "surprised"])
        fallbacks = {record["id"]: record["fallback"] for record in data["expressions"]}
        self.assertEqual({fallbacks[name] for name in overlays.EXPRESSIONS[1:]}, {"neutral"}, "各表情互不替代，直接回到普通")

    def test_invalid_settings_are_rejected(self):
        good = json.loads(overlays.SETS.read_text(encoding="utf-8"))
        mu = "char_mu_default_body"

        def broken(change):
            data = copy.deepcopy(good)
            change(data)
            return json.dumps(data)

        cases = {
            "不是 JSON": "{", "少一種表情": broken(lambda d: d["expressions"].pop()), "順序不同": broken(lambda d: d["expressions"].reverse()),
            "回退繞圈": broken(lambda d: (d["expressions"][1].update(fallback="happy"), d["expressions"][2].update(fallback="smile"))),
            "回退到不存在的表情": broken(lambda d: d["expressions"][1].update(fallback="crying")), "普通也有回退": broken(lambda d: d["expressions"][0].update(fallback="smile")),
            "沒有對齊格線": broken(lambda d: d["sets"][0].update(patch=[529, 160, 192, 192])), "超出畫布": broken(lambda d: d["sets"][0].update(patch=[1040, 160, 192, 192])),
            "沒有包含臉部": broken(lambda d: d["sets"][0].update(patch=[528, 192, 192, 96])), "不在清單的服裝": broken(lambda d: d["sets"][0]["bodies"].update(nobody={"reference": "", "foot": [0, 0]})),
            "同一套服裝屬於兩組": broken(lambda d: d["sets"][1]["bodies"].update({mu: d["sets"][0]["bodies"][mu]})),
            "未定義的覆蓋圖": broken(lambda d: d["sets"][0].update(patches=["crying"])), "同時是覆蓋圖與整張": broken(lambda d: d["sets"][0].update(patches=["tired"], full={mu: ["tired"]})),
            "整張立繪給了別組的服裝": broken(lambda d: d["sets"][0].update(full={"char_yuan_default_body": ["tired"]})), "未知欄位": broken(lambda d: d["sets"][0].update(note="")),
            "組別重複": broken(lambda d: d["sets"][1].update(id="mu_default")), "沒有服裝": broken(lambda d: d["sets"][0].update(bodies={})),
        }
        for label, text in cases.items():
            with self.subTest(label), self.assertRaises(overlays.InvalidSets):
                overlays.load_sets(self.write("設定 檔.json", text))

    def test_references_rebuild_the_official_figures(self):
        """座標與去背若與正式素材不同，覆蓋圖就會錯位。"""
        for record in overlays.load_sets()["sets"]:
            for name, source in record["bodies"].items():
                character = name.split("_")[1]
                with Image.open(overlays.ROOT / source["reference"]) as image:
                    rebuilt = overlays.to_canvas(image, source["foot"])
                official = np.asarray(Image.open(overlays.ROOT / f"assets/art/characters/{character}/default/body.webp").convert("RGBA"))
                self.assertTrue((rebuilt[..., 3] == official[..., 3]).all() and (rebuilt[..., :3][official[..., 3] > 0] == official[..., :3][official[..., 3] > 0]).all(), name)


class Checks(unittest.TestCase):
    def check(self, full):
        return overlays.check_expression(body(), full, AREA)

    def test_a_clean_expression_passes(self):
        check = self.check(expression())
        self.assertEqual((check.problems, check.values["changed_pixels"]), ([], 1600))
        self.assertEqual(self.check(body()).problems, [])

    def test_the_changed_area_is_found(self):
        left, top, width, height = self.check(expression()).values["changed_area"]
        self.assertTrue(left <= 80 and top <= 80 and left + width >= 140 and top + height >= 140, "包含羽化")
        self.assertEqual([value % 16 for value in (left, top, width, height)], [0] * 4)
        two = expression()
        two[70:74, 150:154, :3] += 60
        self.assertGreater(self.check(two).values["changed_area"][2], width, "兩處改變取聯集")
        self.assertIsNone(self.check(body()).values["changed_area"])
        faint = body()
        faint[FACE][..., :3] += 5
        self.assertIsNone(self.check(faint).values["changed_area"], "低於門檻的雜訊不算")

    def test_outline_changes_are_never_a_patch(self):
        thicker, thinner = expression(), expression()
        thicker[..., 3] = np.maximum(thicker[..., 3], np.roll(thicker[..., 3], 2, 1))
        thinner[..., 3] = np.minimum(thinner[..., 3], np.roll(thinner[..., 3], 2, 1))
        lowered = np.roll(expression(), 6, axis=0)
        for label, full in {"變粗": thicker, "變細": thinner, "低頭": lowered}.items():
            with self.subTest(label):
                check = self.check(full)
                self.assertIn("silhouette", codes(check))
                self.assertEqual(build_overlays.outcome(check), "full-figure")

    def test_changes_outside_the_face_are_reported_and_rejected(self):
        clothes = expression()
        clothes[186:200, 100:120, :3] = (200, 20, 20)
        check = self.check(clothes)
        self.assertEqual((codes(check), check.values["outside_pixels"]), ({"outside-change"}, 280))
        left, top, width, height = check.values["outside_area"]
        self.assertTrue(left <= 100 and top <= 186 and left + width >= 120 and top + height >= 200)
        faint = expression()
        faint[186:200, 100:120, :3] += 5
        self.assertGreater(self.check(faint).values["outside_mean"], 0, "低於門檻的差異仍要列出")

    def test_features_must_be_fully_covered(self):
        near_edge = body()
        near_edge[100:120, 50:60, :3] += 60
        self.assertIn("show-through", codes(self.check(near_edge)))

    def test_colour_drift_in_the_feather(self):
        for levels, allowed in ((1, True), (2, False), (4, False), (8, False)):
            full = expression()
            region = overlays.region(AREA)
            full[region][..., :3] = full[region][..., :3] + levels
            with self.subTest(levels):
                self.assertEqual("ring-colour" not in codes(self.check(full)), allowed)

    def test_wrong_size(self):
        self.assertEqual(codes(self.check(np.zeros((10, 10, 4), np.uint8))), {"size"})

    def test_distance_between_features_and_feather(self):
        weight = np.zeros((60, 60), np.uint8)
        weight[10:50, 10:50] = 255
        changed = np.zeros((60, 60), bool)
        changed[30, 15] = True
        self.assertEqual(overlays.clearance(changed, weight), 6)
        self.assertEqual(overlays.clearance(np.zeros((60, 60), bool), weight), 16)


class Composition(unittest.TestCase):
    def test_rebuilds_the_expression_without_touching_the_rest(self):
        base, full = body(), expression()
        result = overlays.compose(base, overlays.build_patch(base, full, AREA), AREA)
        self.assertLessEqual(overlays.difference(result, full).max(), 1)
        self.assertTrue((result[..., 3] == base[..., 3]).all())
        outside = np.ones(base.shape[:2], bool)
        outside[overlays.region(AREA)] = False
        self.assertTrue((result[outside] == base[outside]).all())

    def test_the_soft_outline_is_never_covered(self):
        """半透明的髮絲疊兩次會變粗，因此遮罩要離輪廓至少 4 像素。"""
        alpha = np.full((96, 96), 255, np.uint8)
        alpha[:, 60:] = 0
        hard, soft = overlays.patch_masks(alpha)
        self.assertTrue((hard[:, 56:] == 0).all() and (soft[:, 56:] == 0).all())
        self.assertTrue((hard[40, 20:55] == 255).all() and soft[40, 40] == 255)

    def test_a_transparent_overlay_lets_the_old_face_through(self):
        """反例：只畫五官而周圍透明。正確的覆蓋圖誤差在 1 階內，這種會很大。"""
        base, full = body(), expression(20)
        ghost = overlay_acceptance.ghost_patch(base, full, AREA)
        self.assertGreater(overlays.difference(overlays.compose(base, ghost, AREA), full).max(), 4)

    def test_a_shifted_overlay_is_visible(self):
        base, full = body(), expression()
        patch = overlays.build_patch(base, full, AREA)
        self.assertGreater(overlays.difference(overlays.compose(base, patch, [AREA[0] + 1, *AREA[1:]]), full).max(), 20)

    def test_edges(self):
        """邊界的量法：硬邊會跳動，羽化的色差只有偏移，壓縮雜訊兩者都很小。"""
        calm = np.ones((160, 160), bool)
        mask = np.zeros((160, 160))
        mask[16:144, 16:144] = 1
        soft = np.zeros((160, 160))
        soft[16:144, 16:144] = overlays.feather_mask((128, 128)) / 255
        noise = np.where(np.add(*np.mgrid[:160, :160]) % 2, 4, -4)
        scores = {name: overlay_acceptance.edge_scores(np.repeat(plane[..., None], 3, axis=-1), calm, 1.0)
                  for name, plane in {"none": mask * 0, "hard": mask * 6, "soft": soft * 6, "noise": noise * mask}.items()}
        limits = overlay_acceptance.DISPLAY_LIMITS
        self.assertEqual(scores["none"], (0.0, 0.0))
        self.assertGreater(scores["hard"][0], limits["edge_jump"])
        self.assertTrue(scores["soft"][0] < limits["edge_jump"] and scores["soft"][1] > limits["edge_offset"])
        self.assertTrue(scores["noise"][0] < limits["edge_jump"] and scores["noise"][1] < limits["edge_offset"])


class Sharing(unittest.TestCase):
    def test_only_outfits_with_the_same_head_may_share(self):
        other = body()
        other[186:, :, :3] = (200, 30, 30)
        self.assertEqual(overlays.check_sharing(body(), other, AREA).problems, [], "只有衣服不同")
        headset = other.copy()
        headset[120:126, 60:110, :3] = 10
        self.assertEqual(codes(overlays.check_sharing(body(), headset, AREA)), {"face-differs"})
        updo = other.copy()
        updo[48:60, :, 3] = 0
        self.assertIn("silhouette", codes(overlays.check_sharing(body(), updo, AREA)))


class Tool(support.FolderCase):
    """以小圖代替正式立繪，只替換讀圖的步驟。"""

    def setUp(self):
        super().setUp()
        self.source, self.output = self.folder / "交付 圖", self.folder / "輸出 結果"
        self.source.mkdir()
        for name, image in {"reference": body(), "other": self.clothes()}.items():
            Image.fromarray(image).save(self.folder / f"{name}.png")
        self.record = {"id": "test", "patch": AREA, "patches": [], "full": {},
                       "bodies": {"first": {"reference": str(self.folder / "reference.png"), "foot": [0, 0]}, "second": {"reference": str(self.folder / "other.png"), "foot": [0, 0]}}}
        patcher = mock.patch.object(overlays, "to_canvas", lambda image, foot: np.asarray(image))
        patcher.start()
        self.addCleanup(patcher.stop)

    def clothes(self):
        other = body()
        other[186:, :, :3] = (200, 30, 30)
        return other

    def deliver(self, **images):
        for name, image in images.items():
            Image.fromarray(image).save(self.source / f"{name}.png")

    def test_builds_patches_and_reports_the_rest(self):
        bad = expression()
        bad[190:200, 100:120, :3] = 255
        self.deliver(smile=expression(), happy=bad, tired=np.roll(expression(), 5, 0), confident=np.zeros((9, 9, 4), np.uint8))
        self.write("交付 圖/troubled.png", support.png()[:-20])
        self.write("交付 圖/laugh.png", support.png())
        before = {path: hashlib.sha256(path.read_bytes()).digest() for path in self.source.iterdir()}
        report = build_overlays.build(self.record, "first", self.source, self.output)
        self.assertEqual({name: item["outcome"] for name, item in report["expressions"].items()}, {
            "neutral": "patch", "smile": "patch", "happy": "rejected", "confident": "rejected", "determined": "missing", "tired": "full-figure",
            "disappointed": "missing", "troubled": "rejected", "surprised": "missing"})
        self.assertEqual(sorted(path.name for path in self.output.glob("*.webp")), ["patch_neutral.webp", "patch_smile.webp"])
        self.assertEqual((report["unknown_files"], report["sharing"]["second"]["usable"]), (["laugh.png"], True))
        self.assertEqual(before, {path: hashlib.sha256(path.read_bytes()).digest() for path in self.source.iterdir()}, "原圖沒有改變")
        patch = np.asarray(Image.open(self.output / "patch_smile.webp"))
        self.assertLessEqual(overlays.difference(overlays.compose(body(), patch, AREA), expression()).max(), 1)

    def test_a_rejected_redelivery_removes_the_old_patch(self):
        self.deliver(smile=expression())
        build_overlays.build(self.record, "first", self.source, self.output)
        self.deliver(smile=np.roll(expression(), 5, 0))
        build_overlays.build(self.record, "first", self.source, self.output)
        self.assertFalse((self.output / "patch_smile.webp").exists())

    def test_never_writes_next_to_the_originals(self):
        link = self.folder / "link"
        (self.folder / "assets").mkdir()
        try:
            link.symlink_to(self.folder / "assets", target_is_directory=True)
        except OSError:
            link = self.folder / "assets"
        for output in (self.source, self.source / "out", self.folder, self.folder / "art_sources" / "x", self.folder / "ASSETS" / "x", link / "x"):
            with self.subTest(str(output)), self.assertRaises(overlays.InvalidSets):
                build_overlays.build(self.record, "first", self.source, output)

    def test_exit_codes(self):
        self.deliver(smile=expression())
        arguments = ["test", "--source", str(self.source), "--output", str(self.output)]
        with mock.patch.object(overlays, "load_sets", lambda: {"sets": [self.record]}), contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
            self.assertEqual(build_overlays.main(arguments), 0)
            self.deliver(happy=np.roll(expression(), 5, 0))
            self.assertEqual(build_overlays.main(arguments), 1)
            self.assertEqual(build_overlays.main(["nothing", *arguments[1:]]), 2)
            self.assertEqual(build_overlays.main([*arguments, "--body", "nobody"]), 2)


if __name__ == "__main__":
    unittest.main()
