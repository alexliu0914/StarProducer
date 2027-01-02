"""固定頭部的兩道正式比對。以版本庫內的許知遠立繪換色代替新造型，經過正式驗收的完整流程，不需要美術分支與 Godot。"""
import copy
import dataclasses
import hashlib
import json
import os
import unittest

import support

try:
    import numpy as np
    from PIL import Image
    import accept_delivery
    import delivery_checks as checks
    import head_template
    import overlays
    import shared_heads
except ImportError:
    if os.environ.get("ART_REQUIRE_PILLOW"):
        raise
    raise unittest.SkipTest("未驗證：沒有 Pillow 與 numpy，略過固定頭部的比對") from None

OUTFIT, FOLDER = "yuan/growth3", "characters/yuan/growth3"
STEPS = {"右": (1, 0), "左": (-1, 0), "下": (0, 1), "上": (0, -1)}


class SharedHead(support.FolderCase):
    @classmethod
    def setUpClass(cls):
        cls.head = head_template.load("yuan")
        cls.body = checks.registered_bodies(overlays.load_sets())["char_yuan_default_body"]
        cls.default = cls.head.reference
        # 代表已核准的表情：只有嘴與右眼改變。
        cls.approved = cls.default.copy()
        dx, dy = cls.body.offset
        cls.boxes = [(a - dx, b - dy, c - dx, d - dy) for a, b, c, d in cls.body.boxes]
        for left, top, right, bottom in cls.boxes[3:]:
            cls.approved[top:bottom, left:right, :3] = cls.approved[top:bottom, left:right, :3][::-1]
        cls.approved[~cls.head.face] = cls.default[~cls.head.face]
        cls.outfit = cls.default.copy()
        cls.outfit[cls.head.garment, :3] = cls.outfit[cls.head.garment, :3][:, [2, 0, 1]] ^ 3
        cls.good = shared_heads.expected(cls.outfit, cls.approved, cls.head, (0, 0))

    def setUp(self):
        super().setUp()
        self.archive = self.folder / "archive"
        self.record = {"shift": (0, 0), "expressions": {"determined": {"batch": "p14g", "sha256": self.save(self.archive / "p14g/characters/yuan/default/determined.png", self.approved)}}}

    def save(self, path, pixels):
        path.parent.mkdir(parents=True, exist_ok=True)
        Image.fromarray(pixels).save(path, compress_level=1)
        return hashlib.sha256(path.read_bytes()).hexdigest()

    def accept(self, expression=None, base=None, *, delivered_base=None, archive=True, shared=True):
        """執行正式驗收。base 是已登記的新立繪，delivered_base 是同一批交付的立繪。"""
        batch = self.folder / "batch"
        digest = self.save(self.archive / "new/reference.png", self.outfit if base is None else base)
        files = {"determined": expression, "reference": delivered_base}
        lines = [f"{self.save(batch / FOLDER / f'{name}.png', pixels)}  {FOLDER}/{name}.png\n" for name, pixels in files.items() if pixels is not None]
        (batch / "SHA256SUMS").write_text("".join(lines), encoding="utf-8")
        (batch / "delivery.json").write_text('{"simulated": false}', encoding="utf-8")
        dx, dy = self.body.offset
        names = ("brow_l", "brow_r", "eye_l", "eye_r", "mouth")
        record = {"source": "new/reference.png", "sha256": digest, "foot": list(self.body.foot), "patch": list(self.body.patch), "face": [list(point) for point in self.body.outline],
                  "features": {name: {"box": list(box)} for name, box in zip(names, self.boxes)}, "locked": []}
        trials = {OUTFIT: {"approved": "2027-01-02", "proposal": "", "expressions": ["determined"], "base": record}}
        report = accept_delivery.run(batch, self.folder / "output", archive=self.archive if archive else None, trials=trials, shared={OUTFIT: self.record} if shared else {}, workers=1)
        return {item["name"]: item for item in report["items"]}

    def source(self, pixels, base=None):
        """只執行來源比對。完整流程每次約五秒，只用在需要看整體結果的情形。"""
        item = checks.Item(f"{FOLDER}/determined.png", OUTFIT, "determined")
        shared_heads.check_source(item, pixels, self.outfit if base is None else base, self.head, self.record, self.archive)
        return item.report()

    def codes(self, item, level="reject"):
        return [note["code"] for note in item["notes"] if note["level"] == level]


