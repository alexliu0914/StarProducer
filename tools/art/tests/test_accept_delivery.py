"""整批美術交付的驗收。需要 Pillow 與 numpy，缺少時的處理與 test_align_expression.py 相同。圖片全部是模擬素材。"""
import contextlib
import dataclasses
import hashlib
import io
import json
import os
import pathlib
import subprocess
import sys
import unittest
from unittest import mock

import support

sys.path.insert(0, str(support.TOOLS / "experiments"))
try:
    import numpy as np
    from PIL import Image

    import accept_delivery
    import align_expression
    import delivery_rehearsal
    import delivery_checks as checks
    import overlays
except ImportError:
    if os.environ.get("ART_REQUIRE_PILLOW"):
        raise
    raise unittest.SkipTest("未驗證：沒有 Pillow 與 numpy，略過整批驗收的測試")

APPROVED = {name: overlays.ROOT / f"art_sources/p13b/characters/{name}/reference.png" for name in ("mu", "yuan")}


def codes(item, level=None):
    return [note.code for note in item.notes if level is None or note.level == level]


def place(batch: pathlib.Path, images: dict, information: dict | None = None) -> None:
    """寫入圖片與正確的校驗碼。值可以是像素、位元組或既有檔案的路徑。"""
    for name, content in images.items():
        path = batch / name
        path.parent.mkdir(parents=True, exist_ok=True)
        if isinstance(content, np.ndarray):
            Image.fromarray(content).save(path, compress_level=1)
        else:
            path.write_bytes(content if isinstance(content, bytes) else content.read_bytes())
    sums = "".join(f"{hashlib.sha256(path.read_bytes()).hexdigest()}  {path.relative_to(batch).as_posix()}\n" for path in sorted(batch.rglob("*.png")))
    (batch / "SHA256SUMS").write_text(sums, encoding="utf-8")
    if information:
        (batch / "delivery.json").write_text(json.dumps(information), encoding="utf-8")


def figure() -> np.ndarray:
    """符合定位規格的長方形人物。"""
    pixels = np.zeros((checks.SIZE[1], checks.SIZE[0], 4), np.uint8)
    pixels[10:1529, 300:700] = (120, 90, 80, 254)
    return pixels


class Roster(support.FolderCase):
    def test_four_artists_five_outfits_nine_expressions(self):
        coverage = checks.coverage(checks.load_roster(), overlays.load_sets(), [])
        self.assertEqual((len(coverage["table"]), coverage["total"], coverage["missing"]), (20, 180, 178))
        self.assertEqual(coverage["table"]["mu/default"]["neutral"], "existing")
        self.assertEqual({len(row) for row in coverage["table"].values()}, {9})

    def test_the_roster_must_be_complete_and_unique(self):
        good = json.loads(checks.ROSTER.read_text(encoding="utf-8"))
        for change in ({"characters": []}, {"outfits": good["outfits"] * 2}, {"schema": 2}):
            with self.subTest(change), self.assertRaises(checks.InvalidBatch):
                checks.load_roster(self.write("名冊.json", json.dumps(good | change)))
        with self.assertRaises(checks.InvalidBatch):
            checks.load_roster(self.write("名冊.json", json.dumps(good | {"exceptions": []})))

    def test_the_alignment_uses_the_same_area_as_the_study(self):
        """對齊的門檻是以這兩個矩形驗證的。由覆蓋範圍推算的結果必須相同。"""
        for name, body in checks.registered_bodies(overlays.load_sets()).items():
            character = name.split("_")[1]
            self.assertEqual((body.alignment_box, body.outline), (align_expression.FACES[character], align_expression.OUTLINES[character]))


