"""在獨立的 Godot 專案執行顯示原型的邏輯測試。只需要標準函式庫與專案的 Godot。

找不到 Godot 時略過。CI 設定 ART_REQUIRE_GODOT=1，缺少時視為失敗。
"""
import os
import pathlib
import re
import shutil
import subprocess
import unittest

import support

ROOT = support.TOOLS.parents[1]
VERSIONS = dict(re.findall(r"^(GODOT_\w+)=(\S+)", (ROOT / "tools/versions.env").read_text(encoding="utf-8"), re.M))
TOOLCHAIN = pathlib.Path(os.environ.get("STARPRODUCER_TOOLCHAIN", ROOT / ".toolchain"))
GODOT = TOOLCHAIN / f"godot-{VERSIONS['GODOT_VERSION']}-{VERSIONS['GODOT_STATUS']}/godot"


class Prototype(support.FolderCase):
    def setUp(self):
        super().setUp()
        if not GODOT.exists():
            if os.environ.get("ART_REQUIRE_GODOT"):
                self.fail(f"找不到 {GODOT}")
            self.skipTest("未驗證：沒有 Godot，略過顯示原型的測試")

    def test_fallback_and_outfit_rules(self):
        self.write("project.godot", 'config_version=5\n[application]\nconfig/name="prototype"\n[debug]\ngdscript/warnings/untyped_declaration=2\n')
        for name in ("expression_library.gd", "expression_figure.gd", "render.gd", "logic_tests.gd"):
            shutil.copy(support.TOOLS / "prototype" / name, self.folder)
        shutil.copy(support.TOOLS / "expression_sets.json", self.folder)
        environment = {**os.environ, "XDG_DATA_HOME": str(self.folder / "user")}
        for script in ("expression_figure.gd", "render.gd"):
            checked = self.godot(environment, "--check-only", "--script", f"res://{script}")
            self.assertNotRegex(checked.stdout + checked.stderr, "Parse Error|Compile Error", script)
        result = self.godot(environment, "--script", "res://logic_tests.gd")
        self.assertRegex(result.stdout, r"邏輯測試 [1-9]\d* 項，失敗 0 項", result.stdout[-2000:] + result.stderr[-2000:])
        self.assertEqual(result.returncode, 0)

    def godot(self, environment, *arguments):
        return subprocess.run([str(GODOT), "--headless", "--path", str(self.folder), *arguments], capture_output=True, text=True, encoding="utf-8",
                              timeout=120, env=environment, check=False)


if __name__ == "__main__":
    unittest.main()
