import unittest
import zipfile

import support
from packages import BrokenPackage, read_package

BACKGROUND = support.import_pair("assets/art/backgrounds/office.webp", support.ctex(1672, 941, lossy=True, padding=900))
TEXTURE = next(iter(BACKGROUND))


def by_path(package):
    return {entry.path: entry for entry in package.entries}


class ReadApk(unittest.TestCase):
    def test_traces_imported_textures_back_to_their_source(self):
        package = read_package(support.apk(BACKGROUND))
        entry = by_path(package)[TEXTURE]
        self.assertEqual((entry.source, entry.category), ("assets/art/backgrounds/office.webp", "backgrounds"))
        self.assertEqual((entry.texture["width"], entry.texture["lossy"]), (1672, True))
        self.assertEqual((package.kind, package.architectures, package.build_mode, package.engine, package.problems),
                         ("apk", ("arm64-v8a",), "debug", "4.7.2", ()))

    def test_traces_platform_specific_textures(self):
        for key in ("path.astc", "path.etc2"):
            files = support.import_pair("assets/art/backgrounds/office.webp", support.vram_ctex(), key=key)
            entries = by_path(read_package(support.apk(files)))
            self.assertEqual(entries[next(iter(files))].source, "assets/art/backgrounds/office.webp")

    def test_measures_stored_and_unpacked_size_for_every_method(self):
        text = b"0123456789" * 500
        files = {"data/a.json": text, "data/b.json": text, "data/c.json": text, "data/d.json": text}
        methods = dict(zip(files, (zipfile.ZIP_STORED, zipfile.ZIP_DEFLATED, zipfile.ZIP_BZIP2, zipfile.ZIP_LZMA)))
        entries = by_path(read_package(support.apk(files, methods)))
        self.assertEqual([entries[path].method for path in files], ["stored", "deflated", "bzip2", "lzma"])
        self.assertEqual({entries[path].raw for path in files}, {5000})
        self.assertEqual(entries["data/a.json"].stored, 5000)
        for path in list(files)[1:]:
            self.assertLess(entries[path].stored, 1000)

    def test_every_byte_is_accounted_for(self):
        data = support.apk(BACKGROUND | {"src/game.gdc": b"x" * 300})
        package = read_package(data)
        self.assertEqual(sum(entry.stored for entry in package.entries) + package.overhead, len(data))
        self.assertGreater(package.overhead, 0)

    def test_tells_debug_from_release(self):
        for debug, expected in ((True, "debug"), (False, "release"), (None, "release")):
            self.assertEqual(read_package(support.apk({}, debug=debug)).build_mode, expected)

    def test_reports_files_the_directory_does_not_match(self):
        self.assertIn("找不到", read_package(support.apk(BACKGROUND, listing=False)).problems[0])
        hidden = read_package(support.apk(BACKGROUND, extra={"assets/secret.bin": b"draft"}))
        self.assertEqual(hidden.problems, ("secret.bin 不在目錄內",))
        original = support.apk({"data/a.json": b"AAAAAAAA"})
        self.assertIn("內容不同", read_package(_replace(original, "assets/data/a.json", b"BBBBBBBB")).problems[0])
        self.assertIn("但 APK 裡沒有", read_package(_replace(original, "assets/data/a.json", None)).problems[0])

    def test_duplicate_entries_are_reported(self):
        import warnings
        with warnings.catch_warnings():
            warnings.simplefilter("ignore")
            data = support.apk({"data/a.json": b"{}"}, extra={"assets/data/a.json": b"{}"})
        self.assertIn("重複", read_package(data).problems[0])

    def test_rejects_damaged_files(self):
        good = support.apk(BACKGROUND | {"data/a.json": b"a" * 5000}, {"data/a.json": zipfile.ZIP_DEFLATED})
        position = good.index(b"assets/data/a.json") + 25
        damaged = good[:position] + b"\xff" * 8 + good[position + 8:]
        for label, data in {"空檔案": b"", "文字": b"hello", "截斷": good[:-200], "壓縮資料損壞": damaged}.items():
            with self.subTest(label), self.assertRaises(BrokenPackage):
                read_package(data)


class ReadPck(unittest.TestCase):
    def test_reads_every_supported_version(self):
        files = BACKGROUND | {"data/劇情 第一章.json": b"{}"}
        for version, flags in ((2, 0), (3, 2), (4, 2)):
            with self.subTest(version):
                package = read_package(support.pck(files, version, flags))
                self.assertEqual(set(by_path(package)), set(files))
                self.assertEqual(by_path(package)[TEXTURE].source, "assets/art/backgrounds/office.webp")
                self.assertEqual((package.kind, package.problems), ("pck", ()))

    def test_encrypted_packs_are_never_called_safe(self):
        with self.assertRaisesRegex(BrokenPackage, "加密"):
            read_package(support.pck(BACKGROUND, flags=3))
        with self.assertRaisesRegex(BrokenPackage, "加密"):
            read_package(support.pck(BACKGROUND, file_flags=1))

    def test_changed_contents_do_not_match_the_directory(self):
        data = support.pck({"data/a.json": b"AAAAAAAA"}).replace(b"AAAAAAAA", b"BBBBBBBB")
        self.assertIn("MD5", read_package(data).problems[0])

    def test_rejects_damaged_packs(self):
        good = support.pck(BACKGROUND, version=2, flags=0)
        far = support.pck(BACKGROUND)
        with self.assertRaises(BrokenPackage):
            read_package(far[:32] + b"\xff" * 8 + far[40:])
        for label, data in {"截斷": good[:-10], "目錄截斷": good[:120], "未知版本": good[:4] + b"\x09" + good[5:]}.items():
            with self.subTest(label), self.assertRaises(BrokenPackage):
                read_package(data)

    def test_looks_inside_nested_packs(self):
        inner = support.pck(support.import_pair("art/source/草稿.png", support.ctex()))
        package = read_package(support.apk({"extra.pck": inner}))
        nested = [entry for entry in package.entries if entry.path.startswith("extra.pck/") and entry.texture]
        self.assertEqual([entry.source for entry in nested], ["extra.pck/art/source/草稿.png"])
        self.assertEqual(sum(entry.stored for entry in package.entries if entry.path.startswith("extra.pck")), len(inner))
        zipped = read_package(support.apk({"extra.zip": _replace(support.apk({}), "AndroidManifest.xml", None)}))
        self.assertIn("extra.zip/lib/arm64-v8a/libgodot_android.so", by_path(zipped))
        broken = read_package(support.apk({"extra.pck": b"GDPC broken"}))
        self.assertIn("無法檢查", broken.problems[0])


def _replace(data: bytes, name: str, body: bytes | None) -> bytes:
    import io
    output = io.BytesIO()
    with zipfile.ZipFile(io.BytesIO(data)) as source, zipfile.ZipFile(output, "w") as target:
        for info in source.infolist():
            if info.filename != name:
                target.writestr(info, source.read(info))
            elif body is not None:
                target.writestr(info, body)
    return output.getvalue()


if __name__ == "__main__":
    unittest.main()
