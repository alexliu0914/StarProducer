"""跨造型共用表情的研究工具。只用版本庫內的核准立繪，表情以小幅改變代替，不需要美術分支與 Godot。"""
import dataclasses
import hashlib
import json
import os
import pathlib
import sys
import unittest
from unittest import mock

import support

sys.path.insert(0, str(support.TOOLS / "experiments"))
try:
    import numpy as np
    from PIL import Image
    import delivery_checks
    import outfit_check
    import outfit_measure
    import outfit_study
    import outfit_transfer
    import overlays
except ImportError:
    if os.environ.get("ART_REQUIRE_PILLOW"):
        raise
    raise unittest.SkipTest("未驗證：沒有 Pillow 與 numpy，略過跨造型的研究工具") from None
import outfit_estimate

ROOT = overlays.ROOT


class Checks(unittest.TestCase):
    """兩道比對。以核准的江沐禾與許知遠立繪，換色代表另一套服裝。"""

    @classmethod
    def setUpClass(cls):
        bodies = delivery_checks.registered_bodies(overlays.load_sets())
        cls.people = {}
        for name in ("mu", "yuan"):
            old = delivery_checks.Prepared.load(bodies[f"char_{name}_default_body"])
            # 代表一張已核准的表情：只有嘴與右眼的位置改變顏色，離臉部輪廓有一段距離。
            approved = old.canvas.copy()
            for left, top, right, bottom in old.body.boxes[3:]:
                approved[top:bottom, left:right, :3] = approved[top:bottom, left:right, :3][::-1]
            approved[~old.face] = old.canvas[~old.face]
            cls.people[name] = (old, approved, outfit_study.recoloured(old))

    def test_the_same_head_passes(self):
        for name, (old, approved, new) in self.people.items():
            with self.subTest(name):
                self.assertGreater(int((overlays.difference(old.canvas, new.canvas) > 0).sum()), 10000, "服裝必須真的不同")
                self.assertEqual(outfit_study.head_lock(old, new), 0)
                good = outfit_study.expected(old, approved, new)
                self.assertEqual(outfit_study.provenance(new, good, good), 0)
                self.assertEqual(outfit_study.official(new, good)["decision"], "pass")

    def test_one_pixel_in_every_direction_is_found(self):
        """水平與垂直各偏 1 像素，兩種情形：表情貼錯位置，以及新立繪的頭移動了。"""
        for name, (old, approved, new) in self.people.items():
            good = outfit_study.expected(old, approved, new)
            for shift in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                with self.subTest(name, shift=shift):
                    wrong = overlays.target(new.canvas, outfit_study.moved_to(approved, shift), new.face)
                    self.assertGreater(outfit_study.provenance(new, good, wrong), 5000)
                    self.assertGreater(outfit_study.head_lock(old, new, outfit_study.moved_to(new.canvas, shift)), 5000)

    def test_the_official_check_misses_it_for_mu(self):
        """記錄現行正式檢查的缺口。這一項改變時，要同時更新研究文件的結論。"""
        old, approved, new = self.people["mu"]
        for shift in ((1, 0), (0, 1)):
            wrong = overlays.target(new.canvas, outfit_study.moved_to(approved, shift), new.face)
            self.assertEqual(outfit_study.official(new, wrong)["decision"], "pass", shift)

    def test_small_differences_are_never_excused(self):
        old, _, new = self.people["yuan"]
        rows, columns = np.nonzero(new.face)
        one = new.canvas.copy()
        one[rows[len(rows) // 2], columns[len(rows) // 2], 0] ^= 1
        self.assertEqual(outfit_study.head_lock(old, new, one), 1, "一個像素差 1 階也算")
        far = new.canvas.copy()
        far[rows.max() + 60:, :, :3] = 0
        self.assertEqual(outfit_study.head_lock(old, new, far), 0, "服裝不同不算")

    def test_the_locked_zone_is_a_true_distance(self):
        face = np.zeros((60, 60), bool)
        face[30, 30] = True
        zone = outfit_study.lock_zone(face, 8)
        self.assertTrue(zone[30, 38] and zone[22, 30] and zone[35, 35])
        self.assertFalse(zone[30, 39] or zone[37, 37], "斜角不可超過 8 像素")


class Delivery(support.FolderCase):
    """給美術端下一張圖使用的檢查。"""

    def setUp(self):
        super().setUp()
        self.body = delivery_checks.registered_bodies(overlays.load_sets())["char_yuan_default_body"]
        self.reference = np.asarray(Image.open(self.body.reference).convert("RGBA"))

    def outfit(self, shift=(-73, 0)):
        pixels = outfit_check.shifted(self.reference, shift).copy()
        pixels[300:, :, :3] = pixels[300:, :, :3][..., [2, 0, 1]]
        return pixels

    def test_whole_pixel_moves_are_allowed_and_reported(self):
        for shift in ((0, 0), (-73, 0), (40, 6)):
            self.assertEqual(outfit_check.compare(self.body, self.outfit(shift)), {"shift": shift, "locked": 0, "locked_area": mock.ANY, "head": 0, "head_max": 0.0})

    def test_a_changed_face_is_refused(self):
        brighter = self.outfit()
        brighter[..., :3] = np.minimum(brighter[..., :3].astype(int) + 1, 255)
        self.assertIsNone(outfit_check.compare(self.body, brighter)["shift"], "亮 1 階就不是同一張臉")
        brow = self.outfit()
        brow[112, 447] = (200, 150, 130, 255)
        self.assertEqual(outfit_check.compare(self.body, brow)["locked"], 1)
        hair = self.outfit()
        hair[40, 430] = (0, 255, 0, 255)
        found = outfit_check.compare(self.body, hair)
        self.assertEqual((found["locked"], found["head"]), (0, 1), "頭髮另外列出，由人確認")

    def test_a_redrawn_head_gets_an_estimate(self):
        half = Image.fromarray(self.outfit()).transform(delivery_checks.SIZE, Image.AFFINE, (1, 0, 0.5, 0, 1, 0), Image.BICUBIC)
        found = outfit_check.compare(self.body, np.asarray(half))
        self.assertIsNone(found["shift"])
        self.assertAlmostEqual(found["estimate"]["dx"], -73.5, delta=0.15)
        self.assertAlmostEqual(found["estimate"]["scale"], 1, delta=0.003)

    def test_the_wrong_file_is_refused(self):
        for name, image in (("size.png", Image.new("RGBA", (800, 1200))), ("mode.png", Image.new("RGB", (1024, 1536)))):
            path = self.folder / name
            image.save(path)
            with self.assertRaises(SystemExit):
                outfit_check.load(path)

    def test_the_template_is_the_approved_head(self):
        """版本庫裡的模板必須由核准的立繪產生，而且直接通過檢查。"""
        folder = ROOT / "docs/images/art-opt-009"
        outfit_check.template(self.folder)
        for name in ("yuan-growth3-head.png", "yuan-growth3-lock-mask.png"):
            self.assertTrue(np.array_equal(np.asarray(Image.open(folder / name)), np.asarray(Image.open(self.folder / name))), name)
        found = outfit_check.compare(self.body, np.asarray(Image.open(folder / "yuan-growth3-head.png")))
        self.assertEqual((found["shift"], found["locked"], found["head"]), (outfit_study.SHIFT, 0, 0))


class Transfer(unittest.TestCase):
    def test_the_changed_area_does_not_depend_on_the_direction(self):
        """變亮與變暗同樣多，轉移的範圍必須相同。uint8 直接相減時，暗 1 階會變成 255，由 255 變 0 會變成 1。"""
        face = np.ones((40, 40), bool)
        for before, after, moved in ((150, 149, False), (149, 150, False), (255, 0, True), (0, 255, True), (150, 140, True), (140, 150, True)):
            neutral = np.full((40, 40, 3), before, np.uint8)
            approved = neutral.copy()
            approved[18:22, 18:22] = after
            with self.subTest(before=before, after=after):
                self.assertEqual(int(outfit_transfer.changed_area(neutral, approved, face).sum()), 100 if moved else 0)


class Measuring(unittest.TestCase):
    def test_known_differences_are_recovered(self):
        """造型稿大小的圖，已知答案的誤差必須遠小於量到的差異。"""
        found = outfit_measure.self_test(outfit_measure.Head(), ((0.53, 1.5, -0.7, 0.2),))
        self.assertLess(found["angle"], 0.2)
        self.assertLess(found["scale_percent"], 0.5)
        self.assertLess(found["position_px"], 0.2)
        self.assertLess(found["feature_px"], 0.3)


class Evidence(unittest.TestCase):
    def test_only_approved_pictures(self):
        for character, (batch, expression) in outfit_study.APPROVED.items():
            record = json.loads((ROOT / f"docs/images/{batch}/reviews.json").read_text(encoding="utf-8"))["items"][f"characters/{character}/default/{expression}.png"]
            self.assertEqual(record["status"], "APPROVED")

    def test_the_rules_are_not_changed(self):
        """研究不可改動既有的 806 個基準，也不可寫入任何門檻。"""
        content = (ROOT / "tools/art/noise_baseline.json").read_bytes().replace(b"\r\n", b"\n")
        self.assertEqual(hashlib.sha256(content).hexdigest(), "9f9325bc45c037ac95bc79a08651ff3b195d55165ef3c4d22f536b840d4bcea7")
        for path in sorted((support.TOOLS / "experiments").glob("outfit_*.py")):
            self.assertNotRegex(path.read_text(encoding="utf-8"), r"LIMITS\[[^]]+\] *=|BASELINE|noise_baseline", path.name)

    def test_the_estimates(self):
        launch = {plan: outfit_estimate.estimate(plan, 4) for plan in outfit_estimate.PLANS}
        self.assertEqual([launch[plan]["pictures"] for plan in "ABCD"], [108, 44, 44, 44])
        self.assertEqual([launch[plan]["patches"] for plan in "ABCD"], [108, 36, 108, 108])
        self.assertEqual((launch["D"]["drawn"], launch["D"]["derived"]), (32, 64))
        for plan in outfit_estimate.PLANS:
            small, large = outfit_estimate.estimate(plan, 4), outfit_estimate.estimate(plan, 12)
            self.assertEqual(large["pictures"], 3 * small["pictures"])


if __name__ == "__main__":
    unittest.main()
