import contextlib
import copy
import io
import json
import unittest

import support
import analyze_apk
import check_art_budget
from check_art_budget import BUDGET, InvalidBudget, check_audit, check_package, load_budget, mismatches, source_checksums
from packages import read_package

SOURCE = support.png(6, 6)
SOURCES = {support.hashlib.sha256(SOURCE).hexdigest(): "art/source/events/末班車前的搭檔.png"}


def package(files, **options):
    return analyze_apk.summarize(read_package(support.apk(files, **options)), "")


def codes(findings, level="ERROR"):
    return [finding.code for finding in findings if finding.level == level]


class Budget(support.FolderCase):
    def test_the_project_budget_is_valid(self):
        budget = load_budget()
        self.assertEqual(len(source_checksums(budget)), 79)

    def test_rejects_invalid_settings(self):
        good = json.loads(BUDGET.read_text(encoding="utf-8"))

        def broken(change):
            budget = copy.deepcopy(good)
            change(budget)
            return json.dumps(budget)

        cases = {
            "不是 JSON": "{", "最外層是陣列": "[]", "未知版本": broken(lambda b: b.update(schema=2)),
            "未知欄位": broken(lambda b: b.update(extra=1)), "缺少欄位": broken(lambda b: b.pop("isolation")),
            "負的容量": broken(lambda b: b["kinds"][0].update(max_kib=-1)), "零": broken(lambda b: b["kinds"][0].update(max_kib=0)),
            "布林值": broken(lambda b: b["kinds"][0].update(max_kib=True)), "文字容量": broken(lambda b: b["kinds"][0].update(max_kib="500")),
            "匯入設定是文字": broken(lambda b: b["kinds"][0]["import"].update({"compress/mode": "lossy"})),
            "缺少專案設定": broken(lambda b: b.pop("project_settings")),
            "尺寸只有一個數": broken(lambda b: b["kinds"][0].update(max_size=[100])), "沒有路徑": broken(lambda b: b["kinds"][0].update(paths=[])),
            "重複的種類": broken(lambda b: b["kinds"].append(b["kinds"][0])), "沒有種類": broken(lambda b: b.update(kinds=[])),
            "階段不存在": broken(lambda b: b["package"].update(stage="none")), "容量沒有遞增": broken(lambda b: b["package"].update(warning_mib=50)),
            "目錄沒有斜線": broken(lambda b: b["isolation"].update(game_roots=["assets"])),
        }
        for label, text in cases.items():
            with self.subTest(label), self.assertRaises(InvalidBudget):
                load_budget(self.write("budget.json", text))
        with self.assertRaises(InvalidBudget):
            load_budget(self.folder / "沒有這個檔案.json")

    def test_a_single_figure_may_only_raise_its_quality(self):
        """2026-12-30 核准：預設 0.95，臉部未達 40 dB 才可調高，而且必須是達標的最低品質。"""
        good = json.loads(BUDGET.read_text(encoding="utf-8"))
        zhou, tang = "assets/art/characters/zhou/default/body", "assets/art/characters/tang/default/body"
        self.assertEqual([(record["path"], record["quality"]) for record in load_budget()["body_quality"]], [(zhou, 0.98)])
        self.assertEqual(source_checksums(load_budget())[good["body_quality"][0]["sha256"]], good["body_quality"][0]["source"])

        def with_record(**changes):
            budget = copy.deepcopy(good)
            budget["body_quality"][0].update(changes)
            return json.dumps(budget)

        cases = {
            "替已達標的唐心妍降低品質": with_record(path=tang, quality=0.90, face_db={"0.90": 40.8}),
            "與預設相同": with_record(quality=0.95, face_db={"0.95": 40.1}),
            "已達標卻調高": with_record(path=tang, quality=0.96, face_db={"0.95": 43.7, "0.96": 44.4}),
            "不是最低的品質": with_record(quality=0.99, face_db={"0.95": 39.2, "0.96": 39.6, "0.97": 39.8, "0.98": 40.05, "0.99": 40.1}),
            "仍未達標": with_record(quality=0.96, face_db={"0.95": 39.2, "0.96": 39.6}),
            "跳過中間的量測": with_record(face_db={"0.95": 39.2, "0.98": 40.05}),
            "超過最高品質": with_record(quality=1.01), "不是立繪": with_record(path="assets/art/backgrounds/office"),
            "沒有核准日期": with_record(approved=""), "不存在的日期": with_record(approved="2026-99-99"), "沒有校驗碼": with_record(sha256=""), "不是十六進位": with_record(sha256="z" * 64), "沒有來源": with_record(source=""),
            "無法比較的數值": with_record(quality=0.96, face_db={"0.95": float("nan"), "0.96": 44.4}), "跳出目錄": with_record(path="assets/art/characters/../characters/zhou/default/body"), "未知欄位": with_record(note="x"),
            "重複": json.dumps(good | {"body_quality": good["body_quality"] * 2}),
        }
        for label, text in cases.items():
            with self.subTest(label), self.assertRaises(InvalidBudget):
                load_budget(self.write("budget.json", text))

    def test_the_raised_quality_applies_to_that_figure_only(self):
        budget = load_budget()
        kind = next(kind for kind in budget["kinds"] if kind["id"] == "character_body")
        for path, quality in (("assets/art/characters/zhou/default/body.webp", 0.98), ("assets/art/characters/mu/default/body.webp", 0.95), ("assets/art/characters/zhou/growth2/body.webp", 0.95)):
            with self.subTest(path):
                self.assertEqual(check_art_budget.expected_import(path, kind, budget)["compress/lossy_quality"], quality)
        self.assertEqual(kind["import"]["compress/lossy_quality"], 0.95, "共用的設定沒有被改掉")

    def test_missing_source_checksums_stop_the_check(self):
        with self.assertRaises(InvalidBudget):
            source_checksums(load_budget(), self.folder)


