"""江沐禾的固定髮絲。只用版本庫內的核准立繪，不需要美術分支與 Godot。"""
import copy
import hashlib
import json
import os
import unittest

import support

try:
    import numpy as np
    from PIL import Image, ImageFilter
    import accept_delivery
    import delivery_checks as checks
    import fixed_features
    import overlays
except ImportError:
    if os.environ.get("ART_REQUIRE_PILLOW"):
        raise
    raise unittest.SkipTest("未驗證：沒有 Pillow 與 numpy，略過固定髮絲") from None

DOCS = overlays.ROOT / "docs/images"


class FixedHair(support.FolderCase):
    @classmethod
    def setUpClass(cls):
        cls.fixed = fixed_features.load()["mu/default"]
        cls.body = checks.registered_bodies(overlays.load_sets())["char_mu_default_body"]
        cls.prepared = checks.Prepared.load(cls.body)
        cls.reference = cls.fixed.reference
        # 正確的表情：只有嘴與兩隻眼睛的中央改變。
        cls.good = cls.reference.copy()
        dx, dy = cls.body.offset
        for left, top, right, bottom in cls.body.boxes[2:]:
            box = np.s_[top - dy + 4:bottom - dy - 4, left - dx + 8:right - dx - 8]
            cls.good[box][..., :3] = cls.good[box][..., :3][::-1]
        cls.good[cls.fixed.fixed] = cls.reference[cls.fixed.fixed]

    def check(self, pixels, name="smile", sha="0" * 64):
        item = checks.Item(f"characters/mu/default/{name}.png", "mu/default", name, sha256=sha)
        fixed_features.check(item, checks.on_canvas(pixels, self.prepared), self.prepared.canvas, self.fixed)
        return item

    def with_hair(self, pixels, where=None):
        """只把固定區換成 pixels 的內容，其餘是正確的表情。"""
        wrong, where = self.good.copy(), self.fixed.fixed if where is None else where
        wrong[where, :3] = pixels[where, :3]
        return wrong


class Regions(FixedHair):
    def test_the_regions_cover_the_face_once(self):
        total = self.fixed.fixed.astype(int) + self.fixed.transition + self.fixed.editable
        self.assertTrue(np.array_equal(total, self.fixed.face.astype(int)))
        self.assertEqual([int(getattr(self.fixed, name).sum()) for name in ("fixed", "transition", "editable")], [972, 544, 9258])

    def test_brows_and_eyes_are_never_cut(self):
        """眉毛在允許的幅度內上下移動，任何一個像素都不會落在固定區。"""
        self.assertFalse((self.fixed.fixed & self.fixed.avoid).any())
        record = json.loads(fixed_features.DATA.read_text(encoding="utf-8"))["bodies"]["mu/default"]
        moves = {part["label"]: (part["up"], part["down"]) for part in record["avoid"]}
        self.assertEqual((moves["左眉"][0], moves["右眉"][0]), (0, 4), "抬高上限是 2026-12-30 核准的數值")
        # 眉毛的深色像素真的在描出的範圍內，不是範圍畫錯了才沒有重疊。
        light = self.reference[..., :3].astype(float) @ (0.299, 0.587, 0.114)
        for part, box in (("右眉", np.s_[94:101, 508:521]), ("左眉", np.s_[103:107, 463:477])):
            area = fixed_features.polygon(next(item["area"] for item in record["avoid"] if item["label"] == part), (1024, 1536))
            dark = np.zeros(area.shape, bool)
            dark[box] = light[box] < 125
            self.assertGreater(int(dark.sum()), 30)
            self.assertGreater((dark & area).sum() / dark.sum(), 0.95, part)

    def test_a_brow_outline_over_the_hair_makes_room(self):
        data = json.loads(fixed_features.DATA.read_text(encoding="utf-8"))
        data["bodies"]["mu/default"]["avoid"][0]["up"] = 8
        higher = fixed_features.load(self.write("fixed.json", json.dumps(data)))["mu/default"]
        self.assertLess(int(higher.fixed.sum()), int(self.fixed.fixed.sum()))
        self.assertFalse((higher.fixed & higher.avoid).any())

    def test_the_published_files_come_from_the_tool(self):
        fixed_features.write("mu/default", self.folder)
        for path in sorted(self.folder.glob("*.png")):
            self.assertTrue(np.array_equal(np.asarray(Image.open(path)), np.asarray(Image.open(DOCS / "fixed-hair" / path.name))), path.name)
        fixed_features.write("mu/default", self.folder, "mu/growth3")
        for path in sorted(self.folder.glob("mu-growth3-*.png")):
            self.assertTrue(np.array_equal(np.asarray(Image.open(path)), np.asarray(Image.open(DOCS / "p14k" / path.name))), path.name)
        moved = np.asarray(Image.open(self.folder / "mu-growth3-fixed-mask.png")) > 0
        self.assertTrue(np.array_equal(moved[:, 44:], self.fixed.fixed[:, :-44]), "同一個頭，只平移 44 像素")
        with self.assertRaises(checks.InvalidBatch):
            fixed_features.write("mu/default", self.folder, "yuan/growth3")
        layer = np.asarray(Image.open(self.folder / "mu-default-fixed-hair.png"))
        self.assertTrue(np.array_equal(layer[..., 3] > 0, self.fixed.fixed))
        self.assertTrue(np.array_equal(layer[self.fixed.fixed], self.reference[self.fixed.fixed]))


