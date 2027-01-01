"""表情展示原型。素材的登記與隔離只需要標準函式庫；邏輯測試以占位圖片在獨立的 Godot 專案執行。

找不到 Godot 時略過，CI 設定 ART_REQUIRE_GODOT=1 時視為失敗。
"""
import copy
import hashlib
import json
import os
import pathlib
import re
import shutil
import subprocess
import sys
import unittest
from unittest import mock


import support
import build_expression_demo as tool
from test_expression_prototype import GODOT

DEMO = tool.TEMPLATE
GAME = ("src/ui/art/art_asset.gd", "src/ui/art/art_library.gd", "src/ui/art/character_view.gd", "src/ui/design/ui_tokens.gd")


def options(path: pathlib.Path) -> dict[str, str]:
    return dict(re.findall(r'^([\w/.-]+)=(.*)$', path.read_text(encoding="utf-8"), re.M))


class Materials(support.FolderCase):
    def test_only_the_four_approved_pictures(self):
        data = tool.materials()
        tool.check_records(data)
        self.assertEqual({(figure["character"], figure["expression"], figure["version"]) for figure in data["figures"]},
                         {("mu", "surprised", "V3"), ("yuan", "determined", "V1"), ("tang", "troubled", "V4"), ("zhou", "smile", "V2")})

    def test_anything_else_is_refused(self):
        """換圖、換批次、少一位、多一位，以及審核表改成退件或有一項不合格。"""
        good = tool.materials()

        def changed(**values):
            data = copy.deepcopy(good)
            data["figures"][0].update(values)
            return data

        for label, data in (("校驗碼不同", changed(sha256="0" * 64)), ("退件的批次", changed(batch="p14a")), ("沒有審核的表情", changed(expression="smile")), ("少一位", good | {"figures": good["figures"][:3]}),
                            ("重複一位", good | {"figures": [*good["figures"][:3], good["figures"][0]]})):
            with self.subTest(label), self.assertRaises((tool.NotApproved, FileNotFoundError)):
                tool.check_records(data)
        for label, change in (("退件", {"status": "REJECTED"}), ("待審核", {"status": "PENDING"}), ("一項不合格", {"checks": {"mouth": "NG"}}), ("沒有逐項確認", {"checks": {}})):
            for figure in good["figures"]:
                source = tool.ROOT / f"docs/images/{figure['batch']}/reviews.json"
                self.write(f"docs/images/{figure['batch']}/reviews.json", source.read_bytes())
            tool.check_records(good, self.folder)
            path = self.folder / "docs/images/p14c/reviews.json"
            reviews = json.loads(path.read_text(encoding="utf-8"))
            next(iter(reviews["items"].values())).update(change)
            path.write_text(json.dumps(reviews), encoding="utf-8")
            with self.subTest(label), self.assertRaises(tool.NotApproved):
                tool.check_records(good, self.folder)

    def test_extra_files_are_refused(self):
        for name in tool.expected_files():
            self.write(name, b"x")
        self.write("art/mu_body.webp.import", b"x")
        self.write(".godot/imported/mu.ctex", b"x")
        tool.check_contents(self.folder)
        extra = self.write("art/tang-neutral-v2.png", b"x")
        with self.assertRaises(tool.NotApproved):
            tool.check_contents(self.folder)
        extra.unlink()
        (self.folder / "art/mu_body.webp").unlink()
        with self.assertRaises(tool.NotApproved):
            tool.check_contents(self.folder)

    def test_a_package_with_anything_else_is_refused(self):
        def package(names, extra=None):
            files = {}
            for name in names:
                files |= support.import_pair(name, support.ctex(), extension="fontdata" if name.endswith(".otf") else "ctex")
            return self.write("demo.pck", support.pck(files | {"project.binary": b"x"} | (extra or {})))

        names = {name for name in tool.expected_files() if name.endswith((".webp", ".otf"))}
        self.assertEqual(set(tool.check_package(package(names))), names)
        for label, wrong, extra in (("退件的立繪", names | {"art/tang-neutral-v2.png"}, None), ("缺少立繪", names - {"art/mu_body.webp"}, None), ("別的目錄的同名圖", (names - {"art/mu_body.webp"}) | {"other/mu_body.webp"}, None),
                                    ("沒有匯入的原圖", names, {"art/tang.png": support.png()}), ("遊戲資料", names, {"data/people.json": b"{}"})):
            with self.subTest(label), self.assertRaises(tool.NotApproved):
                tool.check_package(package(wrong, extra))


