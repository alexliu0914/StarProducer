"""正式基礎立繪的評估。需要 Pillow 與 numpy，缺少時的處理與 test_accept_delivery.py 相同。

正式立繪不在這個分支，因此以核准的江沐禾代替，並以合成圖製造反例。
"""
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

    import assess_base
    import delivery_checks as checks
    import overlays
    from layering import CHARACTERS
except ImportError:
    if os.environ.get("ART_REQUIRE_PILLOW"):
        raise
    raise unittest.SkipTest("未驗證：沒有 Pillow 與 numpy，略過基礎立繪的評估")

MU = overlays.ROOT / "art_sources/p13b/characters/mu/reference.png"


def proposal(path=MU) -> dict:
    """江沐禾已登記的正式座標，改寫成建議的格式。"""
    body = next(iter(checks.registered_bodies(overlays.load_sets()).values()))
    dx, dy = body.offset
    features = {}
    for name in assess_base.FEATURES:
        cx, cy, rx, ry = CHARACTERS["mu"][name]
        features[name] = {"label": name, "box": [cx - dx - rx + 7, cy - dy - ry + 3, cx - dx + rx - 7, cy - dy + ry - 3], "warp": [cx - dx, cy - dy, rx, ry]}
    return {"source": "test", "sha256": hashlib.sha256(path.read_bytes()).hexdigest(), "status": "PROPOSED", "foot": list(body.foot), "patch": list(body.patch),
            "face": [list(point) for point in body.outline], "features": features, "locked": []}


def codes(report, level):
    return [item["code"] for item in report["findings"] if item["level"] == level]


class Proposals(support.FolderCase):
    def test_the_real_proposals_are_usable_and_match_the_archive(self):
        proposals = assess_base.load_proposals()
        self.assertEqual(list(proposals), ["tang/default", "zhou/default", "yuan/growth3"])
        # 底稿在美術分支的索引裡。交付批次不在那份索引，以保存的正式驗收結果核對。
        archived = checks.known_drafts()
        report = json.loads((overlays.ROOT / "docs/images/p14l/acceptance-report.json").read_text(encoding="utf-8"))
        archived |= {item["sha256"]: f"p14l/{item['path']}" for item in report["items"]}
        for name, record in proposals.items():
            self.assertEqual(archived[record["sha256"]], record["source"], name)
            offset = assess_base.offset_of(record["foot"])
            overlays._check_face([[x + offset[0], y + offset[1]] for x, y in record["face"]], record["patch"], name)

    def test_nothing_is_registered_for_the_game(self):
        """建議不是登記。新藝人不可因此進入美術清單或表情設定。"""
        registered = checks.registered_bodies(overlays.load_sets())
        self.assertEqual(sorted(registered), ["char_mu_default_body", "char_yuan_default_body"])
        manifest = overlays.MANIFEST.read_text(encoding="utf-8")
        self.assertFalse("tang" in manifest or "zhou" in manifest or "growth3" in manifest)

    def test_wrong_files_are_refused(self):
        good = json.loads(assess_base.PROPOSALS.read_text(encoding="utf-8"))
        broken = copy.deepcopy(good)
        broken["bodies"]["tang/default"]["patch"] = [449, 208, 192, 192]
        approved = copy.deepcopy(good)
        approved["bodies"]["tang/default"]["status"] = "APPROVED"
        for text in ("{", "[]", json.dumps({"schema": 2, "bodies": {}}), json.dumps(broken), json.dumps(approved)):
            with self.subTest(text[:20]), self.assertRaises(checks.InvalidBatch):
                assess_base.load_proposals(self.write("建議.json", text))