class Files(support.FolderCase):
    def setUp(self):
        super().setUp()
        self.batch = self.folder / "批次 一"
        self.batch.mkdir()
        self.roster = checks.load_roster()

    def collect(self):
        items, notes = checks.collect(self.batch, self.roster)
        return {item.path: item for item in items}, [note.code for note in notes]

    def test_only_specified_paths_are_accepted(self):
        good = "characters/tang/growth3/tired.png"
        wrong = ["characters/tang/growth9/tired.png", "characters/xia/default/tired.png", "characters/mu/default/laugh.png", "characters/mu/default/neutral.png",
                 "characters/mu/smile.png", "characters/mu/default/smile.PNG", "smile.png", "characters/mu/default/smile.jpg"]
        place(self.batch, {name: name.encode() for name in [good, *wrong]})
        items, notes = self.collect()
        self.assertEqual(list(items), [good])
        self.assertEqual(notes.count("unknown-file"), len(wrong))

    def test_checksums_must_match_exactly(self):
        name = "characters/mu/default/smile.png"
        place(self.batch, {name: b"one", "characters/mu/default/tired.png": b"two"})
        items, notes = self.collect()
        self.assertEqual((notes, [item.decision for item in items.values()]), ([], ["pass", "pass"]))
        (self.batch / name).write_bytes(b"changed")
        self.assertEqual(codes(self.collect()[0][name]), ["checksum"])
        (self.batch / name).unlink()
        self.assertEqual(self.collect()[1], ["checksums"])
        (self.batch / "SHA256SUMS").unlink()
        self.assertEqual(self.collect()[1], ["checksums"])

    def test_only_formal_pictures_from_the_archive_are_accepted(self):
        """美術分支的清單也包含正式立繪。設計稿、退件稿與放錯人的圖仍然退件。"""
        cases = {
            ("tang/default", "reference", "art/source/characters/tang-neutral-v4.png"): True, ("zhou/default", "reference", "art/source/characters/tang-neutral-v4.png"): False,
            ("tang/growth2", "reference", "art/source/characters/tang-neutral-v4.png"): False, ("tang/default", "smile", "art/source/characters/tang-neutral-v4.png"): False,
            ("mu/default", "surprised", "art/source/expressions/mu-surprised-v1.png"): False, ("mu/default", "surprised", "art/source/expressions/mu-surprised-study-v3.png"): False,
            ("zhou/default", "reference", "art/source/characters/dancer-host-v1.png"): False, ("mu/default", "smile", "art/p14a/characters/mu/default/smile.png"): True,
        }
        for (body, name, archived), expected in cases.items():
            with self.subTest(body=body, name=name, archived=archived):
                self.assertEqual(checks.is_formal_source(checks.Item(f"characters/{body}/{name}.png", body, name), archived), expected)

    def test_the_checksum_list_may_include_the_information_file(self):
        place(self.batch, {"characters/mu/default/smile.png": b"one"}, {"simulated": True})
        sums = self.batch / "SHA256SUMS"
        text = sums.read_text(encoding="utf-8")
        for digest, expected in ((hashlib.sha256((self.batch / "delivery.json").read_bytes()).hexdigest(), []), ("0" * 64, ["checksums"]), ("zz", ["checksums"])):
            sums.write_text(f"{text}{digest}  delivery.json\n", encoding="utf-8")
            self.assertEqual(self.collect()[1], expected, digest)

    @unittest.skipUnless(sys.platform == "linux", "只有 Linux 可以建立這種檔名")
    def test_file_names_that_are_not_utf8_are_reported(self):
        place(self.batch, {"characters/mu/default/smile.png": b"one"})
        (pathlib.Path(os.fsdecode(os.fsencode(self.batch) + b"/\xa4\xa4.png"))).write_bytes(b"x")
        items, notes = checks.collect(self.batch, self.roster)
        self.assertEqual([note.code for note in notes], ["unknown-file"])
        notes[0].message.encode("utf-8")

    def test_duplicates_and_drafts_are_found(self):
        place(self.batch, {"characters/mu/default/smile.png": b"same", "characters/mu/default/happy.png": b"same", "characters/mu/growth2/reference.png": APPROVED["mu"]})
        items = self.collect()[0]
        self.assertEqual([codes(items[f"characters/mu/default/{name}.png"]) for name in ("smile", "happy")], [["duplicate-file"]] * 2, "看不出哪一個名稱才對")
        self.assertEqual(codes(items["characters/mu/growth2/reference.png"]), ["draft"])
        self.assertGreaterEqual(len(checks.known_drafts()), 73)

    def test_links_are_not_followed(self):
        path = self.batch / "characters/mu/default/smile.png"
        path.parent.mkdir(parents=True)
        try:
            path.symlink_to(APPROVED["mu"])
        except OSError:
            self.skipTest("未驗證：不能建立符號連結")
        self.assertEqual(self.collect()[1], ["symlink", "empty", "checksums"])

    def test_format_is_read_from_the_header(self):
        def saved(image, **options):
            data = io.BytesIO()
            image.save(data, **{"format": "PNG", "compress_level": 1} | options)
            return data.getvalue()

        plain = Image.fromarray(figure())
        good = saved(plain)
        deep = bytearray(good)
        deep[24] = 16
        cases = {"size": saved(plain.resize((512, 768))), "format": saved(plain.convert("RGB")), "icc": saved(plain, icc_profile=b"profile"), "unreadable": good[:5000]}
        cases = [*cases.items(), ("format", bytes(deep)), ("format", saved(plain.convert("RGB"), format="JPEG")), ("format", b"")]
        for code, data in cases:
            item = checks.Item("x.png", "mu/default", "smile")
            with self.subTest(code):
                self.assertIsNone(checks.read_png(self.write("x.png", data), item))
                self.assertEqual((codes(item), item.decision), ([code], "reject"))
        item = checks.Item("x.png", "mu/default", "smile")
        self.assertEqual((checks.read_png(self.write("x.png", good), item) == figure()).all(), True)


