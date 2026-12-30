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
OUTLINE = [[78, 78], [141, 78], [141, 141], [78, 141]]
FEATURES = {"brow_l": [90, 92, 106, 100], "brow_r": [114, 92, 130, 100], "eye_l": [90, 102, 106, 110], "eye_r": [114, 102, 130, 110], "mouth": [100, 118, 122, 128]}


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


def outline(points=OUTLINE):
    return overlays.face_mask(points, (SIZE, SIZE))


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
            "微笑以開心代替": broken(lambda d: d["expressions"][1].update(fallback="happy")), "自信以堅定代替": broken(lambda d: d["expressions"][3].update(fallback="determined")),
            "臉部輪廓超出羽化帶": broken(lambda d: d["sets"][0]["face"].append([530, 200])), "臉部輪廓不是座標": broken(lambda d: d["sets"][0].update(face=[[1, 2], [3]])),
            "有覆蓋圖但沒有普通": broken(lambda d: d["sets"][0].update(patches=["smile"])),
            "回退到不存在的表情": broken(lambda d: d["expressions"][1].update(fallback="crying")), "普通也有回退": broken(lambda d: d["expressions"][0].update(fallback="smile")),
            "沒有對齊格線": broken(lambda d: d["sets"][0].update(patch=[529, 160, 192, 192])), "超出畫布": broken(lambda d: d["sets"][0].update(patch=[1040, 160, 192, 192])),
            "沒有包含臉部": broken(lambda d: d["sets"][0].update(patch=[528, 192, 192, 96])), "不在清單的服裝": broken(lambda d: d["sets"][0]["bodies"].update(nobody={"reference": "", "foot": [0, 0]})),
            "同一套服裝屬於兩組": broken(lambda d: d["sets"][1]["bodies"].update({mu: d["sets"][0]["bodies"][mu]})),
            "未定義的覆蓋圖": broken(lambda d: d["sets"][0].update(patches=["neutral", "crying"])), "同時是覆蓋圖與整張": broken(lambda d: d["sets"][0].update(patches=["neutral", "tired"], full={mu: ["tired"]})),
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


class Mirror(unittest.TestCase):
    """以水平翻轉製作朝左的立繪時，覆蓋圖與座標必須一起翻轉。"""

    def test_flipping_everything_is_exact_and_flipping_half_is_not(self):
        record = overlays.load_sets()["sets"][0]
        source, area = next(iter(record["bodies"].values())), record["patch"]
        width = overlays.CANVAS[0]
        flipped_area = [width - area[0] - area[2], *area[1:]]
        self.assertEqual([value % overlays.GRID for value in flipped_area], [0] * 4)
        with Image.open(overlays.ROOT / source["reference"]) as image:
            base = overlays.to_canvas(image, source["foot"])
            flipped = overlays.to_canvas(image.transpose(Image.Transpose.FLIP_LEFT_RIGHT), [image.width - source["foot"][0], source["foot"][1]])
        self.assertTrue((flipped == base[:, ::-1]).all())
        face = overlays.face_mask(record["face"], base.shape[:2])
        full = overlay_acceptance.expression_of(base, "mu", "surprised", face)
        patch, mirrored = overlays.build_patch(base, full, area), overlays.build_patch(flipped, full[:, ::-1], flipped_area)
        # 透明處的顏色取自最近的像素，距離相同時的選擇與方向有關，因此只比較看得見的像素。
        seen = base[overlays.region(area)][:, ::-1, 3] >= overlays.BORDER_ALPHA
        self.assertTrue((mirrored[seen] == patch[:, ::-1][seen]).all() and (mirrored[..., 3] == patch[:, ::-1, 3]).all())
        self.assertEqual(overlays.difference(overlays.compose(flipped, mirrored, flipped_area), overlays.compose(base, patch, area)[:, ::-1])[flipped[..., 3] >= overlays.BORDER_ALPHA].max(), 0)
        self.assertGreater(overlays.difference(overlays.compose(flipped, patch, area), full[:, ::-1]).max(), 100, "反例：只翻立繪")

    def test_real_accessories_are_outside_the_face(self):
        """以核准的江沐禾確認輪廓避開耳環，不只是合成圖。"""
        record = overlays.load_sets()["sets"][0]
        base = np.asarray(Image.open(overlays.ROOT / "assets/art/characters/mu/default/body.webp").convert("RGBA"))
        full = base.copy()
        full[260:280, 682:693, :3] = full[300:320, 682:693, :3]
        check = overlays.check_expression(base, full, record["patch"], overlays.face_mask(record["face"], base.shape[:2]))
        self.assertEqual(codes(check), {"outside-change"})


