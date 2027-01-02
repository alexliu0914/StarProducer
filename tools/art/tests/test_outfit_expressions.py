"""把核准的表情沿用到新造型的研究工具。以換色的江沐禾代替新造型，不需要美術分支與 Godot。"""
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
    import delivery_checks as checks
    import head_template
    import outfit_expressions as tool
    import overlays
    import shared_heads
except ImportError:
    if os.environ.get("ART_REQUIRE_PILLOW"):
        raise
    raise unittest.SkipTest("未驗證：沒有 Pillow 與 numpy，略過跨造型的表情試作") from None


class Transfer(support.FolderCase):
    def setUp(self):
        super().setUp()
        head = head_template.load("mu")
        self.source = head.reference.copy()
        self.source[150:190, 500:540, :3] = self.source[150:190, 500:540, :3][::-1]
        self.source[~head.face] = head.reference[~head.face]
        base = head_template.shifted(head.reference, (44, 0))
        clothes = head_template.shifted(head.garment, (44, 0))
        base[clothes, :3] = base[clothes, :3][:, [2, 0, 1]] ^ 3
        self.archive = self.folder / "archive"
        (self.archive / "new").mkdir(parents=True)
        Image.fromarray(base).save(self.archive / "new/reference.png", compress_level=1)
        self.base, self.head = base, head
        self.addCleanup(mock.patch.stopall)
        mock.patch.object(tool, "WORK", self.folder / "work").start()

    def test_every_expression_is_exact_and_marked_as_a_trial(self):
        shared = {"shift": (44, 0), "expressions": {}}
        found, folder = tool.transfer(self.archive, "mu/growth3", {"source": "new/reference.png"}, shared, {"happy": self.source})
        made = np.asarray(Image.open(folder / "characters/mu/growth3/happy.png"))
        self.assertTrue(np.array_equal(made, shared_heads.expected(self.base, self.source, self.head, (44, 0))))
        self.assertTrue(np.array_equal(made[260:], self.base[260:]), "服裝完全不變")
        row = found["happy"]
        self.assertEqual(row["changed"], row["changed_in_source"])
        self.assertGreater(min(row["shifted_by_one"].values()), 5000)
        self.assertIn("研究試作", json.loads((folder / "delivery.json").read_text(encoding="utf-8"))["note"])
        for line in (folder / "SHA256SUMS").read_text(encoding="utf-8").splitlines():
            digest, _, name = line.partition("  ")
            self.assertEqual(hashlib.sha256((folder / name).read_bytes()).hexdigest(), digest)

    def test_only_approved_sources_are_used(self):
        path = self.archive / "p14j/characters/mu/default/happy.png"
        path.parent.mkdir(parents=True)
        Image.fromarray(self.source).save(path, compress_level=1)
        with self.assertRaises(SystemExit):
            tool.approved_sources("mu/growth3", {"happy": "p14j"}, self.archive)

    def test_nothing_is_registered(self):
        """試作的造型不可出現在任何正式的登記。"""
        for name in ("trial_artists.json", "base_proposals.json", "expression_sets.json"):
            self.assertNotIn("mu/growth3", (support.TOOLS / name).read_text(encoding="utf-8"), name)
        self.assertNotIn("mu_growth3", overlays.MANIFEST.read_text(encoding="utf-8"))
        self.assertEqual(shared_heads.load()["mu/growth3"]["expressions"], {})


if __name__ == "__main__":
    unittest.main()
