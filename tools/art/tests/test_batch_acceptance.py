"""江沐禾最終交付圖個別登記的 6 個壓縮雜訊位置。以保存的量測結果重新判定，不需要美術分支與 Godot。"""
import contextlib
import copy
import hashlib
import io
import json
import os
import pickle
import sys
import unittest
from unittest import mock

import support

sys.path.insert(0, str(support.TOOLS / "experiments"))
try:
    import batch_acceptance as batch
    import edge_acceptance as edge
except ImportError:
    if os.environ.get("ART_REQUIRE_PILLOW"):
        raise
    raise unittest.SkipTest("未驗證：沒有 Pillow 與 numpy，略過整批表情的基準") from None

RESULTS = support.TOOLS.parents[1] / "docs/images/p14j/display-results.json"


class IndividualPlaces(support.FolderCase):
    # 既有的 806 個與 27 個基準，核准時的內容。這一批不可改到它們。
    UNTOUCHED = {"noise_baseline.json": "9f9325bc45c037ac95bc79a08651ff3b195d55165ef3c4d22f536b840d4bcea7", "noise_baseline_real.json": "df48937c9146eec2267d30da19cf9e9153484723aac19cdb791f8710c9aba8fd"}

    @classmethod
    def setUpClass(cls):
        cls.report = json.loads(RESULTS.read_text(encoding="utf-8"))
        cls.digests = cls.report["sha256"]
        cls.data = json.loads(batch.BATCH_BASELINE.read_text(encoding="utf-8"))
        loaded = batch.load_batch_baseline(cls.digests)
        cls.places = {where: (kind, value) for kind in loaded for where, value in loaded[kind].items()}

    def failures(self, digests=None, change=lambda display: None):
        display = copy.deepcopy(self.report["display"])
        change(display)
        return batch.judge(display, self.report["characters"], digests or self.digests)

    def with_value(self, where, value, target=None):
        def change(display):
            row = display["-".join(where.split("|")[:3])]
            for field in ("anomalies", "grown"):
                found = edge.expand(row[field])
                if where in found:
                    found.pop(where)
                    row[field] = edge.compact(found | {target or where: value})
        return "\n".join(self.failures(change=change))

    def test_the_approved_baselines_are_untouched(self):
        for name, digest in self.UNTOUCHED.items():
            self.assertEqual(hashlib.sha256((support.TOOLS / name).read_bytes().replace(b"\r\n", b"\n")).hexdigest(), digest, name)

    def test_exactly_six_measured_places(self):
        self.assertEqual(len(self.places), 6)
        self.assertEqual(sorted(where.split("|")[4] for where in self.places), ["disappointed"] * 4 + ["happy", "tired"])
        measured = {where: value for row in self.report["display"].values() for where, value in edge.expand(row["anomalies"]).items()}
        self.assertEqual({where: measured.get(where) for where in self.places}, {where: value for where, (_, value) in self.places.items()}, "必須與量測結果逐筆相同，不可灌大")
        self.assertEqual((self.report["failures"], self.failures()), ([], []))

    def test_each_place_belongs_to_one_file(self):
        """換掉任何一張圖，只有那張圖的位置不符。"""
        for figure in self.digests:
            lost = {where for where in self.places if "/".join(where.split("|")[:5:4]) == figure}
            found = {line.split(" 為 ")[0] for line in self.failures(self.digests | {figure: "0" * 64})}
            with self.subTest(figure):
                self.assertEqual(found, lost or ({"mu|q95|full720|匯入檔|surprised|內側|藍|上4|跳動9"} if figure == "mu/surprised" else set()))

    def test_larger_reversed_or_moved_values_fail(self):
        for where, (_, value) in self.places.items():
            fields = where.split("|")
            moved = "|".join([*fields[:7], "左99", fields[8]])
            with self.subTest(where):
                self.assertIn(where, self.with_value(where, round(value + (0.001 if value > 0 else -0.001), 3)), "只大 0.001 也不可通過")
                self.assertIn(where, self.with_value(where, -value), "方向相反")
                self.assertIn(moved, self.with_value(where, value, moved), "同樣的數值換一個位置")

    def test_the_file_cannot_be_widened(self):
        place, small = "mu|q95|full720|匯入檔|內側|藍|上4|跳動9", "mu|q95|small|匯入檔|內側|紅|下3|跳動6"

        def noise(places):
            return self.data | {"noise": self.data["noise"] | places}
        cases = {"超過普通立繪": noise({place: {"2.168": ["happy"]}}), "不是數字": noise({place: {"nan": ["happy"], "2.167": ["tired"]}}), "無限大": noise({place: {"inf": ["happy"], "2.167": ["tired"]}}), "沒有登記的圖": noise({place: {"2.167": ["confident"]}}), "全部表情共用": noise({place: {"2.167": "*"}}),
                 "1920×1080": noise({"mu|q95|full1080|匯入檔|內側|藍|右6|跳動11": {"10.429": ["happy"]}}), "沒有任何表情核准過的位置": noise({"mu|q95|full720|匯入檔|內側|藍|左99|跳動9": {"2.1": ["happy"]}}),
                 "同時列在兩類": noise({small: {"-2.25": ["disappointed"]}}), "既有基準已經涵蓋": noise({"mu|q95|small|匯入檔|內側|紅|下3|偏移": {"-3.2": ["disappointed"]}}),
                 "覆蓋圖新增的改列為雜訊": self.data | {"added": {}, "noise": self.data["noise"] | {small: {"-2.25": ["disappointed"]}}}}
        for label, data in cases.items():
            with self.subTest(label), self.assertRaises(ValueError):
                batch.load_batch_baseline(self.digests, self.write("baseline.json", json.dumps(data)))

    def deliver(self):
        for name, folder in self.report["pictures"].items():
            self.write(batch.picture_path(self.folder / "archive", "mu", folder, name).relative_to(self.folder).as_posix(), name)
        return [f"{folder}/{name}" for name, folder in self.report["pictures"].items()]

    def run_main(self, *arguments, display=None, switches=None, digests=None):
        """以保存的量測執行整個主流程，只代替繪圖與讀取畫面。"""
        saved = display or self.report["display"]
        everything = saved | self.report["display_without_baseline"]
        person = {"side": False, "lossy": "q95", "bytes": {"new": {}}}
        work = self.folder / "work"

        class Here:
            """同一個程序內執行，模擬的函式才有效。"""
            def __init__(self, *_): pass
            def __enter__(self): return self
            def __exit__(self, *_): return False
            map = staticmethod(map)

        def draw(*_):
            (work / "mu").mkdir(parents=True, exist_ok=True)
            (work / "mu/person.pickle").write_bytes(pickle.dumps(person))
        with mock.patch.multiple(batch, WORK=work, configure=mock.DEFAULT, score=lambda task: ("-".join(("mu", task[3], task[4])), everything["-".join(("mu", task[3], task[4]))]),
                                 switches=lambda task: (task[3], switches or self.report["switches"][task[3]])), \
                mock.patch.object(batch.edge, "render", side_effect=draw), mock.patch.object(batch.edge, "VIEWS", tuple(self.report["switches"])), \
                mock.patch.object(batch.study, "compression_error", return_value=self.report["characters"]["mu"]["compression"]), \
                mock.patch.object(batch.concurrent.futures, "ProcessPoolExecutor", Here), \
                mock.patch.object(batch, "digests_of", return_value=digests or self.digests), \
                mock.patch.object(sys, "argv", ["batch_acceptance.py", str(self.folder / "archive"), "mu", *arguments]), contextlib.redirect_stdout(io.StringIO()):
            return batch.main()

    def test_the_whole_run(self):
        pictures = self.deliver()
        self.assertEqual(self.run_main(*pictures), 0)
        self.assertEqual(json.loads((self.folder / "work/results.json").read_text(encoding="utf-8"))["places"], self.report["places"])
        self.assertEqual(self.run_main(*pictures, "--score"), 0)
        with self.assertRaises(SystemExit):
            self.run_main(*pictures, "--score", digests=self.digests | {"mu/confident": "0" * 64})
        moved = {pair: row | {"outside": 3} for pair, row in self.report["switches"]["small"].items()}
        self.assertEqual(self.run_main(*pictures, switches=moved), 1)
        worse = copy.deepcopy(self.report["display"])
        worse["mu-q95-full720"]["new"]["happy"]["B"] = 5
        self.assertEqual(self.run_main(*pictures, display=worse), 1)

    def test_an_interrupted_render_cannot_be_scored(self):
        archive, pictures = self.folder / "archive", self.report["pictures"]
        self.deliver()
        with mock.patch.object(batch, "WORK", self.folder / "work"), mock.patch.object(batch, "configure"), mock.patch.object(batch.edge, "render", side_effect=lambda *_: (self.folder / "work/mu").mkdir(parents=True, exist_ok=True)) as draw:
            batch.render(archive, "mu", pictures)
            batch.check_rendered("mu", batch.inputs_of(archive, "mu", pictures))
            for changed in ("body", "reference", "sets", "budget", "render.gd"):
                with self.subTest(changed), self.assertRaises(SystemExit):
                    batch.check_rendered("mu", batch.inputs_of(archive, "mu", pictures) | {changed: "0" * 64})
            # 繪圖讀的是遊戲裡的立繪，不是它的原圖。
            source = batch.edge.load("mu", archive)["source"]
            self.assertEqual(batch.inputs_of(archive, "mu", pictures)["body"], hashlib.sha256((batch.overlays.ROOT / source).read_bytes()).hexdigest())
            draw.side_effect = KeyboardInterrupt
            with self.assertRaises(KeyboardInterrupt):
                batch.render(archive, "mu", pictures)
            self.assertFalse((self.folder / "work/mu/pictures.json").exists(), "中斷的繪圖不可留下紀錄")

    def test_every_expression_is_given_once(self):
        self.assertEqual(batch.chosen(["p14j/happy", "--score", "p14h/tired"]), {"happy": "p14j", "tired": "p14h"})
        for arguments in (["p14j/happy", "p14h/happy"], ["--score"]):
            with self.assertRaises(SystemExit):
                batch.chosen(arguments)

    def test_general_limits_still_apply(self):
        for field, value in (("B", 5), ("switch", 3), ("jump", 2.1), ("offset", 1.9)):
            with self.subTest(field):
                self.assertIn(field, "\n".join(self.failures(change=lambda display: display["mu-q95-full720"]["new"]["happy"].update({field: value}))))


if __name__ == "__main__":
    unittest.main()