class Isolation(unittest.TestCase):
    """展示原型不可覆蓋遊戲，也不可碰到遊戲的存檔。"""

    def test_a_different_application(self):
        game, demo = options(tool.ROOT / "export_presets.cfg"), options(DEMO / "export_presets.cfg")
        self.assertEqual((game["package/unique_name"], demo["package/unique_name"]), ('"com.starproducer.game"', '"com.starproducer.expressiondemo"'))
        self.assertNotEqual(game["package/name"], demo["package/name"])
        self.assertEqual({demo[key] for key in ("permissions/internet", "permissions/access_network_state", "user_data_backup/allow", "architectures/armeabi-v7a")}, {"false"})
        folders = [options(path / "project.godot")["config/custom_user_dir_name"] for path in (tool.ROOT, DEMO)]
        self.assertEqual(len(set(folders)), 2, "使用者資料夾不同")

    def test_nothing_is_written_and_nothing_comes_from_the_game(self):
        """展示專案的程式不寫檔案、不連網、不使用遊戲的類別。"""
        for name in (name for name in tool.SOURCES if name.endswith(".gd")):
            text = (DEMO / name).read_text(encoding="utf-8")
            self.assertNotRegex(text, r"user://|FileAccess\.WRITE|FileAccess\.open|DirAccess|ConfigFile|HTTP|Socket|OS\.execute|res://src|SaveService|GameSession|CharacterView\.new", name)
        self.assertNotRegex((DEMO / "demo.gd").read_text(encoding="utf-8"), r"create_tween|AnimationPlayer|modulate =", "不可有轉場")

    def test_the_game_never_contains_the_demo(self):
        self.assertIn("tools/*", options(tool.ROOT / "export_presets.cfg")["exclude_filter"])
        self.assertTrue((DEMO / "project.godot").is_file(), "有自己的專案檔時，遊戲專案不會掃描這個目錄")


