"""方案 D 的真實素材驗收工具。以版本庫內的許知遠立繪平移代替新造型，不需要美術分支與 Godot。"""
import hashlib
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
    import delivery_checks
    import outfit_acceptance
    import outfit_check
    import overlays
except ImportError:
    if os.environ.get("ART_REQUIRE_PILLOW"):
        raise
    raise unittest.SkipTest("未驗證：沒有 Pillow 與 numpy，略過方案 D 的驗收工具") from None

PROPOSAL = overlays.ROOT / "docs/images/p14i/proposal-minimal.json"


class Provenance(support.FolderCase):
    def setUp(self):
        super().setUp()
        self.old = delivery_checks.Prepared.load(delivery_checks.registered_bodies(overlays.load_sets())["char_yuan_default_body"])
        reference = np.asarray(Image.open(self.old.body.reference).convert("RGBA"))
        # 代表核准的表情：只有嘴與右眼改變。
        source = reference.copy()
        dx, dy = self.old.body.offset
        for left, top, right, bottom in self.old.body.boxes[3:]:
            source[top - dy:bottom - dy, left - dx:right - dx, :3] = source[top - dy:bottom - dy, left - dx:right - dx, :3][::-1]
        outside = ~overlays.face_mask([list(point) for point in self.old.body.outline], source.shape[:2])
        source[outside] = reference[outside]
        self.approved = delivery_checks.on_canvas(source, self.old)
        self.new, self.expression = (outfit_check.shifted(pixels, (-73, 0)).copy() for pixels in (reference, source))
        for pixels in (self.new, self.expression):
            pixels[300:, :, :3] = pixels[300:, :, :3][..., [2, 0, 1]]
        self.record = json.loads(PROPOSAL.read_text(encoding="utf-8"))["bodies"]["yuan/growth3"]

    def run_with(self, expression, record=None, faults=False):
        folder = self.folder / "batch/characters/yuan/growth3"
        folder.mkdir(parents=True, exist_ok=True)
        for name, pixels in (("reference", self.new), ("determined", expression)):
            Image.fromarray(pixels).save(folder / f"{name}.png", compress_level=1)
        path = folder / "reference.png"
        # 平移的 default 雙腳位置與真正的新造型不同，只有校驗碼與定位需要替換。
        record = (record or self.record) | {"source": path.relative_to(self.folder).as_posix(), "sha256": hashlib.sha256(path.read_bytes()).hexdigest()}
        # 正式工具對反例的判定已由 test_outfit_study.py 涵蓋，這裡只看兩道比對。
        with mock.patch.object(outfit_acceptance, "source_of", return_value=(self.old, self.approved, "determined")), mock.patch.object(outfit_acceptance.study, "official", return_value={"decision": "reject"}):
            return outfit_acceptance.provenance(self.folder, "yuan", "growth3", "batch", "p14g/determined", record, faults)

    def test_an_exact_transfer_passes_and_every_shift_is_found(self):
        found = self.run_with(self.expression, faults=True)
        self.assertEqual((found["head_lock"], found["provenance"]), (0, 0))
        self.assertEqual(found["changed"], found["changed_in_source"])
        self.assertGreater(found["changed"], 500)
        self.assertEqual(len(found["faults"]), 4)
        for label, row in found["faults"].items():
            self.assertTrue(row["provenance"] > 5000 and row["head_lock"] > 5000, label)

    def test_one_extra_pixel_is_found_anywhere(self):
        for label, (y, x) in (("鼻子", (150, 430)), ("瀏海", (112, 377)), ("外套", (600, 400))):
            wrong = self.expression.copy()
            wrong[y, x, 0] ^= 1
            with self.subTest(label):
                self.assertEqual(self.run_with(wrong)["provenance"], 1)

    def test_the_wider_outline_changes_nothing(self):
        """輪廓為了包住五官框而加寬時，沿用仍以 default 核准的輪廓為準。"""
        plain = self.record | {"face": [point for point in self.record["face"] if point != [376, 107]]}
        self.assertEqual(len(plain["face"]), len(self.record["face"]) - 1)
        self.assertEqual(self.run_with(self.expression, plain), self.run_with(self.expression))

    def test_a_rejection_by_the_formal_tool_is_not_hidden(self):
        """像素相同、但檔案本身不合格（例如附有色彩描述檔）時，不可回報成功。"""
        good = {"head_lock": 0, "provenance": 0}
        self.assertEqual([outfit_acceptance.exit_code(good, {"result": result}) for result in ("pending", "accepted", "rejected")], [0, 0, 1])
        for wrong in ({"head_lock": 1, "provenance": 0}, {"head_lock": 0, "provenance": 1}):
            self.assertEqual(outfit_acceptance.exit_code(wrong, {"result": "pending"}), 1)

    def test_nothing_is_registered(self):
        """研究設定不可寫入正式的登記，也不可出現在正式的登記。"""
        self.assertNotIn("yuan/growth3", json.loads((support.TOOLS / "base_proposals.json").read_text(encoding="utf-8"))["bodies"])
        self.assertNotIn("yuan/growth3", json.loads((support.TOOLS / "trial_artists.json").read_text(encoding="utf-8"))["bodies"])
        self.assertNotRegex((support.TOOLS / "experiments/outfit_acceptance.py").read_text(encoding="utf-8"), r"TRIALS|PROPOSALS\.write|BASELINE")


if __name__ == "__main__":
    unittest.main()