class PackageRules(unittest.TestCase):
    def check(self, files, **options):
        return check_package(package(files, **options), load_budget(), SOURCES)

    def test_a_clean_package_has_no_errors(self):
        files = support.import_pair("assets/art/backgrounds/office.webp", support.ctex()) | {"data/story.json": b"{}", "project.binary": b"x"}
        self.assertEqual(self.check(files), [])

    def test_original_drawings_are_errors_wherever_they_hide(self):
        cases = {
            "原始 PNG 改名放在資料目錄": ({"data/blob.bin": SOURCE}, "source-in-package"),
            "未匯入的 PNG": ({"assets/art/backgrounds/new.png": support.png()}, "raw-image-in-package"),
            "大寫副檔名": ({"assets/NEW.PNG": support.png()}, "raw-image-in-package"),
            "分層檔": ({"assets/mu.psd": b"8BPS"}, "raw-image-in-package"),
            "匯入了備份目錄的底稿": (support.import_pair("art_sources/p13b/backgrounds/title.png", support.ctex()), "outside-game-roots"),
            "以草稿原名匯入": (support.import_pair("assets/art/backgrounds/末班車前的搭檔.webp", support.ctex()), "source-in-package"),
            "以 Image 匯入，原圖完整保留": (support.import_pair("src/草稿.png", b"GDIM\x03\0\0\0png" + SOURCE, "image"), "raw-image-in-package"),
            "同上，放在 assets": (support.import_pair("assets/art/backgrounds/office.png", b"GDIM" + SOURCE, "image"), "raw-image-in-package"),
            "放在程式目錄的貼圖": (support.import_pair("src/x.webp", support.ctex()), "outside-game-roots"),
            "放在資料目錄的 SVG": (support.import_pair("data/x.svg", support.ctex()), "outside-game-roots"),
            "工具與文件": ({"docs/note.txt": b"x"}, "outside-game-roots"),
            "藏在巢狀封裝": ({"assets/more.pck": support.pck({"a.png": SOURCE})}, "source-in-package"),
            "來源不明的貼圖": ({".godot/imported/x.ctex": support.ctex()}, "untraceable-texture"),
            "損壞的貼圖": (support.import_pair("assets/art/backgrounds/office.webp", b"GST2"), "broken-asset"),
        }
        for label, (files, expected) in cases.items():
            with self.subTest(label):
                self.assertIn(expected, codes(self.check(files)))
        self.assertIn("source-in-package", codes(self.check({}, extra={"res/raw/a.png": SOURCE})))

    def test_an_incomplete_directory_is_an_error(self):
        self.assertEqual(codes(self.check({}, listing=False)), ["unverifiable"])

    def test_total_size_only_warns(self):
        report = package({})
        for size, expected in ((100, []), (101, ["over-stage"]), (401, ["capacity"]), (501, ["reassess"])):
            findings = check_package(report | {"size": size * 1024 * 1024}, load_budget(), {})
            self.assertEqual((codes(findings), codes(findings, "WARNING")), ([], expected))


class ArchivedDrafts(unittest.TestCase):
    def test_every_archived_draft_is_known(self):
        """美術分支 7577e0a 的 79 張底稿。以下是 2026-12-29 新增的。"""
        lines = (support.TOOLS / "source_archive.sha256").read_text(encoding="utf-8").splitlines()
        self.assertEqual((len(lines), len({line.split("  ")[0] for line in lines})), (79, 79))
        for name in ("expressions/dialogue-four-v2.png", "expressions/dialogue-four-v3.png", "characters/tang-neutral-v2.png",
                     "characters/tang-neutral-v3.png", "characters/tang-neutral-v4.png", "characters/zhou-neutral-v1.png", "expressions/mu-surprised-v1.png", "expressions/mu-surprised-study-v2.png", "expressions/mu-surprised-study-v3.png"):
            digest = next(line.split("  ")[0] for line in lines if line.endswith(f"art/source/{name}"))
            asset = {"path": "assets/art/x.webp", "type": "image", "sha256": digest, "error": "x", "usage": "manifest"}
            with self.subTest(name):
                self.assertIn("source-in-game", codes(check_audit({"assets": [asset], "duplicates": [], "project_mismatches": []}, load_budget(), source_checksums(load_budget()))))