class Expressions(SharedHead):
    def test_the_exact_transfer_passes(self):
        item = self.accept(self.good)["determined"]
        self.assertEqual((item["decision"], item["state"], item["values"]["source"]["different"]), ("pass", "pending", 0), "量測通過仍要人工審核")
        self.assertGreater(item["values"]["source"]["changed"], 500)

    def test_one_pixel_in_every_direction_is_refused(self):
        for label, step in STEPS.items():
            wrong = shared_heads.expected(self.outfit, head_template.shifted(self.approved, step), self.head, (0, 0))
            with self.subTest(label):
                item = self.source(wrong)
                self.assertEqual(self.codes(item), ["source"])
                self.assertGreater(item["values"]["source"]["different"], 5000)
        self.assertIn("source", self.codes(self.accept(wrong)["determined"]))
        self.assertFalse((self.folder / "output/overlays-TRIAL" / OUTFIT).exists(), "退件不可留下覆蓋圖")

    def test_one_extra_pixel_is_refused_anywhere(self):
        for label, (x, y) in {"鼻子": (500, 150), "瀏海": (470, 110), "外套": (500, 700)}.items():
            wrong = self.good.copy()
            wrong[y, x, 0] ^= 1
            with self.subTest(label):
                item = self.source(wrong)
                self.assertEqual((item["values"]["source"]["different"], self.codes(item)), (1, ["source"]), "差 1 階也不可通過")

    def test_cut_or_missing_features_are_refused(self):
        """現行的其他檢查看不出五官少了一塊。"""
        def cut(box, share):
            left, top, right, bottom = box
            wrong, edge = self.good.copy(), left + round((right - left) * (1 - share))
            skin = np.median(self.good[bottom + 1:bottom + 4, left:right, :3].reshape(-1, 3), axis=0).astype(np.uint8)
            zone = np.zeros(self.head.face.shape, bool)
            zone[top:bottom, edge:right] = True
            wrong[zone & self.head.face, :3] = skin
            return wrong
        cases = {"右眉外側三分之一": cut(self.boxes[1], 1 / 3), "整條右眉": cut(self.boxes[1], 1), "左眼外側一半": cut(self.boxes[2], 1 / 2), "嘴角": cut(self.boxes[4], 1 / 4)}
        for label, wrong in cases.items():
            with self.subTest(label):
                self.assertEqual(self.codes(self.source(wrong)), ["source"])
        self.assertEqual(self.accept(wrong, shared=False)["determined"]["decision"], "pass", "嘴角被截斷，沒有這道比對時會通過")

    def test_the_source_must_be_available_and_approved(self):
        source = self.archive / "p14g/characters/yuan/default/determined.png"
        content = source.read_bytes()
        source.unlink()
        self.assertEqual(self.codes(self.source(self.good), "waiting"), ["source-archive"])
        source.write_bytes(content + b"0")
        with self.assertRaises(checks.InvalidBatch):
            self.source(self.good)

    def test_an_independent_expression_must_be_confirmed(self):
        """保留每套獨立製作的備案，但不可默默略過來源比對。"""
        self.record["expressions"] = {}
        item = self.accept(self.good)["determined"]
        self.assertEqual((item["decision"], self.codes(item, "review")), ("review", ["independent"]))

    def test_a_wider_outline_does_not_weaken_it(self):
        """新造型把輪廓加寬來包住五官框時，多出來的瀏海仍然受到保護。"""
        wrong, y = self.good.copy(), 110
        x = int(np.flatnonzero(self.head.face[y])[0]) - 2
        wrong[y, x, 0] ^= 1
        self.body = dataclasses.replace(self.body, face=tuple((a - 4 if a < 540 else a, b) for a, b in self.body.face))
        self.assertEqual(self.codes(self.accept(wrong)["determined"]), ["source"])