class Bases(unittest.TestCase):
    def check(self, pixels):
        item = checks.Item("x.png", "tang/growth5", "reference")
        checks.check_base(item, pixels)
        return item

    def test_the_approved_figures_pass_their_own_rules(self):
        for path in APPROVED.values():
            self.assertEqual(self.check(np.asarray(Image.open(path))).decision, "pass")
        self.assertEqual(self.check(figure()).decision, "pass")

    def test_every_rule_is_enforced(self):
        def changed(area, value):
            pixels = figure()
            pixels[area] = value
            return pixels

        opaque = (120, 90, 80, 254)
        cases = {
            "head-top": changed(np.s_[:100], 0), "foot-bottom": changed(np.s_[1440:], 0), "foot-center": np.roll(figure(), 200, axis=1),
            "margin": changed(np.s_[700:720, :300], opaque), "noise": changed(np.s_[:, :40], (0, 0, 0, 5)), "stray": changed(np.s_[60:70, 60:70], opaque),
            "empty-picture": np.zeros_like(figure()), "background": np.full_like(figure(), 254),
        }
        for code, pixels in cases.items():
            with self.subTest(code):
                item = self.check(pixels)
                self.assertIn(code, codes(item))
                self.assertEqual(item.decision, "review" if code == "stray" else "reject")
        wide = np.zeros_like(figure())
        wide[10:1529, 380:520] = opaque
        wide[700:720, 380:1015] = opaque
        self.assertEqual(codes(self.check(wide), "reject"), ["side"])

    def test_specks_do_not_satisfy_the_placement(self):
        pixels = figure()
        pixels[:100], pixels[1440:] = 0, 0
        pixels[10, 500] = pixels[1528, 500] = (255, 255, 255, 60)
        item = self.check(pixels)
        self.assertLessEqual({"head-top", "foot-bottom", "stray"}, set(codes(item)))
        close = figure()
        close[:40], close[1510:] = 0, 0
        close[22, 500] = close[1527, 500] = (255, 255, 255, 60)
        self.assertLessEqual({"head-top", "foot-bottom"}, set(codes(self.check(close))), "離人物不到 20 像素的小點也不算")

    def test_saving_again_does_not_hide_a_draft_or_a_duplicate(self):
        """重新存檔會改變校驗碼。退件稿、其他藝人的圖與核准原圖仍要認得出來。"""
        known = checks.known_pictures()
        cases = {("mu/default", "surprised", "art/source/expressions/mu-surprised-v1.png"): ["draft"], ("zhou/default", "reference", "art/source/characters/tang-neutral-v4.png"): ["draft"],
                 ("tang/growth2", "reference", "art/source/characters/zhou-neutral-v1.png"): ["draft"], ("zhou/default", "reference", "art/source/characters/zhou-neutral-v1.png"): [],
                 ("tang/default", "reference", "art/source/characters/tang-neutral-v4.png"): [], ("mu/growth2", "reference", "art_sources/p13b/characters/mu/reference.png"): ["draft"]}
        for (body, name, path), expected in cases.items():
            item = checks.Item("x.png", body, name, "resaved", picture=known[path])
            with self.subTest(body=body, name=name, path=path):
                checks.check_same_pictures([item], known)
                self.assertEqual(codes(item), expected)
        one, two = (checks.Item(f"{name}.png", "zhou/default", "reference", name, picture=checks.thumbnail(figure())) for name in "ab")
        checks.check_same_pictures([one, two], {})
        self.assertEqual((codes(one), codes(two)), (["duplicate-picture"], ["duplicate-picture"]))

    def test_real_files_are_recognised_after_saving_them_again(self):
        """以核准原圖實際重新存檔。預乘透明度的軟體會讓數十萬個像素差 1 階。"""
        path = "art_sources/p13b/characters/yuan/reference.png"
        with Image.open(APPROVED["yuan"]) as image:
            image.load()
        lossy = io.BytesIO()
        image.save(lossy, "WEBP", quality=85)
        premultiplied = image.convert("RGBa").convert("RGBA")
        self.assertGreater(int((np.asarray(premultiplied) != np.asarray(image)).any(axis=-1).sum()), 100_000)
        for label, saved, limit in (("原檔", image, 0), ("預乘透明度", premultiplied, checks.SAME_PICTURE), ("有損壓縮", Image.open(lossy).convert("RGBA"), checks.SIMILAR_PICTURE)):
            item = checks.Item("x.png", "zhou/default", "reference", label, picture=checks.thumbnail(np.asarray(saved)))
            with self.subTest(label):
                self.assertLessEqual(checks.difference(item.picture, checks.known_pictures()[path]), limit)
                checks.check_same_pictures([item], checks.known_pictures())
                self.assertEqual(codes(item), ["draft"])

    def test_every_rehearsed_expression_is_a_different_picture(self):
        """容差不可把正常的表情當成同一張。曾因格子太大，誤退演練中的「自信」與「堅定」。"""
        for body in ("mu/default", "yuan/default"):
            pictures = {name: checks.Item(f"{name}.png", body, name, name, picture=checks.thumbnail(delivery_rehearsal.expression_of(body, name))) for name in overlays.EXPRESSIONS[1:]}
            checks.check_same_pictures(list(pictures.values()), checks.known_pictures())
            for name, item in pictures.items():
                with self.subTest(body=body, name=name):
                    self.assertEqual(codes(item), [])

    def test_similar_pictures_are_left_to_a_person(self):
        pixels = figure()
        near = pixels.copy()
        near[200:208, 500:508, :3] = np.clip(near[200:208, 500:508, :3].astype(int) + 5, 0, 255)
        one, two = (checks.Item(f"{name}.png", "mu/default", name, name, picture=checks.thumbnail(picture)) for name, picture in (("smile", pixels), ("happy", near)))
        self.assertTrue(checks.SAME_PICTURE < checks.difference(one.picture, two.picture) <= checks.SIMILAR_PICTURE)
        checks.check_same_pictures([one, two], {})
        self.assertEqual((codes(one), one.decision), (["similar-picture"], checks.REVIEW))

    def test_a_subtle_expression_is_not_called_a_draft(self):
        """很淡的微笑接近自己的核准立繪，由人確認。立繪原封不動當成表情交付，或相近的是別人的圖，仍然退件。"""
        with Image.open(APPROVED["yuan"]) as image:
            base = np.asarray(image).astype(np.float64)
        smile = delivery_rehearsal.expression_of("yuan/growth2", "smile").astype(np.float64) - delivery_rehearsal.base_of("yuan/growth2")
        subtle, same = (checks.thumbnail(np.clip(np.rint(base + smile * strength), 0, 255).astype(np.uint8)) for strength in (0.4, 0))
        gap = checks.difference(subtle, checks.known_pictures()["art_sources/p13b/characters/yuan/reference.png"])
        self.assertTrue(checks.SAME_PICTURE < gap <= checks.SIMILAR_PICTURE, gap)
        for body, name, picture, expected in (("yuan/default", "smile", subtle, ["similar-picture"]), ("yuan/default", "smile", same, ["draft"]), ("mu/default", "smile", subtle, ["draft"]),
                                              ("yuan/growth2", "smile", subtle, ["draft"]), ("zhou/default", "reference", subtle, ["draft"])):
            item = checks.Item("x.png", body, name, "x", picture=picture)
            checks.check_same_pictures([item], checks.known_pictures())
            with self.subTest(body=body, name=name, expected=expected):
                self.assertEqual(codes(item), expected)

    def test_the_recorded_rehearsal_matches_expectations(self):
        """演練太久，不在 CI 執行。提交的結果只要有一項不符，或與文件的數字不同，就不能通過。"""
        result = json.loads((checks.ROOT / "docs/images/art-opt-004b/rehearsal-results.json").read_text(encoding="utf-8"))
        self.assertEqual(result["unexpected"], [])
        count = result["decisions"]
        self.assertIn(f"符合 {count['pass']}、需人工確認 {count['review']}、退件 {count['reject']}、無法檢查 {count['waiting']}，", (checks.ROOT / "docs/DELIVERY_ACCEPTANCE.md").read_text(encoding="utf-8"))

    def test_the_picture_list_belongs_to_the_archive_list(self):
        self.assertLessEqual(set(checks.known_pictures()), set(checks.known_drafts().values()) | {f"art_sources/p13b/characters/{name}/reference.png" for name in APPROVED})

    def test_every_artist_has_the_same_height(self):
        """目標 1510，合格 1500～1525。唐心妍 V2 為 1350，因此退件。"""
        def standing(top, bottom):
            pixels = np.zeros_like(figure())
            pixels[top:bottom + 1, 300:700] = (120, 90, 80, 254)
            return self.check(pixels)

        for top, bottom, expected in ((18, 1528, []), (25, 1525, []), (6, 1531, []), (26, 1525, ["head-top", "height"]), (101, 1451, ["head-top", "foot-bottom", "height"])):
            with self.subTest(height=bottom - top):
                item = standing(top, bottom)
                self.assertEqual((item.values["height"], codes(item, "reject")), (bottom - top, expected))


