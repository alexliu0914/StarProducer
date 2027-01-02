"""固定頭部的模板。只用版本庫內的核准立繪，不需要美術分支與 Godot。"""
import json
import os
import subprocess
import sys
import unittest

import support

try:
    import numpy as np
    from PIL import Image
    import delivery_checks
    import head_template
except ImportError:
    if os.environ.get("ART_REQUIRE_PILLOW"):
        raise
    raise unittest.SkipTest("未驗證：沒有 Pillow 與 numpy，略過頭部模板") from None

DOCS = support.TOOLS.parents[1] / "docs/images"
SHIFT = (-73, 0)


class Template(support.FolderCase):
    @classmethod
    def setUpClass(cls):
        cls.head = head_template.load("yuan")
        cls.good = cls.head.template()
        cls.old = np.asarray(Image.open(DOCS / "art-opt-009/yuan-growth3-head.png"))

    def outfit(self):
        """以換色的身體代替新造型，舊服裝的範圍全部不同，脖子以下接上來。"""
        pixels = head_template.shifted(self.head.reference, SHIFT).copy()
        clothes = head_template.shifted(self.head.garment, SHIFT)
        pixels[clothes, :3] = pixels[clothes, :3][:, [2, 0, 1]] ^ 3
        return pixels

    def test_the_published_files_come_from_the_tool(self):
        head_template.write("yuan/growth3", self.folder)
        for name in ("yuan-growth3-head-v2.png", "yuan-growth3-lock-mask.png"):
            self.assertTrue(np.array_equal(np.asarray(Image.open(DOCS / "art-opt-009" / name)), np.asarray(Image.open(self.folder / name))), name)

    def test_the_new_template_is_clean(self):
        self.assertEqual(head_template.problems(self.head, self.good), [])
        kept = self.good[..., 3] > 0
        self.assertTrue((self.good[self.head.lock] == self.head.reference[self.head.lock]).all())
        self.assertTrue(np.array_equal(self.good[kept], self.head.reference[kept]))

    def test_the_long_hair_template_is_clean(self):
        """江沐禾的長髮蓋在衣領上。外套、上衣、吉他背帶、手與吉他都不可留下，耳環與髮夾要完整。"""
        head = head_template.load("mu")
        template = head_template.shifted(head.template(), head_template.shift_of("mu/growth3"))
        self.assertEqual(head_template.problems(head, head.template()), [])
        self.assertTrue(np.array_equal(template, np.asarray(Image.open(DOCS / "p14k/mu-growth3-head-v2.png"))))
        old = head_template.shifted(head.reference, (44, 0))
        for label, box in {"髮夾": np.s_[65:95, 600:632], "右耳環": np.s_[148:166, 610:624], "左耳環": np.s_[163:186, 496:512]}.items():
            self.assertTrue(np.array_equal(template[box], old[box]), label)
        for label, (y, x) in {"左衣領": (255, 505), "右衣領": (262, 632), "背帶": (285, 660), "上衣": (295, 575), "手": (310, 615), "吉他": (200, 800)}.items():
            self.assertEqual(template[y, x, 3], 0, label)
        # 背帶只留下一小塊也要抓到。
        scrap = template.copy()
        scrap[284:287, 655:658] = old[284:287, 655:658]
        self.assertEqual(int(head_template.residue(head, scrap, (44, 0)).sum()), 9)

    def test_the_first_template_is_refused_for_both_reasons(self):
        """p14i 使用的模板：右側帶到舊高領，左側切掉柔邊。"""
        found = "".join(head_template.problems(self.head, head_template.shifted(self.old, (73, 0))))
        self.assertIn("含有舊服裝", found)
        self.assertIn("切掉頭部的邊緣", found)

    def test_a_badly_drawn_outline_writes_nothing(self):
        data = json.loads(head_template.DATA.read_text(encoding="utf-8"))
        # 服裝範圍描到臉上。
        data["heads"]["yuan"]["garment"][0:2] = [[0, 180], [520, 180]]
        head = head_template.load("yuan", self.write("heads.json", json.dumps(data)))
        self.assertIn("臉部鎖定區少了", "".join(head_template.problems(head, head.template())))

    def test_another_picture_needs_a_new_outline(self):
        data = json.loads(head_template.DATA.read_text(encoding="utf-8"))
        data["heads"]["yuan"]["sha256"] = "0" * 64
        with self.assertRaises(delivery_checks.InvalidBatch):
            head_template.load("yuan", self.write("heads.json", json.dumps(data)))
        with self.assertRaises(delivery_checks.InvalidBatch):
            head_template.load("tang")

    def test_a_clean_outfit_passes(self):
        pixels = self.outfit()
        self.assertEqual(int(head_template.residue(self.head, pixels, SHIFT).sum()), 0)
        self.assertEqual(int(head_template.hard_edges(self.head, pixels, SHIFT).sum()), 0)

    def test_a_little_of_the_old_collar_is_found(self):
        pixels, old = self.outfit(), head_template.shifted(self.head.reference, SHIFT)
        pixels[192:196, 485] = old[192:196, 485]
        self.assertEqual(int(head_template.residue(self.head, pixels, SHIFT).sum()), 4)
        pixels = self.outfit()
        pixels[300, 400], pixels[500, 420] = old[300, 400], old[500, 420]
        self.assertEqual(int(head_template.residue(self.head, pixels, SHIFT).sum()), 0, "零星同色的像素不算")

    def test_a_cut_outline_is_found(self):
        pixels = self.outfit()
        soft = pixels[..., 3] < 240
        pixels[206:212][soft[206:212]] = 0
        self.assertGreater(int(head_template.hard_edges(self.head, pixels, SHIFT).sum()), 3)

    def test_the_command_line(self):
        for label, pixels, code in (("good.png", self.outfit(), 0), ("old.png", head_template.shifted(self.head.reference, SHIFT), 1)):
            path = self.folder / label
            Image.fromarray(pixels).save(path, compress_level=1)
            self.assertEqual(subprocess.run([sys.executable, support.TOOLS / "head_template.py", "yuan/growth3", "--check", path], capture_output=True).returncode, code, label)

    def test_the_neck_repair_stays_inside_its_mask(self):
        """p14l 的修正工具：遮罩以外逐像素不變，兩張圖得到同一份結果，舊領子與鋸齒都消失。"""
        sys.path.insert(0, str(support.TOOLS / "experiments"))
        import fix_p14i_neck
        mask = np.asarray(Image.open(fix_p14i_neck.MASK).convert("L")) > 127
        self.assertEqual(int(mask.sum()), 89)
        self.assertFalse((mask & head_template.shifted(self.head.lock, SHIFT)).any(), "不可碰到臉部鎖定區")
        # 第一版模板疊在換色的身體上，重現 p14i 的瑕疵。
        body = self.outfit()
        body[186:214, 484:490] = body[186:214, 478:484]
        broken = np.where((self.old[..., 3] > 0)[..., None], self.old, body).astype(np.uint8)
        self.assertGreater(int(head_template.residue(self.head, broken, SHIFT).sum()), 10)
        fixed = fix_p14i_neck.repaired(broken, body)
        self.assertEqual(int(head_template.residue(self.head, fixed, SHIFT).sum()), 0)
        self.assertTrue(np.array_equal(fixed[~mask], broken[~mask]))
        other = broken.copy()
        other[150, 430] = (1, 2, 3, 255)
        self.assertTrue(np.array_equal(fix_p14i_neck.repaired(other, body)[mask], fixed[mask]))

    def test_distances_are_round(self):
        point = np.zeros((40, 40), bool)
        point[20, 20] = point[0, 0] = True
        grown = head_template.spread(point, 5)
        self.assertTrue(grown[20, 25] and grown[23, 24] and grown[0, 5])
        self.assertFalse(grown[24, 24] or grown[20, 26] or grown[39, 39], "斜角不可超過，也不可繞到另一側")

    def test_shifting_does_not_wrap(self):
        pixels = np.zeros((6, 6), np.uint8)
        pixels[0, 0] = pixels[5, 5] = 1
        self.assertEqual(head_template.shifted(pixels, (-1, 0)).sum(), 1)
        self.assertEqual(head_template.shifted(pixels, (2, 1))[1, 2], 1)


if __name__ == "__main__":
    unittest.main()