class Checks(FixedHair):
    def test_a_correct_expression_passes(self):
        item = self.check(self.good)
        self.assertEqual((item.decision, item.values["fixed_features"]["changed"], item.notes), ("pass", 0, []))
        self.assertGreater(int((self.good != self.reference).any(axis=-1).sum()), 300)

    def test_erased_hair_is_refused(self):
        """p14h 的情形：眉毛下方的細髮絲換成皮膚。"""
        skin = np.broadcast_to(np.append(np.median(self.reference[100:104, 510:520, :3].reshape(-1, 3), axis=0), 255).astype(np.uint8), self.reference.shape)
        for key, (_, area) in self.fixed.parts.items():
            with self.subTest(key):
                item = self.check(self.with_hair(skin, area))
                self.assertEqual((item.decision, list(item.values["fixed_features"]["parts"])), ("reject", [key]))

    def test_moved_hair_is_refused(self):
        for step in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            with self.subTest(step):
                item = self.check(self.with_hair(np.roll(self.reference, (step[1], step[0]), axis=(0, 1))))
                self.assertEqual(item.decision, "reject")
                self.assertGreater(item.values["fixed_features"]["changed"], 0.9 * 972)

    def test_redrawn_hair_is_refused(self):
        """看起來很像，但是重新畫過、模糊過或調過色的髮絲。"""
        image = Image.fromarray(self.reference)
        small = image.resize((512, 768), Image.Resampling.LANCZOS).resize(image.size, Image.Resampling.LANCZOS)
        brighter = self.reference.astype(int) + 1
        for label, pixels in {"縮小再放大": np.asarray(small), "輕微模糊": np.asarray(image.filter(ImageFilter.GaussianBlur(0.4))), "亮 1 階": brighter.clip(0, 255).astype(np.uint8)}.items():
            with self.subTest(label):
                item = self.check(self.with_hair(pixels))
                self.assertEqual(item.decision, "reject")
                self.assertGreater(item.values["fixed_features"]["changed"], 500)

    def test_one_pixel_is_enough(self):
        rows, columns = np.nonzero(self.fixed.fixed)
        wrong = self.good.copy()
        wrong[rows[300], columns[300], 1] ^= 1
        self.assertEqual(self.check(wrong).values["fixed_features"]["changed"], 1)

    def test_the_rest_of_the_face_may_change(self):
        for area in (self.fixed.transition, self.fixed.editable):
            pixels = self.good.copy()
            pixels[area, :3] = 255 - pixels[area, :3]
            self.assertEqual(self.check(pixels).decision, "pass")

    def test_earlier_approvals_hold_for_their_own_files_only(self):
        erased = self.with_hair(np.zeros_like(self.reference))
        for name, sha in self.fixed.accepted.items():
            self.assertEqual(self.check(erased, name, sha).decision, "pass", name)
        self.assertEqual(self.check(erased, "happy", self.fixed.accepted["tired"]).decision, "reject", "別張圖的校驗碼")
        self.assertEqual(self.check(erased, "happy", "0" * 64).decision, "reject", "重新存檔或修改過的圖")