class Reviews(support.FolderCase):
    def item(self, decision="pass", digest="a" * 64):
        return checks.Item("characters/mu/default/smile.png", "mu/default", "smile", digest, decision)

    def review(self, status="APPROVED", digest="a" * 64, context="", note=""):
        return {"sha256": digest, "context": context, "status": status, "reviewer": "擁有者", "date": "2026-12-29", "note": note, "history": []}

    def test_an_approval_belongs_to_one_exact_file(self):
        item, approved = self.item(), self.review()
        self.assertEqual(accept_delivery.merge_reviews([item], {item.path: approved})[item.path], approved)
        renewed = accept_delivery.merge_reviews([self.item(digest="b" * 64)], {item.path: approved})[item.path]
        self.assertEqual((renewed["status"], [old["status"] for old in renewed["history"]]), ("PENDING", ["APPROVED"]))
        self.assertEqual(accept_delivery.merge_reviews([], {"other.png": approved}), {"other.png": approved}, "沒有交付的紀錄不可遺失")

    def test_nothing_a_person_wrote_is_lost(self):
        """退件意見經過兩次換圖仍在，換回原本的圖時恢復當時的結果。"""
        first = self.review("REJECTED", note="嘴巴不對")
        records = {self.item().path: first}
        for digest in ("b", "c"):
            records = accept_delivery.merge_reviews([self.item(digest=digest * 64)], records)
        record = records[self.item().path]
        self.assertEqual((record["status"], [old["note"] for old in record["history"]]), ("PENDING", ["嘴巴不對"]))
        opinion = self.review("PENDING", note="眉毛再低一點") | {"reviewer": "", "date": ""}
        kept = accept_delivery.merge_reviews([self.item(digest="d" * 64)], {self.item().path: opinion})[self.item().path]
        self.assertEqual([old["note"] for old in kept["history"]], ["眉毛再低一點"], "還沒決定時留下的意見")
        restored = accept_delivery.merge_reviews([self.item()], records)[self.item().path]
        self.assertEqual((restored["status"], restored["note"]), ("REJECTED", "嘴巴不對"))

    def test_an_approval_ends_when_the_base_figure_changes(self):
        item = self.item()
        item.context = "new"
        self.assertEqual(accept_delivery.merge_reviews([item], {item.path: self.review(context="old")})[item.path]["status"], "PENDING")
        item.context = "old"
        self.assertEqual(accept_delivery.merge_reviews([item], {item.path: self.review(context="old")})[item.path]["status"], "APPROVED")
        body = next(iter(checks.registered_bodies(overlays.load_sets()).values()))
        moved = [dataclasses.replace(body, **change) for change in ({"foot": (1, 2)}, {"patch": (0, 0, 192, 192)}, {"face": body.face[1:]}, {"reference": APPROVED["yuan"]})]
        self.assertEqual(len({one.context() for one in [body, *moved]}), 5)

    def test_two_review_files_are_never_merged_silently(self):
        output = self.folder / "out"
        output.mkdir()
        given = self.write("given.json", json.dumps({"schema": 1, "items": {}}))
        self.assertEqual(accept_delivery.read_reviews(output, given), ({}, None))
        (output / "reviews.json").write_text(json.dumps({"schema": 1, "items": {"x.png": self.review()}}), encoding="utf-8")
        with self.assertRaises(checks.InvalidBatch):
            accept_delivery.read_reviews(output, given)
        # 退件紀錄已經移到歷史時，同樣不可被較舊的審核表蓋掉。
        later = self.review("PENDING", "b" * 64) | {"reviewer": "", "date": "", "history": [{key: value for key, value in self.review("REJECTED").items() if key != "history"}]}
        (output / "reviews.json").write_text(json.dumps({"schema": 1, "items": {"x.png": later}}), encoding="utf-8")
        with self.assertRaises(checks.InvalidBatch):
            accept_delivery.read_reviews(output, given)
        same = self.write("same.json", json.dumps({"schema": 1, "items": {"x.png": later}}))
        self.assertEqual(accept_delivery.read_reviews(output, same)[0], {"x.png": later})

    def test_optional_fields_may_be_left_out(self):
        record = {key: value for key, value in self.review().items() if key not in ("note", "history", "context")}
        loaded = accept_delivery.load_reviews(self.write("r.json", json.dumps({"schema": 1, "items": {"x": record}})))
        self.assertEqual(loaded["x"], self.review())

    def test_a_person_cannot_overrule_a_rejection_and_the_tool_cannot_approve(self):
        for decision, status, simulated, expected in (("pass", "PENDING", False, "pending"), ("pass", "APPROVED", False, "accepted"), ("review", "APPROVED", False, "accepted"),
                                                       ("reject", "APPROVED", False, "rejected"), ("waiting", "APPROVED", False, "pending"), ("pass", "REJECTED", False, "rejected"),
                                                       ("pass", "APPROVED", True, "simulated")):
            with self.subTest(decision=decision, status=status, simulated=simulated):
                self.assertEqual(accept_delivery.final_state(self.item(decision), self.review(status), simulated), expected)

    def test_incomplete_reviews_are_refused(self):
        cases = ["{", "[]", '{"schema":2,"items":{}}', json.dumps({"schema": 1, "items": {"x": {"status": "OK"}}}), json.dumps({"schema": 1, "items": {"x": self.review() | {"reviewer": ""}}})]
        for text in cases:
            with self.subTest(text), self.assertRaises(checks.InvalidBatch):
                accept_delivery.load_reviews(self.write("reviews.json", text))