class Assessment(support.FolderCase):
    @classmethod
    def setUpClass(cls):
        super().setUpClass()
        cls.report, _ = assess_base.assess("mu/default", MU, proposal())

    def variant(self, change):
        with Image.open(MU) as image:
            pixels = np.asarray(image).copy()
        change(pixels)
        path = self.folder / "變更.png"
        Image.fromarray(pixels).save(path, compress_level=1)
        return assess_base.assess("mu/default", path, proposal(path))[0]

    def test_an_approved_figure_is_ready_but_still_needs_a_person(self):
        self.assertEqual((self.report["base_result"], self.report["expression_result"], self.report["human_review"]), ("PASS", "READY", "PENDING"))
        self.assertEqual((codes(self.report, "ERROR"), codes(self.report, "HUMAN")), ([], ["look"]))
        self.assertEqual({value["covered_share"] for value in self.report["features"].values()}, {1.0})
        self.assertEqual({tuple(value["problems"]) for value in self.report["simulated"].values()}, {()})

    def test_the_proposal_gives_the_same_coordinates_as_the_registered_set(self):
        record = overlays.load_sets()["sets"][0]
        self.assertEqual((self.report["proposal"]["face_on_canvas"], self.report["proposal"]["patch"]), (record["face"], record["patch"]))

    def test_a_feature_at_the_silhouette_can_be_made_but_needs_a_person(self):
        """與唐心妍的遠側眼相同，五官緊貼人物輪廓。ART-OPT-006 起可以蓋滿，但每一張都要由人確認。"""
        def cut(pixels):
            pixels[:260, :462] = 0

        report = self.variant(cut)
        self.assertEqual((report["expression_result"], report["side_face"], self.report["side_face"]), ("READY_WITH_REVIEW", True, False))
        self.assertIn("side-outline", codes(report, "HUMAN"))
        self.assertNotIn("feature-uncovered", codes(report, "ERROR"))
        eye = report["features"]["eye_l"]
        self.assertEqual((eye["covered_share"], eye["touches_silhouette"]), (1.0, True))
        self.assertGreater(eye["silhouette_share"], 0)
        self.assertTrue(all(value["human_review"] and not value["problems"] for value in report["simulated"].values()))

    def test_the_old_mask_could_not_cover_that_feature(self):
        """反例：ART-OPT-003 的遮罩蓋不滿緊貼輪廓的五官，仍然會被檢查出來。"""
        with mock.patch.object(overlays, "patch_masks", overlays.silhouette_masks):
            def cut(pixels):
                pixels[:260, :462] = 0

            report = self.variant(cut)
        self.assertEqual(report["expression_result"], "NOT_READY")
        self.assertLessEqual({"feature-uncovered", "simulated-expressions"}, set(codes(report, "ERROR")))
        self.assertLess(report["features"]["eye_l"]["covered_share"], 1)

    def test_an_outline_that_misses_a_feature_is_an_error(self):
        """反例：輪廓只畫到鼻子附近。遮罩蓋得滿，但真正的表情一定會被判定為臉部以外的改變。"""
        record = proposal()
        cx, cy = record["features"]["mouth"]["warp"][:2]
        record["face"] = [[cx - 12, cy - 40], [cx + 12, cy - 40], [cx + 12, cy - 20], [cx - 12, cy - 20]]
        report, _ = assess_base.assess("mu/default", MU, record)
        self.assertEqual((report["expression_result"], codes(report, "ERROR").count("feature-outside")), ("NOT_READY", 5))

    def test_movement_removed_by_the_outline_is_not_hidden(self):
        clipped = {key: value["clipped_pixels"] for key, value in self.report["simulated"].items()}
        self.assertGreater(clipped["surprised"], 0)
        self.assertIn("clipped", codes(self.report, "WARNING"))

    def test_holes_are_reported_but_edge_noise_is_not(self):
        self.assertEqual(self.report["alpha"]["enclosed_pixels"] > 0, "enclosed" in codes(self.report, "WARNING"))

        def noise(pixels):
            pixels[900:910, 500:510, 3] = 242

        def hole(pixels):
            pixels[900:910, 500:510, 3] = 0

        before = self.report["alpha"]["enclosed_pixels"]
        self.assertEqual(self.variant(noise)["alpha"]["enclosed_pixels"], before)
        report = self.variant(hole)
        self.assertEqual((report["alpha"]["enclosed_pixels"], "enclosed" in codes(report, "WARNING")), (before + 100, True))

    def test_a_different_picture_needs_new_coordinates(self):
        with self.assertRaises(checks.InvalidBatch):
            assess_base.assess("mu/default", overlays.ROOT / "art_sources/p13b/characters/yuan/reference.png", proposal())

    def test_command_line(self):
        def run(record, *extra):
            path = self.write("建議.json", json.dumps({"schema": 1, "bodies": {"mu/default": record}}))
            with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
                return assess_base.main(["mu/default", str(MU), "--output", str(self.folder / "out"), "--proposals", str(path), *extra])

        before = MU.read_bytes()
        self.assertEqual(run(proposal()), 1 if self.report["count"]["WARNING"] else 0)
        self.assertEqual(sorted(path.name for path in (self.folder / "out").iterdir()), ["base-mu-default.jpg", "base-mu-default.json", "face-mu-default.png", "overlay-mask-mu-default.png"])
        with Image.open(self.folder / "out/face-mu-default.png") as mask:
            self.assertEqual((mask.size, int(np.asarray(mask).sum())), (checks.SIZE, self.report["coverage"]["face_pixels"]))
        self.assertEqual(run(proposal() | {"foot": [470, 1529]}), 2, "腳底與量到的不同")
        self.assertEqual(run(proposal() | {"sha256": "0" * 64}), 3)
        self.assertEqual(run(proposal(), "--output", str(self.folder / "assets/x")), 3)
        self.assertEqual(before, MU.read_bytes())


if __name__ == "__main__":
    unittest.main()
