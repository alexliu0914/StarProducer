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