class Batch(support.FolderCase):
    """以核准的江沐禾加上模擬表情跑完整個流程。每張圖要一兩秒，因此只跑一次，逐項檢查結果。"""

    @classmethod
    def setUpClass(cls):
        super().setUpClass()
        cls.mu = align_expression.approved()["mu"]
        cls.surprised, cls.tired = (align_expression.expression_of(cls.mu, "mu", name) for name in ("surprised", "tired"))

    def setUp(self):
        super().setUp()
        self.batch, self.output = self.folder / "p14 & 測試", self.folder / "結果"
        self.batch.mkdir()

    def run_batch(self, images, information=None, **options):
        place(self.batch, images, information)
        return accept_delivery.run(self.batch, self.output, workers=1, **options)

    def test_a_mixed_batch_from_start_to_finish(self):
        shifted, earring = np.roll(self.tired, 6, axis=1), align_expression.spoil(self.surprised, "mu", "ear")
        red = figure()
        red[..., 0] = 200
        smile = "characters/mu/default/smile.png"
        report = self.run_batch({smile: self.surprised, "characters/mu/default/tired.png": shifted, "characters/mu/default/happy.png": earring, "characters/mu/default/troubled.png": self.mu[:, ::-1],
                                 "characters/zhou/default/reference.png": red, "characters/zhou/default/smile.png": figure()}, {"simulated": False, "note": "<script>alert(1)</script>"})
        items = {item["path"].removeprefix("characters/"): item for item in report["items"]}
        found = {name: (item["decision"], item["state"], {note["code"] for note in item["notes"] if note["level"] != "info"}) for name, item in items.items()}
        self.assertEqual(found["mu/default/tired.png"], ("review", "pending", {"aligned"}), "平移可以修正，但不能自動通過")
        self.assertEqual(found["mu/default/troubled.png"][:2], ("reject", "rejected"))
        self.assertLessEqual({"aligned", "ignored_beside_face", "same-face"}, found["mu/default/happy.png"][2])
        self.assertIn("same-face", found["mu/default/smile.png"][2], "九種表情互不替代")
        self.assertEqual(found["zhou/default/smile.png"], ("waiting", "pending", {"not-registered"}))
        self.assertEqual(found["zhou/default/reference.png"][:2], ("pass", "pending"))
        self.assertEqual((report["result"], report["coverage"]["missing"]), ("rejected", 180 - 2 - 6))
        for name in ("smile", "tired", "happy"):
            error = items[f"mu/default/{name}.png"]["values"]["recomposition"]
            self.assertTrue(error["outside"] == error["alpha"] == 0 and max(error[level] for level in "124") <= checks.RECOMPOSITION)
        folder = self.output / "overlays/mu/default"
        self.assertEqual(sorted(path.stem for path in folder.iterdir()), ["patch_happy", "patch_neutral", "patch_smile", "patch_tired"])
        record = overlays.load_sets()["sets"][0]
        import build_overlays
        self.assertEqual(build_overlays.verify(record, "char_mu_default_body", folder), [], "產生的覆蓋圖通過 ART-OPT-003 的整組檢查")

        page = (self.output / "report.html").read_text(encoding="utf-8")
        self.assertNotIn("<script", page)
        self.assertIn("p14 &amp; 測試", page)
        self.assertNotIn("http", page.lower().replace("https-", ""), "報告不可載入外部資源")
        for item in report["items"]:
            picture = f"images/{item['body']}/{item['name']}.jpg"
            self.assertEqual(f'src="{picture}"' in page, (self.output / picture).exists(), picture)

        # 退件的重交，其餘由人核准。
        for name in ("characters/mu/default/troubled.png", "characters/mu/default/happy.png", "characters/zhou/default/smile.png"):
            (self.batch / name).unlink()
        reviews = json.loads((self.output / "reviews.json").read_text(encoding="utf-8"))
        for review in reviews["items"].values():
            self.assertEqual(review["status"], "PENDING")
            review.update(status="APPROVED", reviewer="擁有者", date="2026-12-29")
        (self.output / "reviews.json").write_text(json.dumps(reviews), encoding="utf-8")
        before = {path: path.read_bytes() for path in self.batch.rglob("*") if path.is_file()}
        report = self.run_batch({})
        self.assertEqual((report["result"], report["summary"]["accepted"]), ("accepted", 3))
        self.assertEqual(report["bodies"]["mu/default"]["patches"], ["neutral", "smile", "tired"])
        self.assertEqual({path: data for path, data in before.items() if path.name != "SHA256SUMS"},
                         {path: path.read_bytes() for path in self.batch.rglob("*") if path.is_file() and path.name != "SHA256SUMS"}, "交付檔案沒有改變")
        self.assertFalse((self.output / "overlays/mu/default/patch_happy.webp").exists(), "上一次的結果不可留下")

    def test_rejected_by_a_person_leaves_no_overlay(self):
        name = "characters/mu/default/surprised.png"
        report = self.run_batch({name: self.surprised})
        folder = self.output / "overlays/mu/default"
        self.assertEqual((report["bodies"]["mu/default"]["patches"], len(list(folder.iterdir()))), (["neutral", "surprised"], 2))
        reviews = json.loads((self.output / "reviews.json").read_text(encoding="utf-8"))
        reviews["items"][name].update(status="REJECTED", reviewer="擁有者", date="2026-12-29")
        (self.output / "reviews.json").write_text(json.dumps(reviews), encoding="utf-8")
        report = self.run_batch({})
        self.assertEqual((report["result"], report["coverage"]["table"]["mu/default"]["surprised"], folder.exists()), ("rejected", "reject", False))

    def test_a_new_base_figure_stops_the_expressions_drawn_on_the_old_one(self):
        other = self.mu.copy()
        other[600:700, 400:500, :3] = 30
        report = self.run_batch({"characters/mu/default/reference.png": other, "characters/mu/default/surprised.png": self.surprised})
        self.assertEqual({item["name"]: item["decision"] for item in report["items"]}, {"reference": "review", "surprised": "waiting"})

    def test_an_approved_base_must_be_reviewed_again_when_another_one_is_registered(self):
        name = "characters/zhou/default/reference.png"
        self.run_batch({name: figure()})
        reviews = json.loads((self.output / "reviews.json").read_text(encoding="utf-8"))
        reviews["items"][name].update(status="APPROVED", reviewer="擁有者", date="2026-12-29")
        (self.output / "reviews.json").write_text(json.dumps(reviews), encoding="utf-8")
        real = overlays.load_sets()

        def registered(reference):
            record = real["sets"][1]
            return real | {"sets": [record | {"id": "zhou_default", "bodies": {"char_zhou_default_body": {"reference": str(reference), "foot": [500, 1529]}}}]}

        self.assertEqual(self.run_batch({}, sets=registered(self.batch / name))["result"], "accepted", "登記的就是核准的這一張")
        self.assertEqual(self.run_batch({}, sets=registered(APPROVED["yuan"]))["result"], "pending", "登記了另一張")

    def test_a_console_without_chinese_does_not_change_the_exit_code(self):
        place(self.batch, {"characters/zhou/default/reference.png": np.zeros_like(figure())})
        run = subprocess.run([sys.executable, str(support.TOOLS / "accept_delivery.py"), str(self.batch), "--output", str(self.output)], env={**os.environ, "PYTHONIOENCODING": "cp1252"}, capture_output=True, check=False)
        self.assertEqual(run.returncode, 2, run.stderr[-500:])

    def test_simulated_overlays_are_kept_apart(self):
        self.run_batch({"characters/mu/default/surprised.png": self.surprised}, {"simulated": True})
        self.assertFalse((self.output / "overlays").exists())
        self.assertTrue((self.output / "overlays-SIMULATED/mu/default/patch_surprised.webp").exists())

    def test_folders_of_other_people_are_never_cleaned(self):
        foreign = self.folder / "docs"
        (foreign / "images").mkdir(parents=True)
        (foreign / "images/keep.png").write_bytes(b"x")
        with self.assertRaises(checks.InvalidBatch):
            accept_delivery.run(self.batch, foreign)
        self.assertTrue((foreign / "images/keep.png").exists())
        self.run_batch({"characters/zhou/default/reference.png": figure()})
        try:
            accept_delivery.shutil.rmtree(self.output / "images")
            (self.output / "images").symlink_to(self.batch, target_is_directory=True)
        except OSError:
            self.skipTest("未驗證：不能建立符號連結")
        with self.assertRaises(checks.InvalidBatch):
            accept_delivery.run(self.batch, self.output)

    def test_reviews_written_during_the_run_are_not_overwritten(self):
        self.run_batch({"characters/zhou/default/reference.png": figure()})
        path = self.output / "reviews.json"

        def meanwhile(*task):
            path.write_text(path.read_text(encoding="utf-8") + "\n", encoding="utf-8")
            return process(*task)

        process = accept_delivery.process_body
        before = (self.output / "report.json").read_bytes()
        with mock.patch.object(accept_delivery, "process_body", meanwhile), self.assertRaises(checks.InvalidBatch):
            accept_delivery.run(self.batch, self.output, workers=1)
        self.assertEqual(before, (self.output / "report.json").read_bytes())
        self.assertTrue(path.read_text(encoding="utf-8").endswith("\n\n"))

    def test_simulated_material_can_never_be_approved(self):
        report = self.run_batch({"characters/zhou/default/reference.png": figure()}, {"simulated": True})
        self.assertEqual((report["result"], report["summary"]["accepted"], (self.output / "reviews.json").exists()), ("simulated", 0, False))
        self.assertIn("SIMULATED", (self.output / "report.html").read_text(encoding="utf-8"))
        place(self.batch, {}, {"simulated": "false"})
        with self.assertRaises(checks.InvalidBatch):
            accept_delivery.run(self.batch, self.output)

    def test_originals_and_official_folders_are_never_written(self):
        for output in (self.batch, self.batch / "out", self.folder, self.folder / "art_sources/x", self.folder / "ASSETS/x"):
            with self.subTest(str(output)), self.assertRaises(checks.InvalidBatch):
                accept_delivery.run(self.batch, output)

    def test_exit_codes(self):
        name = "characters/zhou/default/reference.png"
        place(self.batch, {name: figure()})
        arguments = [str(self.batch), "--output", str(self.output)]
        with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
            self.assertEqual(accept_delivery.main(arguments), 1)
            reviews = json.loads((self.output / "reviews.json").read_text(encoding="utf-8"))
            reviews["items"][name].update(status="APPROVED", reviewer="擁有者", date="2026-12-29")
            path = self.write("審核.json", json.dumps(reviews))
            for wrong in ([str(self.batch)], [*arguments, "--unknown"]):
                with self.assertRaises(SystemExit) as stopped:
                    accept_delivery.main(wrong)
                self.assertEqual(stopped.exception.code, 3, "預設的 2 代表退件")
            self.assertEqual(accept_delivery.main([*arguments, "--reviews", str(path)]), 0)
            place(self.batch, {name: np.zeros_like(figure())})
            self.assertEqual(accept_delivery.main([*arguments, "--reviews", str(path)]), 2)
            self.assertEqual(accept_delivery.main([*arguments, "--reviews", str(self.folder / "沒有.json")]), 3)
            self.assertEqual(accept_delivery.main([str(self.folder / "沒有"), "--output", str(self.output)]), 3)
            with mock.patch.object(accept_delivery, "run", side_effect=RuntimeError("中斷")):
                self.assertEqual(accept_delivery.main(arguments), 3)

    def test_the_quick_placement_equals_the_official_one(self):
        prepared = checks.Prepared.load(next(iter(checks.registered_bodies(overlays.load_sets()).values())))
        thinner = self.surprised.copy()
        thinner[200:260, 300:420, 3] = 0
        for label, pixels in {"輪廓相同": self.surprised, "輪廓不同": thinner}.items():
            with self.subTest(label):
                self.assertTrue((checks.on_canvas(pixels, prepared) == overlays.to_canvas(Image.fromarray(pixels), list(prepared.body.foot))).all())

    def test_a_wrong_overlay_fails_the_recomposition(self):
        prepared = checks.Prepared.load(next(iter(checks.registered_bodies(overlays.load_sets()).values())))
        full = overlays.to_canvas(Image.fromarray(self.surprised), list(prepared.body.foot))
        area = list(prepared.body.patch)
        patch = overlays.build_patch(prepared.canvas, full, area, prepared.face)
        good = checks.recompose(prepared, full, patch)
        self.assertLessEqual(max(good.values()), checks.RECOMPOSITION)
        self.assertGreater(checks.recompose(prepared, full, np.roll(patch, 1, axis=1))["1"], 20)
        faded = patch.copy()
        faded[..., 3] //= 2
        self.assertGreater(checks.recompose(prepared, full, faded)["1"], 20)


if __name__ == "__main__":
    unittest.main()