class Checks(unittest.TestCase):
    """畫面驗收的判斷。以小圖製造每一種毛病，確認抓得到。"""

    @classmethod
    def setUpClass(cls):
        try:
            import numpy
            sys.path.insert(0, str(support.TOOLS / "experiments"))
            import demo_acceptance
        except ImportError:
            if os.environ.get("ART_REQUIRE_PILLOW"):
                raise
            raise unittest.SkipTest("未驗證：沒有 Pillow 與 numpy，略過展示畫面的判斷") from None
        cls.np, cls.tool = numpy, demo_acceptance

    def pictures(self):
        np = self.np
        neutral = np.random.default_rng(3).integers(0, 255, (60, 60, 3), dtype=np.uint8)
        allowed = np.zeros((60, 60), bool)
        allowed[20:40, 20:40] = True
        other = neutral.copy()
        other[25:35, 25:35] = 255 - other[25:35, 25:35]
        return neutral, other, allowed

    def test_a_clean_switch_passes(self):
        neutral, other, allowed = self.pictures()
        self.assertEqual(self.tool.check_pair(neutral, other, other, neutral, allowed)[0], [])

    def test_every_fault_is_found(self):
        np = self.np
        neutral, other, allowed = self.pictures()
        half, dark, faded = other.copy(), np.zeros_like(other), ((neutral.astype(int) + other) // 2).astype(np.uint8)
        half[30:] = neutral[30:]
        skin = other.copy()
        skin[5:8, 5:8] = np.clip(skin[5:8, 5:8].astype(int) + 3, 0, 255)
        ghost = neutral.copy()
        ghost[30, 30] ^= 1
        for label, pictures, expected in (("只換了一半", (neutral, half, other, neutral), "閃動"), ("空白的影格", (neutral, dark, other, neutral), "閃動"), ("淡入淡出", (neutral, faded, other, neutral), "閃動"),
                                          ("切回後留下一個像素", (neutral, other, other, ghost), "殘影"), ("臉以外的膚色差 3 階", (neutral, skin, skin, neutral), "臉部以外"), ("覆蓋圖位移 1 像素", (neutral, np.roll(other, 1, 1), np.roll(other, 1, 1), neutral), "臉部以外"),
                                          ("沒有換", (neutral, neutral, neutral, neutral), "沒有改變")):
            with self.subTest(label):
                self.assertIn(expected, "".join(self.tool.check_pair(*pictures, allowed)[0]))
        self.assertIn("範圍", "".join(self.tool.check_pair(neutral, other, other, neutral, np.ones_like(allowed))[0]), "量測範圍算錯不可當成通過")

    def test_every_frame_of_the_automatic_switch_is_checked(self):
        neutral, other, _ = self.pictures()
        every = round(0.5 / self.tool.STEP)
        good = [other if (index + 1) // every % 2 else neutral for index in range(self.tool.FRAMES)]
        self.assertEqual(self.tool.check_sequence(good, neutral, other), [])
        blank = [*good[:5], self.np.zeros_like(other), *good[6:]]
        self.assertIn("第 5 個影格", self.tool.check_sequence(blank, neutral, other)[0])
        self.assertIn("時間不對", self.tool.check_sequence([neutral] * len(good), neutral, other)[0])

    def test_the_views_are_the_ones_on_screen(self):
        """驗收與展示原型各有一份定位，必須相同。"""
        text = (DEMO / "figure_pane.gd").read_text(encoding="utf-8")
        found = re.findall(r'Framing\.(\w+): \["[^"]+", Vector2\(([\d.]+), ([\d.]+)\), ([^\]]+)\]', text)
        self.assertEqual({name.lower(): ((float(x), float(y)), eval(zoom, {})) for name, x, y, zoom in found}, self.tool.VIEWS)


class RealBaseline(support.FolderCase):
    """真實表情另外核准的 27 個位置。只認這四張圖、這些位置與這些數值，既有的 806 個基準不受影響。"""

    # 2026-12-30 核准的內容。真實表情的核准不可改到它。
    SHARED = "9f9325bc45c037ac95bc79a08651ff3b195d55165ef3c4d22f536b840d4bcea7"

    @classmethod
    def setUpClass(cls):
        try:
            sys.path.insert(0, str(support.TOOLS / "experiments"))
            import edge_acceptance
            import real_acceptance
        except ImportError:
            if os.environ.get("ART_REQUIRE_PILLOW"):
                raise
            raise unittest.SkipTest("未驗證：沒有 Pillow 與 numpy，略過真實表情的基準") from None
        cls.edge, cls.real = edge_acceptance, real_acceptance
        cls.report = json.loads(real_acceptance.RESULTS.read_text(encoding="utf-8"))
        cls.approved = real_acceptance.load_real_baseline()

    def failures(self, change=lambda display: None):
        display = copy.deepcopy(self.report["display"])
        change(display)
        return self.real.judge(display, self.report["characters"])

    def changed(self, where, **values):
        """把一個位置的量測結果換成別的數值或別的位置。"""
        target = values.get("moved_to", where)
        def change(display):
            row = display["-".join(where.split("|")[:3])]
            found = self.edge.expand(row["anomalies"])
            value = found.pop(where)
            row["anomalies"] = self.edge.compact(found | {target: values.get("value", value)})
        return "\n".join(self.failures(change))

    def test_the_shared_baseline_is_untouched(self):
        content = self.edge.BASELINE.read_bytes().replace(b"\r\n", b"\n")
        self.assertEqual(hashlib.sha256(content).hexdigest(), self.SHARED)
        shared = self.edge.load_baseline()
        self.assertEqual((len(json.loads(content)["noise"]), len(json.loads(content)["added"])), (661, 145))
        self.assertEqual(shared["noise"]["yuan|q95|small|匯入檔|determined|核准位置|藍|上2|偏移"], 2.0, "真實圖的 2.111 只用於真實驗收")

    def test_exactly_the_approved_places(self):
        self.assertEqual(len(self.approved), 27)
        self.assertEqual({name: sum(where.startswith(name) for where in self.approved) for name in ("mu", "yuan", "tang", "zhou")}, {"mu": 1, "yuan": 9, "tang": 1, "zhou": 16})
        measured = {where: value for row in self.report["display"].values() for where, value in self.edge.expand(row["anomalies"]).items()}
        self.assertEqual({where: measured.get(where) for where in self.approved}, self.approved, "必須與量測結果逐筆相同，不可灌大")
        self.assertEqual((self.report["failures"], self.failures()), ([], []))
        self.assertEqual(self.report["figures"], {figure["character"]: figure["sha256"] for figure in tool.materials()["figures"]})

    def test_every_place_is_needed(self):
        """拿掉任何一筆，剛好就是那一筆不符。"""
        for where in self.approved:
            rest = {name: value for name, value in self.approved.items() if name != where}
            with self.subTest(where), mock.patch.object(self.real, "load_real_baseline", return_value=rest):
                found = self.failures()
                self.assertEqual((len(found), found[0].startswith(where)), (1, True))

    def test_larger_reversed_or_moved_values_fail(self):
        for where, value in self.approved.items():
            fields = where.split("|")
            moved = "|".join([*fields[:7], "左99", fields[8]])
            with self.subTest(where):
                self.assertIn(where, self.changed(where, value=round(value + (0.001 if value > 0 else -0.001), 3)), "只大 0.001 也不可通過")
                self.assertIn(where, self.changed(where, value=-value), "方向相反")
                self.assertIn(moved, self.changed(where, moved_to=moved), "同樣的數值換一個位置")
                self.assertEqual(self.changed(where, value=round(value * 0.9, 3)), "", "變小不算新的異常")

    def test_other_expressions_and_the_overlay_gain_nothing(self):
        for where, value in self.approved.items():
            fields = where.split("|")
            other = "|".join([*fields[:4], "tired", *fields[5:]])
            key = "-".join(fields[:3])
            if other not in self.edge.load_baseline()["noise"]:
                self.assertIn(other, "\n".join(self.failures(lambda display: display[key].update(anomalies=self.edge.compact(self.edge.expand(display[key]["anomalies"]) | {other: value})))))
            grown = "\n".join(self.failures(lambda display: display[key].update(grown=self.edge.compact(self.edge.expand(display[key]["grown"]) | {where: value}))))
            self.assertIn("不可當成立繪原有的雜訊" if where in self.edge.load_baseline()["noise"] else where, grown, "變成覆蓋圖新增的就不可通過")

    def test_the_simulated_acceptance_does_not_use_it(self):
        found = self.edge.verdict({"display": self.report["display"], "characters": self.report["characters"]}, self.edge.load_baseline())
        self.assertEqual({line.split(" 為 ")[0] for line in found}, set(self.approved))

    def test_general_limits_still_apply(self):
        def raise_field(field, value):
            return lambda display: next(iter(display["mu-q95-full720"]["new"].values())).update({field: value})
        for field, value in (("B", 5), ("switch", 3), ("jump", 2.1), ("offset", 1.9)):
            with self.subTest(field):
                self.assertIn(field, "\n".join(self.failures(raise_field(field, value))))

    def test_the_file_cannot_be_widened(self):
        good = json.loads(self.real.REAL_BASELINE.read_text(encoding="utf-8"))
        place = "mu|q95|full720|匯入檔|內側|藍|上4|跳動9"

        def places(**extra):
            return good | {"noise": good["noise"] | extra.pop("noise")}
        cases = {"換了一張圖": good | {"figures": good["figures"] | {"mu": {"expression": "surprised", "sha256": "0" * 64}}},
                 "1920×1080": places(noise={"mu|q95|full1080|匯入檔|內側|藍|右6|跳動11": {"10.429": ["surprised"]}}),
                 "全部表情共用": places(noise={place: {"2.167": "*"}}), "別的表情": places(noise={place: {"2.167": ["smile"]}}),
                 "別的品質": places(noise={place.replace("q95", "q98"): {"2.167": ["surprised"]}}), "未超過門檻": places(noise={place: {"1.9": ["surprised"]}}),
                 "既有基準已經涵蓋": places(noise={"yuan|q95|small|匯入檔|核准位置|藍|上2|偏移": {"2.0": ["determined"]}})}
        for label, data in cases.items():
            path = self.write("baseline.json", json.dumps(data))
            with self.subTest(label), self.assertRaises(ValueError):
                self.real.load_real_baseline(path)

    def test_nothing_writes_a_baseline(self):
        for name in ("real_acceptance.py", "demo_closeups.py"):
            self.assertNotRegex((support.TOOLS / "experiments" / name).read_text(encoding="utf-8"), r"BASELINE\.(write|open)|noise_baseline\w*\.json\"\)\.write")


class Memory(unittest.TestCase):
    """記憶體的判斷。持續增加、只增加一次與太少輪都要分得出來。"""

    def rows(self, **grow):
        base = {"texture": 60_000_000, "resources": 300, "nodes": 60, "objects": 1500, "textures": 17, "static": 60_000_000, "orphans": 0}
        return [{"label": f"第 {index + 1} 輪", **{name: value + grow.get(name, 0) * index for name, value in base.items()}} for index in range(12)]

    def test_growth_is_found(self):
        try:
            sys.path.insert(0, str(support.TOOLS / "experiments"))
            import demo_memory
        except ImportError:
            if os.environ.get("ART_REQUIRE_PILLOW"):
                raise
            self.skipTest("未驗證：沒有 Pillow 與 numpy，略過記憶體的判斷")
        self.assertEqual(demo_memory.verdict(self.rows()), [])
        for name, amount in (("texture", 4), ("resources", 1), ("nodes", 1), ("objects", 1), ("static", 1024), ("orphans", 1), ("textures", 1)):
            with self.subTest(name):
                self.assertNotEqual(demo_memory.verdict(self.rows(**{name: amount})), [])
        self.assertIn("太少", demo_memory.verdict(self.rows()[:4])[0])
        missing = [row | {"textures": 16} for row in self.rows()]
        self.assertIn("17", demo_memory.verdict(missing)[0], "背景沒有全部載入時不可當成通過")


class Logic(support.FolderCase):
    def setUp(self):
        super().setUp()
        if not GODOT.exists():
            if os.environ.get("ART_REQUIRE_GODOT"):
                self.fail(f"找不到 {GODOT}")
            self.skipTest("未驗證：沒有 Godot，略過展示原型的邏輯測試")

    def godot(self, *arguments):
        environment = {**os.environ, "XDG_DATA_HOME": str(self.folder / "user")}
        return subprocess.run([str(GODOT), "--headless", "--path", str(self.folder / "project"), *arguments], capture_output=True, text=True, encoding="utf-8", timeout=120, env=environment, check=False)

    def test_the_demo_works_without_the_real_art(self):
        project = self.folder / "project"
        project.mkdir()
        for name in (*tool.SOURCES, "logic_tests.gd"):
            shutil.copy(DEMO / name, project)
        shutil.copy(tool.FIGURE, project)
        shutil.copy(tool.FONT, project / "font.otf")
        for name in GAME:
            shutil.copy(tool.ROOT / name, project)
        self.write("project/data/art_manifest.json", (tool.ROOT / "data/art_manifest.json").read_bytes())
        listed = {record["id"]: record.get("face") for record in json.loads((tool.ROOT / "data/art_manifest.json").read_text(encoding="utf-8"))["assets"]}
        faces = {"tang": [0.4191, 0.1268, 0.102, 0.0833], "zhou": [0.4851, 0.1168, 0.102, 0.0833]}
        figures = []
        for figure in tool.materials()["figures"]:
            name = figure["character"]
            figures.append({"id": name, "name": name, "expression": figure["expression"], "label": figure["expression"], "version": figure["version"], "batch": figure["batch"], "patch": [528, 160, 192, 192],
                            "face": faces.get(name) or listed[f"char_{name}_default_body"]})
        for number, name in enumerate(sorted(name for name in tool.expected_files() if name.startswith("art/"))):
            # 附檔名是 webp，內容是 png：Godot 以附檔名選擇讀取方式，因此這裡用占位的 tres 貼圖取代。
            path = project / name
            path.parent.mkdir(exist_ok=True)
            path.with_suffix(".tres").write_text(f'[gd_resource type="GradientTexture2D" format=3]\n\n[resource]\nwidth = {8 + number}\nheight = 12\n', encoding="utf-8")
        script = (project / "demo.gd").read_text(encoding="utf-8")
        self.assertEqual(script.count("res://art/%s.webp"), 1)
        (project / "demo.gd").write_text(script.replace("res://art/%s.webp", "res://art/%s.tres"), encoding="utf-8")
        tests = (project / "logic_tests.gd").read_text(encoding="utf-8")
        (project / "logic_tests.gd").write_text(tests.replace("res://art/%s.webp", "res://art/%s.tres"), encoding="utf-8")
        description = {"schema": 1, "commit": "test", "canvas": [1136, 1704], "pivot": [0.5, 0.9635], "figures": figures,
                       "backgrounds": [{"id": name, "label": label, "colour": colour} for name, label, colour in tool.PLAIN] + [{"id": name, "label": label} for name, label in tool.SCENES]}
        self.write("project/demo.json", json.dumps(description))
        imported = self.godot("--import")
        self.assertNotRegex(imported.stdout + imported.stderr, "Parse Error|Compile Error|SCRIPT ERROR")
        result = self.godot("--script", "res://logic_tests.gd")
        self.assertRegex(result.stdout, r"邏輯測試 [1-9]\d* 項，失敗 0 項", result.stdout[-3000:] + result.stderr[-3000:])
        self.assertNotRegex(result.stderr, "SCRIPT ERROR")
        self.assertEqual(result.returncode, 0)


if __name__ == "__main__":
    unittest.main()