class AuditRules(unittest.TestCase):
    def check(self, **changes):
        asset = {"path": "assets/art/backgrounds/office.webp", "type": "image", "sha256": "0" * 64, "bytes": 2000 * 1024, "imported_bytes": 400 * 1024,
                 "width": 1672, "height": 941, "lossy_source": False, "import_mismatches": [], "usage": "manifest"} | changes
        return check_audit({"assets": [asset], "duplicates": [], "project_mismatches": []}, load_budget(), SOURCES)

    def test_uses_the_imported_size(self):
        self.assertEqual(self.check(), [])
        self.assertEqual(codes(self.check(imported_bytes=901 * 1024), "WARNING"), ["over-budget"])
        self.assertIn("尚未匯入", self.check(imported_bytes=None)[0].message)

    def test_quality_and_ownership_problems(self):
        self.assertEqual(codes(self.check(width=3344), "WARNING"), ["over-resolution"])
        self.assertEqual(self.check(width=3344, imported_size=[1672, 941]), [])
        duplicated = check_audit({"assets": [], "duplicates": [["assets/a.png", "assets/b.png"]], "project_mismatches": ["x"]}, load_budget(), SOURCES)
        self.assertEqual((codes(duplicated, "WARNING"), codes(duplicated)), (["duplicate"], ["project-settings"]))
        self.assertEqual(codes(self.check(lossy_source=True)), ["lossy-source"])
        self.assertEqual(codes(self.check(path="assets/other/x.webp", lossy_source=True)), ["lossy-source"], "沒有登記的種類也不可二次有損")
        self.assertEqual(codes(self.check(import_mismatches=["compress/mode 應為 1，目前為 0"])), ["import-settings"])
        self.assertEqual(codes(self.check(path="assets/other/x.webp"), "WARNING"), ["unknown-kind"])
        self.assertEqual(codes(self.check(usage="unreferenced"), "INFO"), ["maybe-unused"])
        self.assertEqual(codes(self.check(sha256=next(iter(SOURCES)))), ["source-in-game"])
        self.assertEqual(codes(self.check(error="PNG 被截斷")), ["broken-asset"])


class Mismatches(unittest.TestCase):
    def test_compares_values_the_way_godot_writes_them(self):
        expected = {"mode": 1, "quality": 0.95, "border": True}
        self.assertEqual(mismatches(expected, {"mode": "1", "quality": "0.95", "border": "true", "other": "9"}), [])
        self.assertEqual(mismatches({"factor": 100.0}, {"factor": "100"}), [])
        for actual in ({"mode": "0", "quality": "0.95", "border": "true"}, {"mode": "1", "quality": "0.7", "border": "true"},
                       {"mode": "1", "quality": "0.95", "border": "false"}, {"mode": "1", "quality": "0.95"}):
            self.assertEqual(len(mismatches(expected, actual)), 1)


class CommandLine(support.FolderCase):
    def run_tool(self, *arguments):
        with contextlib.redirect_stdout(io.StringIO()) as output, contextlib.redirect_stderr(output):
            return check_art_budget.main([str(argument) for argument in arguments]), output.getvalue()

    def test_exit_codes(self):
        for files, expected in (({}, 0), ({"assets/a.png": SOURCE}, 1)):
            apk = self.write("版本 一/星途 製作人.apk", support.apk(files))
            report = self.folder / "套件 報告.json"
            with contextlib.redirect_stdout(io.StringIO()):
                self.assertEqual(analyze_apk.main([str(apk), "--json", str(report)]), 0)
            self.assertEqual(self.run_tool("--package", report)[0], expected)
        big = json.loads(report.read_text(encoding="utf-8")) | {"size": 450 * 1024 * 1024, "entries": []}
        status, output = self.run_tool("--package", self.write("big.json", json.dumps(big)))
        self.assertEqual((status, "WARNING capacity" in output), (0, True))
        self.assertEqual(self.run_tool("--package", self.folder / "missing.json")[0], 2)
        self.assertEqual(self.run_tool("--package", self.write("少欄位.json", '{"report": "package", "schema": 1}'))[0], 2)
        self.assertEqual(self.run_tool("--package", report, "--budget", self.write("bad.json", "{}"))[0], 2)
        with contextlib.redirect_stderr(io.StringIO()):
            self.assertEqual(analyze_apk.main([str(self.write("壞掉.apk", b"PK")), "--json", str(report)]), 2)


if __name__ == "__main__":
    unittest.main()
