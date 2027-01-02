"""整批美術交付的驗收。需要 Pillow 與 numpy，缺少時的處理與 test_align_expression.py 相同。圖片全部是模擬素材。"""
import contextlib
import dataclasses
import hashlib
import io
import itertools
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
    from PIL import Image, ImageFilter

    import accept_delivery
    import align_expression
    import delivery_rehearsal
    import delivery_checks as checks
    import fixed_features
    import overlays
except ImportError:
    if os.environ.get("ART_REQUIRE_PILLOW"):
        raise
    raise unittest.SkipTest("未驗證：沒有 Pillow 與 numpy，略過整批驗收的測試")

APPROVED = {name: overlays.ROOT / f"art_sources/p13b/characters/{name}/reference.png" for name in ("mu", "yuan")}


FEATURES = ["brow-left", "brow-right", "eye-left", "eye-right", "mouth"]
OK = dict.fromkeys(FEATURES, "OK")


def approve(record: dict, **changes) -> None:
    """模擬人看過每一項之後核准。只填審核表已經列出的欄位。"""
    record.update({"status": "APPROVED", "reviewer": "擁有者", "date": "2026-12-30", "checks": dict.fromkeys(record.get("checks", {}), "OK")} | changes)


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
    if information is not None or not (batch / "delivery.json").exists():
        # 每一批都必須寫明來源。沒有特別指定時當成真實素材，另有測試確認缺少時不能執行。
        (batch / "delivery.json").write_text(json.dumps(information or {"simulated": False}), encoding="utf-8")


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
        result = json.loads((checks.ROOT / "docs/images/art-opt-006/rehearsal-results.json").read_text(encoding="utf-8"))
        before = json.loads((checks.ROOT / "docs/images/art-opt-004b/rehearsal-results.json").read_text(encoding="utf-8"))
        self.assertEqual((result["unexpected"], result["aligned_ghost_worst"], result["recomposition_worst"]["ghost"]), ([], 0, 0))
        self.assertEqual({(fault["body"], fault["picture"]): fault["decision"] for fault in result["faults"]}, {(fault["body"], fault["picture"]): fault["decision"] for fault in before["faults"]}, "ART-OPT-004B 的 12 種錯誤結果相同")
        count = result["decisions"]
        self.assertIn(f"符合 {count['pass']}、需人工確認 {count['review']}、退件 {count['reject']}、無法檢查 {count['waiting']}，", (checks.ROOT / "docs/DELIVERY_ACCEPTANCE.md").read_text(encoding="utf-8"))

    def test_the_recorded_trial_uses_the_real_portraits(self):
        """唐心妍 V4 與周以辰 V1 不在 main，以提交的結果確認。表情是模擬的，因此狀態只會是模擬或退件。"""
        result = json.loads((checks.ROOT / "docs/images/art-opt-006/trial-results.json").read_text(encoding="utf-8"))
        self.assertEqual(result["unexpected"], [])
        self.assertEqual({batch["evidence"] for batch in result["batches"].values()}, {"SIMULATED"})
        rows = [(name, row) for batch in result["batches"].values() for name, row in batch["pictures"].items()]
        self.assertEqual({row["state"] for _, row in rows}, {"simulated", "rejected"})
        for name, row in rows:
            with self.subTest(name):
                if row["decision"] == "reject":
                    self.assertEqual(row["codes"], ["trial-expression"] if name.startswith("tang") else None)
                    continue
                self.assertEqual((row["ghost_after_alignment"] or 0, row["recomposition"]["ghost"], checks.recomposed(row["recomposition"])), (0, 0, True))
                self.assertEqual(list(row["confirm"]), list(checks.SIDE_CHECKS) if name.startswith("tang") else ["locked-1"])

    def test_no_known_case_leaves_a_ghost(self):
        """2026-12-30 核准的零殘影標準。盤點太久，不在 CI 執行。"""
        result = json.loads((checks.ROOT / "docs/images/art-opt-006/ghost-inventory.json").read_text(encoding="utf-8"))
        self.assertEqual((result["limit"], align_expression.CHANGED, overlays.CHANGED), ({"levels": 12, "pixels": 0}, 12, 12))
        self.assertEqual((len(result["rows"]), sum(group["flipped"] for group in result["summary"].values()), sum(group["flipped_after"] for group in result["summary"].values())), (177, 139, 0))
        for name, row in result["rows"].items():
            self.assertTrue(row["ghost"]["new"][0] == 0 or row["other_reasons"], name)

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
        return {"sha256": digest, "context": context, "status": status, "reviewer": "擁有者", "date": "2026-12-29", "note": note, "checks": dict(OK), "history": []}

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

        # 只先填了不合格，還沒填審核者就換圖。
        item = self.item(digest="e" * 64)
        item.confirm = dict(checks.FEATURE_CHECKS)
        unfinished = self.review("PENDING") | {"reviewer": "", "date": "", "checks": {"mouth": "NG"}}
        record = accept_delivery.merge_reviews([item], {item.path: unfinished})[item.path]
        self.assertEqual((record["history"][0]["checks"], record["checks"]), ({"mouth": "NG"}, dict.fromkeys(FEATURES, "")))

    def test_an_approval_never_comes_back_by_itself(self):
        """換過圖或依據之後一律重新確認。反例：較早的核准原本會蓋過後來的退件，也會讓撤回的核准復活。"""
        first, other = self.item(), self.item(digest="b" * 64)
        records = {first.path: self.review()}
        for item in (other, first):
            records = accept_delivery.merge_reviews([item], records)
            self.assertEqual(records[first.path]["status"], "PENDING")
        self.assertEqual([old["status"] for old in records[first.path]["history"]], ["APPROVED"])
        # 核准之後改變依據，人在新的依據退件，再換回原本的依據。
        changed = self.item()
        changed.context = "new"
        records = accept_delivery.merge_reviews([changed], {first.path: self.review()})
        records[first.path].update(self.review("REJECTED", context="new", note="左眉不見") | {"history": records[first.path]["history"]})
        record = accept_delivery.merge_reviews([first], records)[first.path]
        self.assertEqual((record["status"], [old["status"] for old in record["history"]]), ("PENDING", ["APPROVED", "REJECTED"]))

    def test_blanks_added_by_the_tool_are_not_a_conflict(self):
        """以 --reviews 指定舊格式的審核表，同一個指令執行第二次仍可使用。"""
        output = self.folder / "out"
        output.mkdir()
        old = {key: value for key, value in self.review("REJECTED").items() if key != "checks"}
        given = self.write("given.json", json.dumps({"schema": 1, "items": {"x.png": old}}))
        (output / "reviews.json").write_text(json.dumps({"schema": 1, "items": {"x.png": old | {"checks": dict.fromkeys(FEATURES, "")}}}), encoding="utf-8")
        self.assertEqual(accept_delivery.read_reviews(output, given)[0], {"x.png": old})
        (output / "reviews.json").write_text(json.dumps({"schema": 1, "items": {"x.png": old | {"checks": {"mouth": "NG"}}}}), encoding="utf-8")
        with self.assertRaises(checks.InvalidBatch):
            accept_delivery.read_reviews(output, given)

    def test_an_approval_ends_when_the_base_figure_changes(self):
        item = self.item()
        item.context = "new"
        self.assertEqual(accept_delivery.merge_reviews([item], {item.path: self.review(context="old")})[item.path]["status"], "PENDING")
        item.context = "old"
        self.assertEqual(accept_delivery.merge_reviews([item], {item.path: self.review(context="old")})[item.path]["status"], "APPROVED")
        body = next(iter(checks.registered_bodies(overlays.load_sets()).values()))
        moved = [dataclasses.replace(body, **change) for change in ({"foot": (1, 2)}, {"patch": (0, 0, 192, 192)}, {"face": body.face[1:]}, {"reference": APPROVED["yuan"]}, {"boxes": body.boxes[1:]}, {"locked": ("圓框眼鏡",)})]
        self.assertEqual(len({one.context() for one in [body, *moved]}), 7)
        before = body.context()
        for number in range(len(checks.RULES)):
            with self.subTest(rule=number), mock.patch.object(checks, "RULES", [*checks.RULES[:number], "changed", *checks.RULES[number + 1:]]):
                self.assertNotEqual(body.context(), before, "依舊規則核准的審核要失效")
        for name in ("BLEND", "SPREAD", "CHANGED"):
            self.assertIn(getattr(align_expression, name), checks.RULES)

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

    def test_every_feature_must_be_confirmed(self):
        """五項各自沒填、缺漏或不合格時都不能核准，自動檢查符合的圖也一樣。只看最後的結果，不看圖走過哪些檢查。"""
        item = self.item()
        item.confirm = dict(checks.FEATURE_CHECKS)
        # 說明寫死，標錯左右時才抓得到。順序與登記的五官框相同。
        self.assertEqual(checks.FEATURE_CHECKS, {"brow-left": "畫面左眉完整", "brow-right": "畫面右眉完整", "eye-left": "畫面左眼完整", "eye-right": "畫面右眼完整", "mouth": "嘴巴完整"})
        self.assertEqual((list(checks.FEATURE_CHECKS), overlays.FEATURES), (FEATURES, ("brow_l", "brow_r", "eye_l", "eye_r", "mouth")))
        self.assertEqual(accept_delivery.unanswered(item, self.review()), {})
        for decision in ("pass", "review"):
            for name in FEATURES:
                for label, answers in (("沒填", OK | {name: ""}), ("不合格", OK | {name: "NG"}), ("缺漏", {key: "OK" for key in FEATURES if key != name})):
                    review = self.review() | {"checks": answers}
                    item.decision = decision
                    with self.subTest(decision=decision, name=name, label=label):
                        self.assertEqual(accept_delivery.final_state(self.item(decision), review, False), "pending", "沒有列出確認項目的圖也不能放行")
                        with self.assertRaisesRegex(checks.InvalidBatch, f"{name}（{checks.FEATURE_CHECKS[name]}）"):
                            accept_delivery.merge_reviews([item], {item.path: review})
        for status in ("PENDING", "REJECTED"):
            kept = self.review(status) | {"checks": OK | {"mouth": "NG"}}
            self.assertEqual(accept_delivery.merge_reviews([item], {item.path: kept})[item.path], kept, "還沒核准或退件時可以留下不合格")

    def test_the_tool_never_fills_in_an_answer(self):
        """新的圖、換過的圖與舊格式的紀錄，補上的欄位都是空白。"""
        item = self.item()
        item.confirm = checks.FEATURE_CHECKS | checks.SIDE_CHECKS
        blank = dict.fromkeys(item.confirm, "")
        opinion = {key: value for key, value in self.review("PENDING", note="再看一次").items() if key != "checks"}
        for label, previous in (("新的圖", {}), ("換過的圖", {item.path: self.review(digest="b" * 64)}), ("沒有欄位的紀錄", {item.path: opinion}), ("歷史沒有欄位", {item.path: self.review(digest="b" * 64) | {"history": [opinion]}})):
            with self.subTest(label):
                record = accept_delivery.merge_reviews([item], previous)[item.path]
                self.assertEqual((record["status"], record["checks"]), ("PENDING", blank))
        partly = self.review("PENDING") | {"checks": {"mouth": "OK"}}
        self.assertEqual(accept_delivery.merge_reviews([item], {item.path: partly})[item.path]["checks"], blank | {"mouth": "OK"}, "人填過的不變")

    def test_reviews_written_before_the_features_were_asked(self):
        """ART-OPT-007A 之前的審核表仍可讀取，不會中斷，內容保留在 history，但不能當成核准。"""
        real = json.loads((checks.ROOT / "docs/images/p14a/acceptance-report.json").read_text(encoding="utf-8"))
        records = accept_delivery.load_reviews(self.write("p14a.json", json.dumps({"schema": 1, "items": {item["path"]: item["review"] for item in real["items"]}})))
        self.assertEqual(len(records), 3, "p14a 的真實紀錄")
        body = checks.registered_bodies(overlays.load_sets())["char_mu_default_body"]
        self.assertIn(FEATURES, checks.RULES)
        old_rules = [rule for rule in checks.RULES if rule != FEATURES]
        expression = self.item()
        expression.context, expression.confirm = body.context(), dict(checks.FEATURE_CHECKS)
        reference = checks.Item("characters/zhou/growth2/reference.png", "zhou/growth2", "reference", "a" * 64, context=checks.fingerprint("reference"), confirm=dict(checks.FEATURE_CHECKS))
        with mock.patch.object(checks, "RULES", old_rules):
            before = body.context()
        for (item, context), status in itertools.product(((expression, before), (reference, "")), ("APPROVED", "REJECTED")):
            approved = {key: value for key, value in self.review(status, context=context, note="意見").items() if key != "checks"}
            with self.subTest(item.path, status=status):
                record = accept_delivery.merge_reviews([item], {item.path: approved})[item.path]
                self.assertEqual((record["status"], record["checks"], [(old["status"], old["note"]) for old in record["history"]]), ("PENDING", dict.fromkeys(FEATURES, ""), [(status, "意見")]))
                self.assertEqual(accept_delivery.final_state(item, record, False), "pending")

    def test_incomplete_reviews_are_refused(self):
        cases = ["{", "[]", '{"schema":2,"items":{}}', json.dumps({"schema": 1, "items": {"x": {"status": "OK"}}}), json.dumps({"schema": 1, "items": {"x": self.review() | {"reviewer": ""}}}),
                 json.dumps({"schema": 1, "items": {"x": self.review() | {"checks": OK | {"mouth": "ok"}}}}), json.dumps({"schema": 1, "items": {"x": self.review() | {"checks": OK | {"nose": "OK"}}}}),
                 # 只有空白的審核人、先寫的 NG 或退件被後面相同的鍵蓋掉、歷史沒有審核人或格式不符。
                 json.dumps({"schema": 1, "items": {"x": self.review() | {"reviewer": " "}}}), json.dumps({"schema": 1, "items": {"x": self.review()}}).replace('"mouth"', '"mouth": "NG", "mouth"'),
                 '{"schema": 1, "items": {"x": %s, "x": %s}}' % (json.dumps(self.review("REJECTED")), json.dumps(self.review())),
                 *(json.dumps({"schema": 1, "items": {"x": self.review() | {"history": [old]}}}) for old in (self.review() | {"reviewer": ""}, "核准", None, self.review() | {"checks": None})),
                 json.dumps({"schema": 1, "items": {"x": self.review() | {"checks": OK | {"mouth": True}}}}), json.dumps({"schema": 1, "items": {"x": self.review() | {"checks": FEATURES}}})]
        for text in cases:
            with self.subTest(text), self.assertRaises(checks.InvalidBatch):
                accept_delivery.load_reviews(self.write("reviews.json", text))


