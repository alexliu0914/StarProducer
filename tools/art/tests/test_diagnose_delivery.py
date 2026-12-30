"""退件原因的診斷。交付圖以江沐禾的核准立繪即時產生（模擬），不是真實的表情。缺少套件時的處理與 test_layering.py 相同。"""
import contextlib
import hashlib
import io
import json
import os
import pathlib
import sys
import unittest

import support

sys.path.insert(0, str(support.TOOLS / "experiments"))
try:
    import numpy as np
    from PIL import Image

    import delivery_checks as checks
    import diagnose_delivery as tool
    import overlays
except ImportError:
    if os.environ.get("ART_REQUIRE_PILLOW"):
        raise
    raise unittest.SkipTest("未驗證：沒有 Pillow 與 numpy，略過退件診斷的測試")

TONE = 6
MOVED = 5
SMILE = "characters/mu/default/smile.png"


def redrawn(body: checks.Body) -> np.ndarray:
    """整張變亮，嘴往下移，下巴邊緣多一塊陰影。眼睛與鼻子不動。"""
    base = checks.Prepared.load(body).source
    picture = base.copy()
    left, top, right, bottom = (value - body.offset[index % 2] for index, value in enumerate(body.boxes[4]))
    picture[top + MOVED:bottom + MOVED, left:right, :3] = base[top:bottom, left:right, :3]
    x, y = max(body.outline, key=lambda point: point[1])
    picture[y - 3:y, x - 3:x + 3, :3] = 60
    picture[..., :3] = np.clip(picture[..., :3].astype(int) + TONE, 0, 255)
    return picture


class DisplacementTest(unittest.TestCase):
    def test_moved_feature_is_located(self):
        noise = np.random.default_rng(7).integers(0, 255, (80, 80, 4), dtype=np.uint8)
        for dx, dy in ((0, 0), (5, 8), (-3, -12)):
            with self.subTest(dx=dx, dy=dy):
                moved = np.roll(noise, (dy, dx), axis=(0, 1))
                self.assertEqual({"correlation": 1.0, "dx": dx, "dy": dy}, tool.displacement(noise, moved, (30, 30, 50, 50)))


class DiagnoseTest(support.FolderCase):
    def run_tool(self, output: pathlib.Path) -> int:
        with contextlib.redirect_stdout(io.StringIO()), contextlib.redirect_stderr(io.StringIO()):
            return tool.main([str(self.folder / "batch"), "--archive", str(self.folder / "missing"), "--output", str(output)])

    def test_describes_every_picture_and_leaves_the_delivery_alone(self):
        body = checks.registered_bodies(overlays.load_sets())["char_mu_default_body"]
        self.write("batch/delivery.json", '{"simulated": true}')
        path = self.write(f"batch/{SMILE}", b"")
        Image.fromarray(redrawn(body)).save(path)
        self.write("batch/characters/mu/default/happy.png", path.read_bytes()[:5000])
        self.write("batch/characters/mu/growth2/smile.png", support.png(alpha=True))
        files = sorted((self.folder / "batch").rglob("*.png"))
        self.write("batch/SHA256SUMS", "".join(f"{hashlib.sha256(file.read_bytes()).hexdigest()}  {file.relative_to(self.folder / 'batch').as_posix()}\n" for file in files))
        before = {file: hashlib.sha256(file.read_bytes()).hexdigest() for file in (self.folder / "batch").rglob("*.png")}
        self.assertEqual(0, self.run_tool(self.folder / "result"))
        self.assertEqual(before, {file: hashlib.sha256(file.read_bytes()).hexdigest() for file in before})
        report = json.loads((self.folder / "result/diagnosis.json").read_text(encoding="utf-8"))
        self.assertEqual("SIMULATED", report["evidence"])
        self.assertEqual({"characters/mu/default/happy.png", "characters/mu/growth2/smile.png"}, set(report["skipped"]))
        self.assertTrue(all(report["skipped"].values()))
        values = report["pictures"][SMILE]
        self.assertEqual(before[path], values["sha256"])
        moved = {name: (found["dx"], found["dy"]) for name, found in values["displacement"].items()}
        self.assertEqual({"brow_l": (0, 0), "brow_r": (0, 0), "eye_l": (0, 0), "eye_r": (0, 0), "mouth": (0, MOVED), "nose": (0, 0)}, moved)
        self.assertEqual([TONE] * 3, values["skin_tone"])
        self.assertEqual(0, values["ghost"]["new"]["pixels"])
        self.assertGreater(values["ghost"]["old"]["pixels"], 0)
        # 試算扣掉膚色差之後，只剩下嘴的改變，因此通過正式檢查。沒有扣掉或沒有真的檢查時結果會不同。
        self.assertEqual(checks.PASS, values["face_only_trial"]["decision"])
        for name in ("full.jpg", "head.jpg", "zoom.jpg", "face-only-trial.jpg", "DIAGNOSTIC-mu-smile.webp"):
            self.assertTrue((self.folder / "result" / name).is_file(), name)

    def test_nothing_to_diagnose_is_not_a_success(self):
        self.write("batch/delivery.json", '{"simulated": true}')
        self.write(f"batch/{SMILE}", support.png(alpha=True))
        self.assertEqual(3, self.run_tool(self.folder / "result"))
        self.assertTrue(json.loads((self.folder / "result/diagnosis.json").read_text(encoding="utf-8"))["skipped"][SMILE])
        self.assertFalse((self.folder / "result/zoom.jpg").exists())

    def test_never_writes_into_the_delivery(self):
        self.write("batch/delivery.json", '{"simulated": true}')
        for output in ("batch", "batch/result"):
            with self.subTest(output=output), self.assertRaises(checks.InvalidBatch):
                self.run_tool(self.folder / output)


if __name__ == "__main__":
    unittest.main()