class Checks(unittest.TestCase):
    def check(self, full):
        return overlays.check_expression(body(), full, AREA, outline())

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
        everything = np.ones((SIZE, SIZE), bool)
        self.assertGreater(overlays.check_expression(body(), two, AREA, everything).values["changed_area"][2], width, "兩處改變取聯集")
        self.assertIsNone(self.check(body()).values["changed_area"])
        faint = body()
        faint[FACE][..., :3] += 5
        self.assertIsNone(self.check(faint).values["changed_area"], "低於門檻的雜訊不算")
        random = np.random.default_rng(3)
        for _ in range(50):
            changed = np.zeros((1704, 1136), bool)
            x, y = random.integers(100, 800, 2)
            changed[y:y + random.integers(20, 160), x:x + random.integers(20, 160)] = True
            area = overlays.suggest_area(changed)
            weight = overlays.patch_masks(np.zeros((area[3], area[2]), np.uint8))[1]
            self.assertTrue((weight[changed[overlays.region(area)]] == 255).all(), "照建議的範圍製作時，改變的像素都要蓋滿")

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

    def test_accessories_inside_the_patch_are_not_part_of_the_face(self):
        """反例：耳環、瀏海與領口都在覆蓋範圍內，但不可以隨表情改變。"""
        for label, spot in {"耳環": np.s_[120:126, 142:148], "瀏海": np.s_[72:76, 90:130], "領口": np.s_[150:156, 100:120]}.items():
            full = expression()
            full[spot][..., :3] = 20
            with self.subTest(label):
                self.assertEqual(codes(self.check(full)), {"outside-change"})
                self.assertEqual(build_overlays.outcome(self.check(full)), "rejected")

    def test_faint_drift_beside_the_face_is_rejected_and_never_drawn(self):
        """反例：只有覆蓋圖內的頭髮與配件差 12 階。每個像素都不算改變，整張平均也看不出來。"""
        full = expression()
        beside = np.zeros((SIZE, SIZE), bool)
        beside[66:76, 66:158] = True
        beside &= ~outline()
        full[..., :3][beside] += 12
        check = self.check(full)
        self.assertEqual((check.values["outside_pixels"], codes(check)), (0, {"outside-change"}))
        self.assertLess(check.values["outside_mean"], overlays.LIMITS["outside_mean"])
        result = overlays.compose(body(), overlays.build_patch(body(), full, AREA, outline()), AREA)
        self.assertTrue((result[~outline()] == body()[~outline()]).all())

    def test_faint_drift_over_the_whole_figure_is_rejected(self):
        for levels, allowed in ((1, True), (3, False), (11, False)):
            full = expression()
            rest = ~outline()
            full[..., :3][rest] += levels
            with self.subTest(levels):
                self.assertEqual("outside-change" not in codes(self.check(full)), allowed)

    def test_features_must_be_fully_covered(self):
        near_edge = body()
        near_edge[100:120, 50:60, :3] += 60
        self.assertIn("show-through", codes(overlays.check_expression(body(), near_edge, AREA, outline([[49, 90], [130, 90], [130, 130], [49, 130]]))))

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

    def test_the_silhouette_comes_from_the_figure(self):
        """遮罩不看輪廓，顏色一直畫到邊緣。半透明的髮絲不會變粗，因為輸出的 Alpha 一律是立繪的。"""
        alpha = np.full((96, 96), 255, np.uint8)
        alpha[:, 60:] = 0
        soft = overlays.patch_masks(alpha)[1]
        self.assertTrue((soft == overlays.patch_masks(np.full((96, 96), 255, np.uint8))[1]).all())
        self.assertTrue((soft[:overlays.INSET] == 0).all() and (soft[:, -overlays.INSET:] == 0).all() and (soft[overlays.REACH:-overlays.REACH, overlays.REACH:-overlays.REACH] == 255).all())
        full = expression()
        full[..., 3] = 255
        self.assertTrue((overlays.compose(body(), overlays.build_patch(body(), full, AREA, outline()), AREA)[..., 3] == body()[..., 3]).all())

    def test_the_old_mask_still_finds_the_silhouette(self):
        """ART-OPT-003 的遮罩只用來找出碰到輪廓的五官。換成新遮罩時，側臉就不會再提醒人工審查。"""
        alpha = np.full((96, 96), 255, np.uint8)
        alpha[:, 60:] = 0
        hard, soft = overlays.silhouette_masks(alpha)
        self.assertTrue((hard[:, 56:] == 0).all() and (soft[:, 56:] == 0).all())
        self.assertTrue((hard[40, 20:55] == 255).all() and soft[40, 40] == 255)
        self.assertTrue((overlays.patch_masks(alpha)[1][40, 56:70] == 255).all())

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