class Portraits(SharedHead):
    def portrait(self, pixels):
        return self.accept(base=pixels, delivered_base=pixels)["reference"]

    def test_the_same_head_passes(self):
        item = self.portrait(self.outfit)
        self.assertEqual((item["decision"], item["values"]["shared_head"]), ("pass", {"shift": [0, 0], "locked": 0, "head": 0, "background": 0, "old_clothes": 0, "hard_edges": 0}))

    def test_a_moved_head_is_refused_in_every_direction(self):
        for label, step in STEPS.items():
            moved = self.outfit.copy()
            moved[self.head.kept] = head_template.shifted(self.outfit, step)[self.head.kept]
            with self.subTest(label):
                item = self.portrait(moved)
                self.assertIn("head-lock", self.codes(item))
                self.assertGreater(item["values"]["shared_head"]["locked"], 5000)

    def test_one_changed_pixel_is_refused(self):
        rows, columns = np.nonzero(self.head.lock)
        for index in (0, len(rows) // 2, len(rows) - 1):
            wrong = self.outfit.copy()
            wrong[rows[index], columns[index], 2] ^= 1
            self.assertEqual(self.portrait(wrong)["values"]["shared_head"]["locked"], 1)

    def test_old_clothes_are_refused(self):
        wrong = self.outfit.copy()
        wrong[192:196, 558] = self.default[192:196, 558]
        self.assertEqual(self.codes(self.portrait(wrong)), ["old-clothes"])

    def test_hair_and_hard_edges_are_for_a_person(self):
        hair = self.outfit.copy()
        hair[40, 500:506] = (0, 255, 0, 255)
        item = self.portrait(hair)
        self.assertEqual((item["decision"], self.codes(item, "review")), ("review", ["head-changed"]))
        # 背景裡看不見的雜訊分開計算，但仍然要由人確認，不會默默略過。
        faint = self.outfit.copy()
        faint[60:63, 200:210] = (90, 60, 40, 3)
        item = self.portrait(faint)
        self.assertEqual((item["decision"], item["values"]["shared_head"]["head"], item["values"]["shared_head"]["background"]), ("review", 0, 30))
        hard = self.outfit.copy()
        soft = hard[..., 3] < 240
        hard[206:212][soft[206:212]] = 0
        self.assertIn("hard-edge", self.codes(self.portrait(hard), "review"))

    def test_expressions_cannot_use_a_changed_head(self):
        moved = self.outfit.copy()
        moved[self.head.kept] = head_template.shifted(self.outfit, (1, 0))[self.head.kept]
        self.assertEqual(self.codes(self.source(shared_heads.expected(moved, self.approved, self.head, (0, 0)), moved)), ["base-head"])


class Registration(support.FolderCase):
    def test_the_trial_coordinates_follow_the_registered_shift(self):
        """試作登記的輪廓等於 default 的輪廓平移，只多一個核准的點，五官框沒有縮小。"""
        import trial_artists
        base, body = trial_artists.load()[OUTFIT]["base"], checks.registered_bodies(overlays.load_sets())["char_yuan_default_body"]
        dx, dy = shared_heads.load()[OUTFIT]["shift"]
        moved = [[x + dx, y + dy] for x, y in body.outline]
        self.assertEqual([point for point in base["face"] if point not in moved], [[376, 107]])
        self.assertEqual([point for point in base["face"] if point in moved], moved)
        ox, oy = body.offset
        self.assertEqual([value["box"] for value in base["features"].values()], [[a - ox + dx, b - oy + dy, c - ox + dx, d - oy + dy] for a, b, c, d in body.boxes])

    def test_the_registered_sources_are_approved(self):
        found = shared_heads.load()
        self.assertEqual({name: (record["shift"], list(record["expressions"])) for name, record in found.items()}, {OUTFIT: ((-73, 0), ["determined"])})

    def test_wrong_registrations_are_refused(self):
        good = json.loads(head_template.DATA.read_text(encoding="utf-8"))

        def change(edit):
            data = copy.deepcopy(good)
            edit(data["outfits"][OUTFIT])
            return data
        cases = {"半個像素": change(lambda record: record.update(shift=[-73.5, 0])), "別張圖": change(lambda record: record["expressions"]["determined"].update(sha256="0" * 64)),
                 "沒有核准紀錄的批次": change(lambda record: record["expressions"]["determined"].update(batch="p14a")), "沒有核准的表情": change(lambda record: record["expressions"].update(smile=record["expressions"]["determined"])),
                 "default 本身": good | {"outfits": {"yuan/default": {"shift": [0, 0]}}}, "沒有描繪服裝的藝人": good | {"outfits": {"tang/growth3": {"shift": [0, 0]}}}}
        for label, data in cases.items():
            with self.subTest(label), self.assertRaises(checks.InvalidBatch):
                shared_heads.load(self.write("heads.json", json.dumps(data)))

    def test_the_review_follows_the_source(self):
        record = shared_heads.load()[OUTFIT]
        first = shared_heads.context(OUTFIT, record, "determined")
        for changed in (record | {"shift": (-72, 0)}, record | {"expressions": {"determined": record["expressions"]["determined"] | {"sha256": "0" * 64}}}):
            self.assertNotEqual(first, shared_heads.context(OUTFIT, changed, "determined"))


if __name__ == "__main__":
    unittest.main()