class Flow(FixedHair):
    def accept(self, pixels, reviews=None):
        batch = self.folder / "batch"
        path = batch / "characters/mu/default/smile.png"
        path.parent.mkdir(parents=True, exist_ok=True)
        Image.fromarray(pixels).save(path, compress_level=1)
        (batch / "SHA256SUMS").write_text(f"{hashlib.sha256(path.read_bytes()).hexdigest()}  characters/mu/default/smile.png\n", encoding="utf-8")
        (batch / "delivery.json").write_text('{"simulated": false}', encoding="utf-8")
        return next(item for item in accept_delivery.run(batch, self.folder / "output", reviews=reviews, workers=1)["items"] if item["name"] == "smile")

    def test_the_formal_tool_refuses_it_and_keeps_no_overlay(self):
        good = self.accept(self.good)
        self.assertEqual((good["decision"], good["state"]), ("pass", "pending"))
        bad = self.accept(self.with_hair(np.roll(self.reference, 1, axis=1)))
        self.assertEqual((bad["decision"], [note["code"] for note in bad["notes"] if note["level"] == "reject"]), ("reject", ["fixed-hair"]))
        self.assertFalse((self.folder / "output/overlays/mu/default").exists())
        self.assertNotEqual(good["context"], self.body.context(), "範圍改變時，先前的審核要失效")

    def test_the_check_uses_the_picture_after_alignment(self):
        """整張平移整數像素，對齊後髮絲仍是原本的像素，由人確認。平移半個像素就要重新取樣，不再相同。"""
        whole = self.accept(np.roll(self.good, 6, axis=1))
        self.assertEqual((whole["decision"], whole["values"]["aligned"], whole["values"]["fixed_features"]["changed"]), ("review", True, 0))
        half = ((self.good.astype(int) + np.roll(self.good, 1, axis=1) + 1) // 2).astype(np.uint8)
        item = self.accept(half)
        self.assertEqual(item["decision"], "reject")
        self.assertFalse((self.folder / "output/overlays/mu/default").exists())

    def test_the_approved_files_match_their_reviews(self):
        batches = {"surprised": "p14c", "happy": "p14j", "confident": "p14j", "disappointed": "p14j", "tired": "p14j"}
        self.assertEqual(set(batches), set(self.fixed.accepted))
        for name, batch in batches.items():
            review = json.loads((DOCS / batch / "reviews.json").read_text(encoding="utf-8"))["items"][f"characters/mu/default/{name}.png"]
            self.assertEqual((review["sha256"], review["status"]), (self.fixed.accepted[name], "APPROVED"))


class Registration(support.FolderCase):
    def test_wrong_registrations_are_refused(self):
        good = json.loads(fixed_features.DATA.read_text(encoding="utf-8"))

        def change(edit):
            data = copy.deepcopy(good)
            edit(data["bodies"]["mu/default"])
            return data
        cases = {"換了立繪": lambda record: record.update(sha256="0" * 64), "還沒有實作的種類": lambda record: record["features"][0].update(kind="freckle"),
                 "重複的名稱": lambda record: record["features"][1].update(id="A"), "整塊在輪廓以外": lambda record: record["features"][0].update(area=[[10, 10], [20, 10], [20, 20]]),
                 "整塊在眉毛上": lambda record: record["features"][0].update(area=[[510, 97], [515, 97], [515, 99], [510, 99]])}
        for label, edit in cases.items():
            with self.subTest(label), self.assertRaises(checks.InvalidBatch):
                fixed_features.load(self.write("fixed.json", json.dumps(change(edit))))

    def test_only_registered_outfits_are_checked(self):
        self.assertEqual(list(fixed_features.load()), ["mu/default"], "其他藝人要各自描繪與核准")


if __name__ == "__main__":
    unittest.main()