class Verdict(unittest.TestCase):
    """驗收的每一項都必須真的有作用。以記錄下來的結果逐項改壞。"""

    def test_every_item_is_enforced(self):
        report = json.loads((overlay_acceptance.EVIDENCE / "acceptance-results.json").read_text(encoding="utf-8"))
        self.assertEqual(overlay_acceptance.verdict(report), [])
        plain = next(key for key in report["display"] if "-lossless-" in key)
        q95 = next(key for key in report["display"] if "-q95-" in key)

        def broken(change):
            data = copy.deepcopy(report)
            change(data)
            return data

        def flicker(data):
            data["display"][q95]["switch"] = {name: [0, 0, 0] for name in data["display"][q95]["switch"]}

        cases = {
            "A 畫質": lambda d: d["A"]["mu"].update(psnr=39.9), "A 透明度": lambda d: d["A"]["yuan"].update(alpha=1),
            "A 反例失效": lambda d: d.update(A_broken=d["A"]), "檢查": lambda d: d["checks"]["mu-smile"].update(problems=["silhouette"]),
            "無損的 B": lambda d: d["display"][plain]["B"].update({"smile-white": [3, 0]}),
            "逐色版跳動": lambda d: d["display"][plain]["C"].update({"smile-white": [0, 0, 2.1, 0]}), "逐色版偏移": lambda d: d["display"][plain]["C"].update({"smile-white": [0, 0, 0, 1.9]}),
            "分兩次繪製的反例失效": lambda d: d["display"][q95]["fade"]["50"].update(twice=0),
            "B": lambda d: d["display"][q95]["B"].update({"smile-white": [5, 0]}), "變暗": lambda d: d["display"][q95].update(dim=9),
            "跳動": lambda d: d["display"][q95]["C"].update({"smile-white": [2.1, 0, 0, 0]}), "偏移": lambda d: d["display"][q95]["C"].update({"smile-white": [0, 1.9, 0, 0]}),
            "切換": lambda d: d["display"][q95]["switch"].update({"smile-patch": [0, 0, 3]}), "切換反例失效": flicker,
        } | {f"反例 {name}": lambda d, name=name: [value["broken"].update({name: {"B": 0, "jump": 0, "offset": 0, "channel_jump": 0, "channel_offset": 0}}) for value in d["display"].values()] for name in overlay_acceptance.CAUGHT_BY}
        for label, change in cases.items():
            with self.subTest(label):
                self.assertTrue(overlay_acceptance.verdict(broken(change)))


class Channels(unittest.TestCase):
    def test_opposite_colour_changes_do_not_cancel(self):
        """反例：紅升綠降。平均後是 0，逐色版量才看得到。"""
        change = np.zeros((160, 160, 3))
        change[16:144, 16:144] = overlay_acceptance.CHROMA
        jump, offset, channel_jump, channel_offset = overlay_acceptance.all_edge_scores(change, np.ones((160, 160), bool), 1.0)
        self.assertEqual((jump, offset, channel_jump, channel_offset), (0, 0, 6, 6))


