import json
import unittest

import support
from audit_assets import audit
from check_art_budget import load_budget

OFFICE = "assets/art/backgrounds/office.webp"


class Audit(support.FolderCase):
    def run_audit(self):
        report = audit(self.folder, load_budget())
        return report, {asset["path"]: asset for asset in report["assets"]}

    def add_import(self, name, texture):
        target = f".godot/imported/{name.rsplit('/', 1)[-1]}-1.ctex"
        self.write(target, texture)
        self.write(name + ".import", f'uid="uid://abc123"\npath="res://{target}"\nmipmaps/generate=true\n')

    def test_empty_projects_are_fine(self):
        report, _ = self.run_audit()
        self.assertEqual((report["assets"], report["duplicates"], report["totals"]), ([], [], {}))

    def test_describes_an_imported_image(self):
        self.write(OFFICE, support.webp(1672, 941))
        texture = support.ctex(1672, 941, lossy=True, mipmaps=10)
        self.add_import(OFFICE, texture)
        asset = self.run_audit()[1][OFFICE]
        self.assertEqual((asset["kind"], asset["width"], asset["height"], asset["alpha"]), ("background", 1672, 941, False))
        self.assertEqual((asset["imported_bytes"], asset["import_lossy"], asset["decoded_bytes"]), (len(texture), True, 6290916))

    def test_memory_follows_the_imported_size(self):
        name = "assets/art/portraits/mu.webp"
        self.write(name, support.webp(1024, 1024))
        self.add_import(name, support.ctex(512, 512, mipmaps=9))
        asset = self.run_audit()[1][name]
        self.assertEqual((asset["width"], asset["imported_size"], asset["decoded_bytes"]), (1024, [512, 512], 1048575))

    def test_android_textures_are_preferred(self):
        self.write(OFFICE, support.webp(64, 64))
        self.write(".godot/imported/a.astc.ctex", support.vram_ctex())
        self.write(".godot/imported/a.s3tc.ctex", b"desktop")
        self.write(OFFICE + ".import", 'path.s3tc="res://.godot/imported/a.s3tc.ctex"\npath.astc="res://.godot/imported/a.astc.ctex"\n')
        self.assertEqual(self.run_audit()[1][OFFICE]["pixel_format"], "ASTC_4x4")

    def test_images_that_were_never_imported_are_still_estimated(self):
        self.write(OFFICE, support.webp(1672, 941))
        asset = self.run_audit()[1][OFFICE]
        self.assertEqual((asset["imported_bytes"], asset["decoded_bytes"]), (None, 6290916))

    def test_chinese_names_and_spaces(self):
        name = "assets/art/backgrounds/夜 景.png"
        self.write(name, support.png())
        self.assertEqual(self.run_audit()[1][name]["kind"], "background")

    def test_finds_exact_duplicates_only(self):
        for name in ("a.png", "b/a 複本.png"):
            self.write("assets/art/backgrounds/" + name, support.png(4, 4))
        self.write("assets/art/backgrounds/c.png", support.png(4, 4, fill=b"\0\0\0\0"))
        self.assertEqual(self.run_audit()[0]["duplicates"], [["assets/art/backgrounds/a.png", "assets/art/backgrounds/b/a 複本.png"]])

    def test_damaged_images_are_reported_without_stopping(self):
        self.write("assets/art/backgrounds/bad.png", support.png()[:-15])
        self.write(OFFICE, support.webp(10, 10))
        _, assets = self.run_audit()
        self.assertIn("截斷", assets["assets/art/backgrounds/bad.png"]["error"])
        self.assertNotIn("error", assets[OFFICE])

    def test_references_include_paths_ids_and_format_strings(self):
        records = [{"id": "bg_office", "file": "backgrounds/office.webp"}, {"id": "char_mu_default_body", "file": "characters/mu/default/body.webp"},
                   {"id": "icon_old", "file": "icons/old.svg", "placeholder": "icons/old.svg"}]
        self.write("data/art_manifest.json", json.dumps({"assets": records}))
        self.write("scenes/office.tscn", 'asset_id = "bg_office"\ntexture = "uid://used"')
        self.write("src/library.gd", 'load("res://assets/fonts/a.otf")\nreturn "char_%s_%s_body" % [who, outfit]')
        for name in (OFFICE, "assets/art/characters/mu/default/body.webp", "assets/art/extra.webp"):
            self.write(name, support.webp(4, 4))
        # 清單寫 webp，實際交付同名的 png 也算使用中。
        self.write("assets/art/backgrounds/office.png", support.png())
        self.write("assets/fonts/a.otf", b"font")
        self.write("assets/by_uid.webp", support.webp(5, 5))
        self.write("assets/by_uid.webp.import", 'uid="uid://used"\n')
        self.write("assets/placeholder/icons/old.svg", '<svg width="96" height="96"/>')
        usage = {path: asset["usage"] for path, asset in self.run_audit()[1].items()}
        self.assertEqual(usage, {
            OFFICE: "manifest", "assets/art/backgrounds/office.png": "manifest", "assets/art/characters/mu/default/body.webp": "dynamic",
            "assets/art/extra.webp": "unreferenced", "assets/fonts/a.otf": "direct", "assets/by_uid.webp": "direct",
            "assets/placeholder/icons/old.svg": "unreferenced"})

    def test_import_and_project_settings_are_compared(self):
        self.write(OFFICE, support.webp(4, 4))
        self.assertTrue(self.run_audit()[1][OFFICE]["import_mismatches"], "沒有匯入設定")
        good = ("compress/mode=1\ncompress/lossy_quality=0.95\nmipmaps/generate=true\nprocess/size_limit=0\nprocess/premult_alpha=false\n"
                "process/channel_remap/red=0\nprocess/channel_remap/green=1\nprocess/channel_remap/blue=2\nprocess/channel_remap/alpha=3\nprocess/normal_map_invert_y=false\n")
        self.write(OFFICE + ".import", good)
        self.write("project.godot", "[rendering]\ntextures/webp_compression/compression_method=6\ntextures/webp_compression/lossless_compression_factor=100.0\n")
        report, assets = self.run_audit()
        self.assertEqual((assets[OFFICE]["import_mismatches"], report["project_mismatches"]), ([], []))
        self.write(OFFICE + ".import", good.replace("mode=1", "mode=0"))
        self.write("project.godot", "[other]\ntextures/webp_compression/compression_method=6\n")
        report, assets = self.run_audit()
        self.assertEqual((len(assets[OFFICE]["import_mismatches"]), len(report["project_mismatches"])), (1, 2))

    def test_settings_that_change_visible_pixels_are_compared(self):
        """預乘透明度、交換色版與縮小都不影響容量檢查，但畫面會不同。以正式素材的匯入設定逐項改壞。"""
        for path in ("assets/art/characters/mu/default/body.webp", OFFICE):
            good = (support.TOOLS.parents[1] / f"{path}.import").read_text(encoding="utf-8")
            self.write(path, support.webp(4, 4))
            self.write(f"{path}.import", good)
            self.assertEqual(self.run_audit()[1][path]["import_mismatches"], [])
            for line, other in (("premult_alpha=false", "premult_alpha=true"), ("channel_remap/red=0", "channel_remap/red=2"), ("size_limit=0", "size_limit=256"),
                                ("normal_map_invert_y=false", "normal_map_invert_y=true")):
                with self.subTest(path=path, setting=other):
                    self.assertIn(line, good)
                    self.write(f"{path}.import", good.replace(line, other))
                    self.assertEqual(len(self.run_audit()[1][path]["import_mismatches"]), 1)

    def test_the_quality_of_each_portrait_is_checked(self):
        """周以辰核准使用 0.98，其他藝人是 0.95。用錯任何一邊都要被發現。"""
        good = (support.TOOLS.parents[1] / "assets/art/characters/mu/default/body.webp.import").read_text(encoding="utf-8")
        self.assertIn("compress/lossy_quality=0.95", good)
        for character, quality, expected in (("zhou", "0.98", 0), ("zhou", "0.95", 1), ("mu", "0.95", 0), ("mu", "0.98", 1), ("tang", "0.9", 1)):
            path = f"assets/art/characters/{character}/default/body.webp"
            self.write(path, support.webp(4, 4))
            self.write(f"{path}.import", good.replace("lossy_quality=0.95", f"lossy_quality={quality}"))
            with self.subTest(character=character, quality=quality):
                self.assertEqual(len(self.run_audit()[1][path]["import_mismatches"]), expected)

    def test_platform_overrides_of_the_encoder_are_found(self):
        text = "[rendering]\ntextures/webp_compression/compression_method=6\ntextures/webp_compression/lossless_compression_factor=100.0\n"
        self.write("project.godot", text + "textures/webp_compression/compression_method.editor=0\n")
        self.assertEqual(len(self.run_audit()[0]["project_mismatches"]), 1)

    def test_never_changes_the_project(self):
        self.write(OFFICE, support.webp(4, 4))
        before = {path: path.stat().st_mtime_ns for path in self.folder.rglob("*")}
        self.run_audit()
        self.assertEqual(before, {path: path.stat().st_mtime_ns for path in self.folder.rglob("*")})


if __name__ == "__main__":
    unittest.main()