class Enlarged(support.FolderCase):
    """人工確認五官時看的放大圖。畫錯位置或順序時，人會對著錯的圖填 OK。"""

    def test_every_feature_is_shown_in_the_order_of_the_questions(self):
        prepared = checks.Prepared.load(checks.registered_bodies(overlays.load_sets())["char_mu_default_body"])
        full, path = prepared.canvas.copy(), self.folder / "features.jpg"
        middles = [((left + right) // 2, (top + bottom) // 2) for left, top, right, bottom in prepared.body.boxes]
        colours = [(255, 0, 0), (0, 255, 0), (0, 0, 255), (255, 255, 0), (255, 0, 255)]
        for (x, y), colour in zip(middles, colours):
            full[y - 4:y + 4, x - 4:x + 4] = (*colour, 255)
        accept_delivery.picture_features(prepared, full, path, False)
        sheet, at = np.asarray(Image.open(path)).astype(int), 0
        width = sheet.shape[1] // 5 // 2 + 2
        for name, (left, top, right, bottom), (x, y), colour in zip(FEATURES, prepared.body.boxes, middles, colours):
            row, column = (at + y - (top - 14)) * 5, (x - (left - 14)) * 5
            with self.subTest(name):
                self.assertLess(np.abs(sheet[row, column + width * 5] - colour).max(), 30, "右欄是這個表情")
                self.assertLess(np.abs(sheet[row, column] - prepared.canvas[y, x, :3]).max(), 40, "左欄是普通")
            at += bottom - top + 28 + 4

    def test_the_head_of_a_portrait_includes_every_feature(self):
        """反例：原本以人物的中央裁切，唐心妍的馬尾讓左眉與左眼落在圖外，江沐禾的左眉也被切掉。"""
        for name in APPROVED:
            body = checks.registered_bodies(overlays.load_sets())[f"char_{name}_default_body"]
            portrait = np.asarray(Image.open(APPROVED[name]))
            for mirrored in (False, True):
                rows, columns = accept_delivery.head_area(portrait[:, ::-1] if mirrored else portrait)
                for feature, box in zip(FEATURES, body.boxes):
                    left, top, right, bottom = (value - body.offset[index % 2] for index, value in enumerate(box))
                    if mirrored:
                        left, right = checks.SIZE[0] - right, checks.SIZE[0] - left
                    with self.subTest(name, feature=feature, mirrored=mirrored):
                        self.assertTrue(columns.start <= left and right <= columns.stop and rows.start <= top and bottom <= rows.stop)
        self.assertIsNone(accept_delivery.head_area(np.zeros((40, 30, 4), np.uint8)))


class Batch(support.FolderCase):
    """以核准的江沐禾加上模擬表情跑完整個流程。每張圖要一兩秒，因此只跑一次，逐項檢查結果。"""

    @classmethod
    def setUpClass(cls):
        super().setUpClass()
        cls.mu = align_expression.approved()["mu"]
        # 模擬圖把整張臉變形，會動到瀏海。依交付規格，最後疊回固定髮絲。
        cls.hair = fixed_features.load()["mu/default"]
        cls.surprised, cls.tired = (cls.hair.restored(align_expression.expression_of(cls.mu, "mu", name)) for name in ("surprised", "tired"))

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
        self.assertEqual(found["zhou/default/smile.png"], ("waiting", "pending", {"trial-archive"}))
        self.assertEqual(found["zhou/default/reference.png"], ("review", "pending", {"base-replaced"}), "與核准試作的立繪不同")
        self.assertEqual((report["result"], report["coverage"]["missing"]), ("rejected", 180 - 2 - 6))
        for name in ("smile", "tired", "happy"):
            error = items[f"mu/default/{name}.png"]["values"]["recomposition"]
            self.assertTrue(error["outside"] == error["alpha"] == 0 and error["ghost"] == 0 and max(error[level] for level in "1248") <= checks.RECOMPOSITION)
        folder = self.output / "overlays/mu/default"
        self.assertEqual(sorted(path.stem for path in folder.iterdir()), ["patch_happy", "patch_neutral", "patch_smile", "patch_tired"])
        record = overlays.load_sets()["sets"][0]
        import build_overlays
        self.assertEqual(build_overlays.verify(record, "char_mu_default_body", folder), ([], []), "產生的覆蓋圖通過 ART-OPT-003 的整組檢查")

        page = (self.output / "report.html").read_text(encoding="utf-8")
        self.assertNotIn("<script", page)
        self.assertIn("p14 &amp; 測試", page)
        self.assertNotIn("http", page.lower().replace("https-", ""), "報告不可載入外部資源")
        for item in report["items"]:
            picture = f"images/{item['body']}/{item['name']}.jpg"
            self.assertEqual(f'src="{picture}"' in page, (self.output / picture).exists(), picture)

        # 每一張檢查過的圖都有五官的放大圖與空白的欄位，包含自動檢查符合的圖與基礎立繪。
        reviews = json.loads((self.output / "reviews.json").read_text(encoding="utf-8"))["items"]
        for name in ("mu/default/smile", "mu/default/tired", "zhou/default/reference"):
            self.assertEqual(reviews[f"characters/{name}.png"]["checks"], dict.fromkeys(FEATURES, ""))
            self.assertTrue((self.output / f"images/{name}-features.jpg").exists() and f'src="images/{name}-features.jpg"' in page, name)

        for question, label in checks.FEATURE_CHECKS.items():
            self.assertIn(f"<li>{label}（<code>{question}</code>）：尚未確認</li>", page)
        self.assertIn("畫面左眉完整、畫面右眉完整、畫面左眼完整、畫面右眼完整、嘴巴完整", page)

        # 退件的重交，其餘由人核准。
        for name in ("characters/mu/default/troubled.png", "characters/mu/default/happy.png", "characters/zhou/default/smile.png"):
            (self.batch / name).unlink()
        reviews = json.loads((self.output / "reviews.json").read_text(encoding="utf-8"))
        for review in reviews["items"].values():
            self.assertEqual(review["status"], "PENDING")
            approve(review)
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

    def test_an_automatic_pass_still_needs_every_feature(self):
        """反例：真實素材的試算圖少了一條眉毛，自動檢查仍判定符合。沒有逐項確認就不能核准，換圖後要重新確認。"""
        name = "characters/mu/default/surprised.png"
        item = self.run_batch({name: self.without_a_brow()})["items"][0]
        self.assertEqual((item["decision"], item["state"], list(item["confirm"])), ("pass", "pending", FEATURES))
        path = self.output / "reviews.json"

        def write(**changes):
            reviews = json.loads(path.read_text(encoding="utf-8"))
            approve(reviews["items"][name], **changes)
            path.write_text(json.dumps(reviews), encoding="utf-8")

        write(checks=OK | {"brow-left": "NG"})
        before = path.read_bytes()
        with self.assertRaisesRegex(checks.InvalidBatch, "brow-left（畫面左眉完整）"):
            self.run_batch({})
        self.assertEqual(path.read_bytes(), before, "人填寫的內容不可改寫")
        self.assertEqual([name for name in ("report.json", "report.html", "overlays") if (self.output / name).exists()], [], "拒絕執行時不可留下先前的報告與沒有核對過的覆蓋圖")
        self.assertTrue((self.output / "images/mu/default/surprised-features.jpg").exists(), "填寫審核表時還要看")
        write(status="REJECTED", checks=OK | {"brow-left": "NG"})
        # 換成完整的圖：先前的答案不可沿用。
        report = self.run_batch({name: self.surprised})
        review = report["items"][0]["review"]
        self.assertEqual((report["result"], review["status"], review["checks"], review["history"][0]["checks"]["brow-left"]), ("pending", "PENDING", dict.fromkeys(FEATURES, ""), "NG"))
        write()
        self.assertEqual(self.run_batch({})["result"], "accepted")
        changed = self.surprised.copy()
        changed[150, 510, 0] ^= 1
        self.assertEqual(self.run_batch({name: changed})["result"], "pending", "只差一個像素也要重新審核")

    def test_the_known_blind_spots_are_left_to_a_person(self):
        """研究時正式檢查放行的另外兩種缺陷，以模擬圖重現：右眉的上半部被切斷，右眼的上半部被切掉。"""
        yuan = align_expression.expression_of(align_expression.approved()["yuan"], "yuan", "surprised")
        report = self.run_batch({"characters/mu/default/surprised.png": self.hair.restored(self.erased(self.surprised, "mu", "brow_r", 0.5)), "characters/yuan/default/surprised.png": self.erased(yuan, "yuan", "eye_r", 0.5)})
        self.assertEqual([(item["decision"], item["state"], list(item["confirm"])) for item in report["items"]], [("pass", "pending", FEATURES)] * 2)

    def without_a_brow(self):
        return self.hair.restored(self.erased(self.surprised, "mu", "brow_l", 1))

    def erased(self, picture, name, feature, share):
        """以皮膚的顏色蓋掉一個五官，由上往下 share 的比例，邊緣漸層。"""
        body = checks.registered_bodies(overlays.load_sets())[f"char_{name}_default_body"]
        left, top, right, bottom = (value - body.offset[index % 2] for index, value in enumerate(body.boxes[overlays.FEATURES.index(feature)]))
        picture = picture.astype(np.float64)
        allowed = align_expression.inside_outline(body.outline, picture.shape[:2])
        spot = np.zeros(picture.shape[:2], np.uint8)
        spot[top - 2:round(top + (bottom - top) * share) + 2, left:right] = 255
        weight = np.asarray(Image.fromarray(spot).filter(ImageFilter.GaussianBlur(2)))[..., None] / 255 * allowed[..., None]
        picture[..., :3] = picture[..., :3] * (1 - weight) + np.median(picture[..., :3][allowed], axis=0) * weight
        return np.rint(picture).astype(np.uint8)

    def test_old_reviews_of_a_portrait_are_asked_again(self):
        """ART-OPT-007A 之前的審核表由頭到尾：基礎立繪的核准與退件都回到待審核，報告寫出先前的結果。"""
        name = "characters/zhou/growth2/reference.png"
        path = self.output / "reviews.json"
        self.run_batch({name: figure()})
        digest = json.loads(path.read_text(encoding="utf-8"))["items"][name]["sha256"]
        for status, word in (("APPROVED", "核准過"), ("REJECTED", "退件過")):
            old = {"sha256": digest, "context": "", "status": status, "reviewer": "擁有者", "date": "2026-12-29", "note": "<b>左眉不見</b>", "history": []}
            path.write_text(json.dumps({"schema": 1, "items": {name: old}}), encoding="utf-8")
            report = self.run_batch({})
            review, page = report["items"][0]["review"], (self.output / "report.html").read_text(encoding="utf-8")
            with self.subTest(status):
                self.assertEqual((report["result"], review["status"], review["checks"], review["history"][0]["status"]), ("pending", "PENDING", dict.fromkeys(FEATURES, ""), status))
                self.assertTrue(word in page and "&lt;b&gt;左眉不見&lt;/b&gt;" in page)

    def test_a_picture_replaced_during_the_run_is_refused(self):
        name = "characters/zhou/growth2/reference.png"
        place(self.batch, {name: figure()})
        process = accept_delivery.process_body

        def meanwhile(*task):
            other = figure()
            other[20, 400, 0] ^= 1
            Image.fromarray(other).save(self.batch / name)
            return process(*task)

        with mock.patch.object(accept_delivery, "process_body", meanwhile), self.assertRaisesRegex(checks.InvalidBatch, "執行期間"):
            accept_delivery.run(self.batch, self.output, workers=1)

    def test_a_new_base_figure_stops_the_expressions_drawn_on_the_old_one(self):
        other = self.mu.copy()
        other[600:700, 400:500, :3] = 30
        report = self.run_batch({"characters/mu/default/reference.png": other, "characters/mu/default/surprised.png": self.surprised})
        self.assertEqual({item["name"]: item["decision"] for item in report["items"]}, {"reference": "review", "surprised": "waiting"})

    def test_an_approved_base_must_be_reviewed_again_when_another_one_is_registered(self):
        name = "characters/zhou/growth2/reference.png"
        self.run_batch({name: figure()})
        reviews = json.loads((self.output / "reviews.json").read_text(encoding="utf-8"))
        approve(reviews["items"][name])
        (self.output / "reviews.json").write_text(json.dumps(reviews), encoding="utf-8")
        real = overlays.load_sets()

        def registered(reference):
            record = real["sets"][1]
            return real | {"sets": [record | {"id": "zhou_growth2", "bodies": {"char_zhou_growth2_body": {"reference": str(reference), "foot": [500, 1529]}}}]}

        self.assertEqual(self.run_batch({}, sets=registered(self.batch / name))["result"], "accepted", "登記的就是核准的這一張")
        self.assertEqual(self.run_batch({}, sets=registered(APPROVED["yuan"]))["result"], "pending", "登記了另一張")

    def test_a_console_without_chinese_does_not_change_the_exit_code(self):
        place(self.batch, {"characters/zhou/growth2/reference.png": np.zeros_like(figure())})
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
        self.run_batch({"characters/zhou/growth2/reference.png": figure()})
        try:
            accept_delivery.shutil.rmtree(self.output / "images")
            (self.output / "images").symlink_to(self.batch, target_is_directory=True)
        except OSError:
            self.skipTest("未驗證：不能建立符號連結")
        with self.assertRaises(checks.InvalidBatch):
            accept_delivery.run(self.batch, self.output)

    def test_reviews_written_during_the_run_are_not_overwritten(self):
        self.run_batch({"characters/zhou/growth2/reference.png": figure()})
        path = self.output / "reviews.json"

        def meanwhile(*task):
            path.write_text(path.read_text(encoding="utf-8") + "\n", encoding="utf-8")
            return process(*task)

        process = accept_delivery.process_body
        with mock.patch.object(accept_delivery, "process_body", meanwhile), self.assertRaises(checks.InvalidBatch):
            accept_delivery.run(self.batch, self.output, workers=1)
        self.assertFalse((self.output / "report.json").exists(), "沒有完成時不留下先前的報告")
        self.assertTrue(path.read_text(encoding="utf-8").endswith("\n\n"))

    def test_simulated_material_can_never_be_approved(self):
        report = self.run_batch({"characters/zhou/growth2/reference.png": figure()}, {"simulated": True})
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
        name = "characters/zhou/growth2/reference.png"
        place(self.batch, {name: figure()})
        arguments = [str(self.batch), "--output", str(self.output)]
        with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
            self.assertEqual(accept_delivery.main(arguments), 1)
            reviews = json.loads((self.output / "reviews.json").read_text(encoding="utf-8"))
            approve(reviews["items"][name])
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
        self.assertTrue(checks.recomposed(good))
        self.assertLessEqual(max(good.values()), checks.RECOMPOSITION)
        moved = checks.recompose(prepared, full, np.roll(patch, 1, axis=1))
        self.assertGreater(moved["1"], 20)
        self.assertFalse(checks.recomposed(moved))
        faded = patch.copy()
        faded[..., 3] //= 2
        weak = checks.recompose(prepared, full, faded)
        self.assertTrue(weak["1"] > 20 and weak["ghost"] > 0, "蓋不滿就會留下原本的五官")
        for name in ("outside", "alpha", "ghost"):
            self.assertFalse(checks.recomposed(good | {name: 1}), f"{name} 不允許任何像素")
        for level in ("1", "2", "4", "8"):
            self.assertFalse(checks.recomposed(good | {level: checks.RECOMPOSITION + 1}), f"第 {level} 層也要符合")


class SideFace(support.FolderCase):
    """核准試作的側臉由頭到尾。立繪以核准的江沐禾切齊左緣代替，讓左側的眉眼緊貼人物輪廓，全部是模擬素材。"""

    TROUBLED, SMILE = "characters/tang/default/troubled.png", "characters/tang/default/smile.png"

    @classmethod
    def setUpClass(cls):
        super().setUpClass()
        cls.base = align_expression.approved()["mu"].copy()
        cls.base[:260, :462] = 0
        cls.expression = align_expression.expression_of(align_expression.approved()["mu"], "mu", "surprised")
        cls.expression[..., 3] = cls.base[..., 3]
        cls.expression[cls.base[..., 3] == 0] = cls.base[cls.base[..., 3] == 0]

    def setUp(self):
        super().setUp()
        self.batch, self.output, self.archive = self.folder / "批次", self.folder / "結果", self.folder / "美術分支"
        self.batch.mkdir()
        self.archive.mkdir()
        Image.fromarray(self.base).save(self.archive / "tang.png", compress_level=1)
        body = next(iter(checks.registered_bodies(overlays.load_sets()).values()))
        dx, dy = body.offset
        boxes = dict(zip(overlays.FEATURES, body.boxes))
        base = {"source": "tang.png", "sha256": hashlib.sha256((self.archive / "tang.png").read_bytes()).hexdigest(), "foot": list(body.foot), "patch": list(body.patch), "face": [list(point) for point in body.outline],
                "features": {name: {"box": [x0 - dx, y0 - dy, x1 - dx, y1 - dy]} for name, (x0, y0, x1, y1) in boxes.items()}}
        self.trials = {"tang/default": {"approved": "2026-12-30", "expressions": ["troubled"], "base": base}}

    def run_batch(self, images, information=None, **options):
        place(self.batch, images, information)
        return accept_delivery.run(self.batch, self.output, workers=1, trials=self.trials, **{"archive": self.archive} | options)

    def item(self, report, name=TROUBLED):
        return next(item for item in report["items"] if item["path"] == name)

    def test_a_trial_expression_from_start_to_finish(self):
        report = self.run_batch({self.TROUBLED: self.expression, self.SMILE: np.roll(self.expression, 1, axis=0)}, {"simulated": False})
        item, smile = self.item(report), self.item(report, self.SMILE)
        self.assertEqual((item["decision"], item["state"], item["confirm"]), ("review", "pending", checks.FEATURE_CHECKS | checks.SIDE_CHECKS))
        self.assertIn("side-outline", [note["code"] for note in item["notes"]])
        self.assertEqual((smile["decision"], [note["code"] for note in smile["notes"] if note["level"] == "reject"]), ("reject", ["trial-expression"]), "通過 troubled 之前不收其他表情")
        self.assertEqual((report["evidence"], report["bodies"]["tang/default"]["registered"], report["bodies"]["tang/default"]["trial"]), ("REAL", False, True))
        self.assertEqual(report["coverage"]["table"]["tang/default"]["neutral"], "trial")
        self.assertEqual(sorted(path.name for path in (self.output / "overlays-TRIAL/tang/default").iterdir()), ["patch_neutral.webp", "patch_troubled.webp"])
        self.assertFalse((self.output / "overlays").exists(), "試作不可與遊戲使用的覆蓋圖放在一起")
        page = (self.output / "report.html").read_text(encoding="utf-8")
        self.assertTrue("troubled-side.jpg" in page and "TRIAL" in page and "遠側輪廓沒有色暈" in page)

        (self.batch / self.SMILE).unlink()
        path = self.output / "reviews.json"
        reviews = json.loads(path.read_text(encoding="utf-8"))
        record = reviews["items"][self.TROUBLED]
        asked = [*FEATURES, *checks.SIDE_CHECKS]
        self.assertEqual(record["checks"], dict.fromkeys(asked, ""))
        record.update(status="APPROVED", reviewer="擁有者", date="2026-12-30")
        good = dict.fromkeys(asked, "OK")
        for answers in ({}, dict.fromkeys(asked, "") | {"halo": "OK"}, good | {"ghost": "NG"}, good | {"ghost": "也許"}, dict.fromkeys(checks.SIDE_CHECKS, "OK"), dict(OK)):
            record["checks"] = answers
            path.write_text(json.dumps(reviews), encoding="utf-8")
            with self.subTest(answers=answers), self.assertRaises(checks.InvalidBatch):
                self.run_batch({})
        record["checks"] = good
        path.write_text(json.dumps(reviews), encoding="utf-8")
        self.assertEqual(self.run_batch({})["result"], "accepted")

    def test_a_shifted_side_face_leaves_no_ghost(self):
        """自動對齊之後，遠側的五官也要完整換掉。換回 ART-OPT-004 的混合方式時必須退件。"""
        shifted = np.roll(self.expression, 5, axis=1)
        report = self.run_batch({self.TROUBLED: shifted}, {"simulated": True})
        item = self.item(report)
        self.assertEqual((item["decision"], item["state"]), ("review", "simulated"))
        self.assertEqual((item["values"]["alignment"]["ghost"]["pixels"], item["values"]["recomposition"]["ghost"]), (0, 0))
        self.assertEqual(sorted(path.name for path in self.output.glob("overlays*")), ["overlays-SIMULATED"])
        self.assertFalse((self.output / "reviews.json").exists(), "模擬素材不能核准")
        with mock.patch.object(align_expression, "replacement_mask", lambda base, pixels, opacity, allowed: align_expression.blend_mask(allowed)):
            old = self.item(self.run_batch({}))
        self.assertEqual(old["decision"], "reject")
        self.assertIn("ghost", [note["code"] for note in old["notes"]])

    def test_where_a_picture_came_from_must_be_stated(self):
        """反例：漏寫 delivery.json 的模擬圖原本會被當成真實素材，而且可以核准。四位藝人都一樣。"""
        for name in (self.TROUBLED, "characters/mu/default/smile.png"):
            place(self.batch, {name: self.expression})
            (self.batch / "delivery.json").unlink()
            with self.subTest(name), self.assertRaises(checks.InvalidBatch):
                accept_delivery.run(self.batch, self.output, workers=1, trials=self.trials, archive=self.archive)
            self.assertFalse(self.output.exists())

    def test_another_portrait_is_noticed_without_the_archive(self):
        """反例：漏打 --archive 時，換過的基礎立繪原本沒有任何提示。"""
        name, other = "characters/tang/default/reference.png", self.base.copy()
        other[600:700, 400:500, :3] = 30
        for picture, expected in ((other, ["base-replaced"]), (self.archive / "tang.png", [])):
            place(self.batch, {name: picture}, {"simulated": False})
            item = self.item(accept_delivery.run(self.batch, self.output, workers=1, trials=self.trials), name)
            self.assertEqual([note["code"] for note in item["notes"] if note["code"] == "base-replaced"], expected)

    def test_a_picture_that_was_never_checked_cannot_be_approved(self):
        """反例：沒有 --archive 時表情沒有檢查過。另外標示需人工確認（與立繪相近）後，原本就能核准，並跳過側臉的逐項確認。"""
        subtle = self.base.copy()
        near = np.zeros(subtle.shape[:2], bool)
        near[150:166, 500:520] = True
        subtle[near, :3] = np.clip(subtle[near, :3].astype(int) + 8, 0, 255)
        base = Image.open(self.archive / "tang.png")
        place(self.batch, {self.TROUBLED: subtle}, {"simulated": False})
        with mock.patch.object(checks, "known_pictures", lambda: {"art/source/characters/tang-neutral-v4.png": checks.thumbnail(np.asarray(base))}):
            run = lambda: accept_delivery.run(self.batch, self.output, workers=1, trials=self.trials)
            item = self.item(run())
            self.assertLessEqual({"trial-archive", "similar-picture"}, {note["code"] for note in item["notes"]})
            self.assertEqual((item["decision"], item["state"]), ("waiting", "pending"))
            path = self.output / "reviews.json"
            reviews = json.loads(path.read_text(encoding="utf-8"))
            reviews["items"][self.TROUBLED].update(status="APPROVED", reviewer="擁有者", date="2026-12-30")
            path.write_text(json.dumps(reviews), encoding="utf-8")
            report = run()
        self.assertEqual((self.item(report)["state"], report["result"]), ("pending", "pending"))

    def test_an_approved_portrait_is_reviewed_again_when_the_trial_changes(self):
        """沒有 --archive 時，審核同樣綁定核准試作的立繪。"""
        name = "characters/tang/default/reference.png"
        place(self.batch, {name: figure()}, {"simulated": False})
        accept_delivery.run(self.batch, self.output, workers=1, trials=self.trials)
        path = self.output / "reviews.json"
        reviews = json.loads(path.read_text(encoding="utf-8"))
        self.assertTrue(reviews["items"][name]["context"])
        approve(reviews["items"][name])
        path.write_text(json.dumps(reviews), encoding="utf-8")
        self.assertEqual(accept_delivery.run(self.batch, self.output, workers=1, trials=self.trials)["result"], "accepted")
        # 舊格式的依據是立繪的校驗碼，沒有逐項確認。
        old = {key: value for key, value in reviews["items"][name].items() if key != "checks"} | {"context": self.trials["tang/default"]["base"]["sha256"]}
        path.write_text(json.dumps({"schema": 1, "items": {name: old}}), encoding="utf-8")
        self.assertEqual(self.item(accept_delivery.run(self.batch, self.output, workers=1, trials=self.trials), name)["review"]["status"], "PENDING")
        path.write_text(json.dumps(reviews), encoding="utf-8")
        self.trials["tang/default"]["base"]["sha256"] = "1" * 64
        self.assertEqual(accept_delivery.run(self.batch, self.output, workers=1, trials=self.trials)["result"], "pending")

    def test_only_the_delivered_artist_needs_a_portrait(self):
        trials = self.trials | {"zhou/default": {"approved": "2026-12-30", "expressions": ["smile"], "base": self.trials["tang/default"]["base"] | {"source": "沒有.png"}}}
        place(self.batch, {self.TROUBLED: self.expression}, {"simulated": True})
        self.assertEqual(self.item(accept_delivery.run(self.batch, self.output, workers=1, trials=trials, archive=self.archive))["decision"], "review")

    def test_a_locked_object_is_confirmed_on_every_expression(self):
        """周以辰的鏡框在臉部輪廓以內，工具無法與眼睛分開，每一張都要由人確認。"""
        self.trials["tang/default"]["base"]["locked"] = [{"label": "圓框眼鏡", "reason": "x"}]
        report = self.run_batch({self.TROUBLED: self.expression}, {"simulated": False})
        item = self.item(report)
        self.assertEqual(list(item["confirm"]), [*FEATURES, *checks.SIDE_CHECKS, "locked-1"])
        self.assertIn("locked", [note["code"] for note in item["notes"] if note["level"] == "review"])
        self.assertIn("圓框眼鏡", (self.output / "report.html").read_text(encoding="utf-8"))
        path = self.output / "reviews.json"
        reviews = json.loads(path.read_text(encoding="utf-8"))
        reviews["items"][self.TROUBLED].update(status="APPROVED", reviewer="擁有者", date="2026-12-30", checks=OK | dict.fromkeys(checks.SIDE_CHECKS, "OK"))
        path.write_text(json.dumps(reviews), encoding="utf-8")
        with self.assertRaisesRegex(checks.InvalidBatch, "locked-1"):
            self.run_batch({})

    def test_the_questions_appear_after_an_earlier_rejection(self):
        """先因校驗碼退件，修正後重跑時，審核表要補上逐項確認的欄位。"""
        place(self.batch, {self.TROUBLED: self.expression}, {"simulated": False})
        good = (self.batch / "SHA256SUMS").read_text(encoding="utf-8")
        (self.batch / "SHA256SUMS").write_text("0" * 64 + good[64:], encoding="utf-8")
        for sums, decision in ((None, "reject"), (good, "review")):
            if sums:
                (self.batch / "SHA256SUMS").write_text(sums, encoding="utf-8")
            report = accept_delivery.run(self.batch, self.output, workers=1, trials=self.trials, archive=self.archive)
            self.assertEqual(self.item(report)["decision"], decision)
        self.assertEqual(json.loads((self.output / "reviews.json").read_text(encoding="utf-8"))["items"][self.TROUBLED]["checks"], dict.fromkeys([*FEATURES, *checks.SIDE_CHECKS], ""))

    def test_the_figure_must_be_the_approved_one(self):
        place(self.batch, {self.TROUBLED: self.expression}, {"simulated": True})
        waiting = self.item(accept_delivery.run(self.batch, self.output, workers=1, trials=self.trials))
        self.assertEqual((waiting["decision"], [note["code"] for note in waiting["notes"]]), ("waiting", ["trial-archive"]))
        with self.assertRaises(overlays.InvalidSets):
            accept_delivery.run(self.batch, self.output, workers=1, trials=self.trials, archive=self.folder / "沒有")
        changed = self.base.copy()
        changed[800, 500, 0] ^= 1
        Image.fromarray(changed).save(self.archive / "tang.png", compress_level=1)
        with self.assertRaises(overlays.InvalidSets):
            accept_delivery.run(self.batch, self.output, workers=1, trials=self.trials, archive=self.archive)

    def test_colours_hidden_in_transparent_pixels_do_not_reach_the_picture(self):
        """只比較看得見的像素，但透明處的顏色在縮小後會滲進輪廓，因此各層 mipmap 都要檢查。"""
        import trial_artists
        record = trial_artists.as_set("tang/default", self.trials["tang/default"], self.archive)
        prepared = checks.Prepared.load(checks.registered_bodies({"sets": [record]})["char_tang_default_body"])
        self.assertTrue(prepared.side)
        full = checks.on_canvas(self.expression, prepared)
        area = list(prepared.body.patch)
        patch = overlays.build_patch(prepared.canvas, full, area, prepared.face)
        self.assertTrue(checks.recomposed(checks.recompose(prepared, full, patch)))
        alpha = prepared.canvas[overlays.region(area)][..., 3]
        hidden = patch.copy()
        hidden[alpha == 0, :3] = 0
        error = checks.recompose(prepared, full, hidden)
        self.assertEqual((error["1"], error["outside"], error["alpha"]), (0, 0, 0), "原尺寸看不出來")
        self.assertGreater(max(error["2"], error["4"], error["8"]), checks.RECOMPOSITION)
        self.assertFalse(checks.recomposed(error))
        soft = patch.copy()
        edge = (alpha > 60) & (alpha < 250) & ~prepared.face[overlays.region(area)]
        self.assertGreater(int(edge.sum()), 0)
        soft[edge, :3] ^= 64
        self.assertGreater(checks.recompose(prepared, full, soft)["outside"], 0, "半透明的邊緣看得見，仍然要檢查")


class Trials(support.FolderCase):
    """核准試作的登記獨立於遊戲。"""

    def test_the_registered_trials(self):
        import trial_artists
        trials = trial_artists.load()
        self.assertEqual({name: record["expressions"] for name, record in trials.items()}, {"tang/default": ["troubled"], "zhou/default": list(overlays.EXPRESSIONS[1:])})
        manifest, roster = overlays.MANIFEST.read_text(encoding="utf-8"), (overlays.ROOT / "data").glob("*.json")
        self.assertFalse("char_tang" in manifest or "char_zhou" in manifest)
        for path in roster:
            self.assertNotIn("trial_artists", path.read_text(encoding="utf-8"), path.name)

    def test_a_wrong_registration_is_refused(self):
        import trial_artists
        good = json.loads(trial_artists.TRIALS.read_text(encoding="utf-8"))
        proposals = json.loads(trial_artists.PROPOSALS.read_text(encoding="utf-8"))

        def broken(**changes):
            data = json.loads(json.dumps(good))
            data["bodies"]["tang/default"].update(changes)
            return json.dumps(data)

        for label, text in {"不是 JSON": "{", "未知版本": json.dumps(good | {"schema": 2}), "沒有核准日期": broken(approved=""), "座標改過": broken(proposal="0" * 64), "沒有表情": broken(expressions=[]),
                            "未定義的表情": broken(expressions=["laugh"]), "包含普通": broken(expressions=["neutral"]), "重複": broken(expressions=["troubled"] * 2), "多餘的欄位": broken(note="x"),
                            "沒有建議座標": json.dumps(good | {"bodies": {"new/default": good["bodies"]["tang/default"]}})}.items():
            with self.subTest(label), self.assertRaises(overlays.InvalidSets):
                trial_artists.load(self.write("試作.json", text))
        proposals["bodies"]["tang/default"]["face"][0][0] += 1
        with self.assertRaises(overlays.InvalidSets):
            trial_artists.load(proposals=self.write("建議.json", json.dumps(proposals)))
        with self.assertRaises(overlays.InvalidSets):
            trial_artists.load(manifest=self.write("清單.json", json.dumps({"assets": [{"id": "char_tang_default_body"}]})))


if __name__ == "__main__":
    unittest.main()