class Sharing(unittest.TestCase):
    def test_only_outfits_with_the_same_head_may_share(self):
        other = body()
        other[186:, :, :3] = (200, 30, 30)
        self.assertEqual(overlays.check_sharing(body(), other, AREA).problems, [], "只有衣服不同")
        headset = other.copy()
        headset[120:126, 60:110, :3] = 10
        self.assertEqual(codes(overlays.check_sharing(body(), headset, AREA)), {"face-differs"})
        earring = other.copy()
        earring[120:126, 142:148, :3] = 255
        check = overlays.check_sharing(body(), earring, AREA)
        self.assertEqual(codes(check), {"face-differs"}, "很小的配件")
        self.assertLess(check.values["ring_mean"], overlays.LIMITS["ring_mean"], "平均值看不出來，因此要另外計數")
        pale = other.copy()
        pale[120:126, 142:148, :3] += 12
        self.assertEqual(codes(overlays.check_sharing(body(), pale, AREA)), {"face-differs"}, "與膚色或髮色相近的配件")
        edge = other.copy()
        edge[60:160, 48, :3] = 255
        self.assertEqual(codes(overlays.check_sharing(body(), edge, AREA)), {"face-differs"}, "遮罩為 0 的邊緣，縮小顯示時仍會混進來")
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
        self.record = {"id": "test", "patch": AREA, "face": OUTLINE, "features": FEATURES, "patches": [], "full": {},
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

    def test_a_delivered_neutral_must_be_the_approved_figure(self):
        self.deliver(neutral=body(), smile=expression())
        self.assertEqual(build_overlays.build(self.record, "first", self.source, self.output)["expressions"]["neutral"]["outcome"], "patch")
        self.deliver(neutral=expression(5))
        found = build_overlays.build(self.record, "first", self.source, self.output)["expressions"]["neutral"]
        self.assertEqual((found["outcome"], [item["code"] for item in found["problems"]]), ("rejected", ["neutral-differs"]))
        self.assertEqual(list(self.output.glob("*.webp")), [], "缺少 neutral 的一組不能使用，其他表情也不輸出")

    def test_a_finished_set_is_checked_as_a_whole(self):
        def codes_of():
            return sorted({problem.code for problem in build_overlays.verify(self.record, "first", self.output)[0]})

        self.output.mkdir()
        self.assertEqual(codes_of(), [], "一張覆蓋圖都沒有時，顯示原始立繪")
        self.deliver(smile=expression())
        build_overlays.build(self.record, "first", self.source, self.output)
        self.assertEqual(codes_of(), [])
        neutral, smile = (self.output / f"patch_{name}.webp" for name in ("neutral", "smile"))
        good, pixels = neutral.read_bytes(), np.asarray(Image.open(neutral)).copy()
        neutral.unlink()
        self.assertEqual(codes_of(), ["neutral-missing"])
        neutral.write_bytes(smile.read_bytes())
        self.assertEqual(codes_of(), ["neutral-differs"])
        Image.fromarray(pixels).save(neutral, "WEBP", quality=80)
        self.assertIn("lossy", codes_of())
        neutral.write_bytes(good[:40])
        self.assertIn("unreadable", codes_of())
        neutral.write_bytes(good)
        # 一般的重新存檔會改掉遮罩外的顏色。畫面上看不到，但縮小顯示時會混進羽化帶。
        hidden = pixels.copy()
        self.assertTrue((hidden[..., 3] == 0).any())
        hidden[hidden[..., 3] == 0, :3] = 255
        Image.fromarray(hidden).save(neutral, "WEBP", lossless=True, exact=True)
        self.assertEqual(codes_of(), ["neutral-differs"])
        neutral.write_bytes(good)
        for code, change in {"mask": np.s_[5:9, 5:9, 3], "outside-change": np.s_[14:18, 60:64, 0]}.items():
            broken = np.asarray(Image.open(self.output / "patch_smile.webp")).copy()
            broken[change] = broken[change] // 2 + 1
            Image.fromarray(broken).save(smile, "WEBP", lossless=True, exact=True)
            with self.subTest(code):
                self.assertEqual(codes_of(), [code])
            build_overlays.build(self.record, "first", self.source, self.output)

    def test_a_face_that_touches_the_outline_is_checked_like_the_build(self):
        """與許知遠的下巴相同：臉部碰到輪廓，但那裡沒有五官。輪廓旁不可改變，也不需要人工審查。"""
        self.record["face"] = [[84, 84], [136, 84], [136, 207], [84, 207]]
        self.record["patch"] = [48, 48, 128, 176]
        del self.record["bodies"]["second"]
        self.deliver(smile=expression())
        build_overlays.build(self.record, "first", self.source, self.output)
        path = self.output / "patch_smile.webp"
        good = np.asarray(Image.open(path)).copy()
        self.assertEqual(build_overlays.verify(self.record, "first", self.output), ([], []))
        near = (overlays.silhouette_weight(body(), self.record["patch"]) < 255) & overlays.face_mask(self.record["face"], (SIZE, SIZE)) & (body()[..., 3] >= overlays.BORDER_ALPHA)
        near = near[overlays.region(self.record["patch"])]
        self.assertGreater(int(near.sum()), 0)
        for code, change in (("show-through", 60), ("outline-colour", 11)):
            broken = good.copy()
            broken[near, :3] += np.uint8(change)
            Image.fromarray(broken).save(path, "WEBP", lossless=True, exact=True)
            with self.subTest(code):
                self.assertIn(code, [problem.code for problem in build_overlays.verify(self.record, "first", self.output)[0]])

    def test_a_feature_on_the_silhouette_always_needs_a_person(self):
        """側臉：五官碰到輪廓時可以製作，但每一張都要由人確認，結束碼不可為 0。"""
        self.record["features"] = FEATURES | {"mouth": [100, 190, 122, 206]}
        self.record["face"] = [[84, 84], [136, 84], [136, 207], [84, 207]]
        self.record["patch"] = [48, 48, 128, 176]
        del self.record["bodies"]["second"]
        self.deliver(smile=expression())
        report = build_overlays.build(self.record, "first", self.source, self.output)
        self.assertEqual({name: item.get("human_review") for name, item in report["expressions"].items() if item["outcome"] == "patch"}, {"neutral": False, "smile": True})
        self.assertIn("必須由人放大確認", build_overlays.render(report))
        self.assertEqual(build_overlays.verify(self.record, "first", self.output), ([], ["smile"]))
        with mock.patch.object(overlays, "load_sets", lambda: {"sets": [self.record]}), contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(build_overlays.main(["test", "--source", str(self.source), "--output", str(self.output)]), 1)
            self.assertEqual(build_overlays.main(["test", "--verify", str(self.output)]), 1)

    def test_files_that_would_be_skipped_are_problems(self):
        """副檔名或大小寫不同、多一層目錄時，若只看 patch_*.webp 就會誤判為完整。"""
        for name in ("patch_smile.png", "patch_Smile.webp", "patch_smile.WEBP", "patch_laugh.webp", "mu_default/patch_smile.webp"):
            with self.subTest(name):
                folder = self.folder / f"整組 {name.replace('/', ' ')}"
                (folder / name).parent.mkdir(parents=True)
                (folder / name).write_bytes(support.png())
                self.assertIn("unknown-file", [problem.code for problem in build_overlays.verify(self.record, "first", folder)[0]])
        self.output.mkdir()
        self.assertEqual([problem.code for problem in build_overlays.verify(self.record | {"patches": ["neutral", "smile"]}, "first", self.output)[0]], ["not-registered"])

    def test_a_finished_set_cannot_be_used_by_a_different_outfit(self):
        self.deliver(smile=expression())
        build_overlays.build(self.record, "first", self.source, self.output)
        headset = self.clothes()
        headset[120:126, 60:110, :3] = 10
        Image.fromarray(headset).save(self.folder / "other.png")
        self.assertIn("face-differs", [problem.code for problem in build_overlays.verify(self.record, "first", self.output)[0]])

    def test_each_outfit_keeps_its_own_size(self):
        wide = np.zeros((SIZE, SIZE + 20, 4), np.uint8)
        wide[:, :SIZE] = self.clothes()
        Image.fromarray(wide).save(self.folder / "other.png")
        self.deliver(smile=expression())
        with mock.patch.object(overlays, "to_canvas", lambda image, foot: np.asarray(image)[:, :SIZE]):
            report = build_overlays.build(self.record, "first", self.source, self.output)
        self.assertEqual((report["expressions"]["smile"]["outcome"], report["sharing"]["second"]["usable"]), ("patch", True))

    def test_the_readable_report_lists_faint_changes(self):
        full = expression()
        full[186:200, 100:120, :3] += 5
        self.deliver(smile=full)
        row = next(line for line in build_overlays.render(build_overlays.build(self.record, "first", self.source, self.output)).splitlines() if line.startswith("|smile|"))
        self.assertIn("／5.0|", row)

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
            self.assertEqual(build_overlays.main(["test", "--verify", str(self.output)]), 0)
            (self.output / "patch_neutral.webp").unlink()
            self.assertEqual(build_overlays.main(["test", "--verify", str(self.output)]), 1)
            for wrong in ([*arguments, "--verify", str(self.output)], ["test"], arguments[:3]):
                with self.assertRaises(SystemExit):
                    build_overlays.main(wrong)


if __name__ == "__main__":
    unittest.main()
