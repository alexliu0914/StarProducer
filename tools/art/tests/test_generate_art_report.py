import contextlib
import io
import json
import unittest

import support
import generate_art_report
from analyze_apk import summarize
from packages import read_package

OFFICE, MU = "assets/art/backgrounds/office.webp", "assets/art/characters/mu/default/body.webp"


def build(office=1000, mu=1000, commit="", **options):
    files = support.import_pair(OFFICE, support.ctex(padding=office)) | support.import_pair(MU, support.ctex(alpha=True, padding=mu))
    return summarize(read_package(support.apk(files, **options)), commit)


class Compare(unittest.TestCase):
    def test_growth_and_shrinkage_are_split_by_category(self):
        result = generate_art_report.compare(build(1000, 5000), build(4000, 2000))
        self.assertEqual(result["status"], "COMPARED")
        self.assertEqual((result["categories"]["backgrounds"]["delta"], result["categories"]["characters"]["delta"]), (3000, -3000))
        self.assertEqual({item["source"]: item["delta"] for item in result["files"]}, {OFFICE: 3000, MU: -3000})
        self.assertEqual(sum(values["delta"] for values in result["categories"].values()), result["delta"])

    def test_added_and_removed_files(self):
        before = summarize(read_package(support.apk({"data/old.json": b"a" * 50})), "")
        after = summarize(read_package(support.apk({"data/new.json": b"a" * 70})), "")
        self.assertEqual({item["source"]: item["delta"] for item in generate_art_report.compare(before, after)["files"]},
                         {"data/old.json": -50, "data/new.json": 70})

    def test_different_build_conditions_are_not_compared(self):
        for options in ({"debug": None}, {"abi": "armeabi-v7a"}):
            result = generate_art_report.compare(build(**options), build())
            self.assertEqual((result["status"], result["delta"], result["files"]), ("NOT COMPARABLE", None, []))
            self.assertEqual(len(result["reasons"]), 1)
        newer = build() | {"engine": "4.8.0"}
        self.assertEqual(generate_art_report.compare(newer, build())["status"], "NOT COMPARABLE")
        pack = summarize(read_package(support.pck({"data/a.json": b"{}"})), "")
        self.assertEqual(generate_art_report.compare(pack, build())["status"], "NOT COMPARABLE")


class CommandLine(support.FolderCase):
    def report(self, head, base=None, base_text=None):
        arguments = ["--head", str(self.write("head.json", json.dumps(head))), "--output", str(self.folder / "報告 輸出")]
        if base or base_text:
            arguments += ["--base", str(self.write("base.json", base_text or json.dumps(base)))]
        with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
            status = generate_art_report.main(arguments)
        folder = self.folder / "報告 輸出"
        return status, json.loads((folder / "report.json").read_text(encoding="utf-8")), (folder / "report.md").read_text(encoding="utf-8")

    def test_shows_both_commits_and_signed_changes(self):
        status, data, text = self.report(build(3_000_000, commit="b" * 40), build(commit="a" * 40))
        self.assertEqual((status, data["base"]["commit"], data["head"]["commit"]), (0, "a" * 40, "b" * 40))
        self.assertIn("+2.86 MiB", text)
        self.assertIn("a" * 40, text)
        self.assertIn("-2.86 MiB", self.report(build(), build(3_000_000))[2])

    def test_missing_or_damaged_baselines_are_labelled(self):
        for text in (None, "{", "[]", '{"report": "audit", "schema": 1}', '{"report": "package", "schema": 99}', '{"report": "package", "schema": 1}'):
            status, data, markdown = self.report(build(), base_text=text)
            self.assertEqual((status, data["status"], data["delta"]), (0, "BASELINE UNAVAILABLE", None))
            self.assertIn("BASELINE UNAVAILABLE", markdown)
        with contextlib.redirect_stdout(io.StringIO()):
            generate_art_report.main(["--head", str(self.folder / "head.json"), "--base", str(self.folder / "沒有.json"), "--output", str(self.folder)])
        self.assertEqual(json.loads((self.folder / "report.json").read_text(encoding="utf-8"))["status"], "BASELINE UNAVAILABLE")

    def test_same_input_gives_the_same_report(self):
        first = self.report(build(2000), build())
        self.assertEqual(first, self.report(build(2000), build()))

    def test_errors_fail_but_still_write_the_report(self):
        head = summarize(read_package(support.apk({"assets/a.png": support.png()})), "")
        status, data, text = self.report(head)
        self.assertEqual((status, data["findings"][0]["code"]), (1, "raw-image-in-package"))
        self.assertIn("raw-image-in-package", text)

    def test_file_names_cannot_break_the_report(self):
        hostile = "data/x`|<img src=x>\n# 標題.json"
        text = self.report(summarize(read_package(support.apk({hostile: b"a" * 9000})), ""))[2]
        line = next(line for line in text.splitlines() if "<img" in line)
        self.assertEqual((line.count("`"), line.count("|")), (2, 5))
        self.assertNotIn("\n# 標題", text)


if __name__ == "__main__":
    unittest.main()
