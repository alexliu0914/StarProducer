"""江沐禾最終交付圖個別登記的 6 個壓縮雜訊位置。以保存的量測結果重新判定，不需要美術分支與 Godot。"""
import copy
import hashlib
import json
import os
import sys
import unittest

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
        cases = {"超過普通立繪": noise({place: {"2.168": ["happy"]}}), "沒有登記的圖": noise({place: {"2.167": ["confident"]}}), "全部表情共用": noise({place: {"2.167": "*"}}),
                 "1920×1080": noise({"mu|q95|full1080|匯入檔|內側|藍|右6|跳動11": {"10.429": ["happy"]}}), "沒有任何表情核准過的位置": noise({"mu|q95|full720|匯入檔|內側|藍|左99|跳動9": {"2.1": ["happy"]}}),
                 "同時列在兩類": noise({small: {"-2.25": ["disappointed"]}}), "既有基準已經涵蓋": noise({"mu|q95|small|匯入檔|內側|紅|下3|偏移": {"-3.2": ["disappointed"]}}),
                 "覆蓋圖新增的改列為雜訊": self.data | {"added": {}, "noise": self.data["noise"] | {small: {"-2.25": ["disappointed"]}}}}
        for label, data in cases.items():
            with self.subTest(label), self.assertRaises(ValueError):
                batch.load_batch_baseline(self.digests, self.write("baseline.json", json.dumps(data)))

    def test_general_limits_still_apply(self):
        for field, value in (("B", 5), ("switch", 3), ("jump", 2.1), ("offset", 1.9)):
            with self.subTest(field):
                self.assertIn(field, "\n".join(self.failures(change=lambda display: display["mu-q95-full720"]["new"]["happy"].update({field: value}))))


if __name__ == "__main__":
    unittest.main()
