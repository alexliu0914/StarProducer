import unittest

import support
from asset_formats import BrokenAsset, read_ctex, read_image, read_svg_size, texture_bytes


class ReadImage(unittest.TestCase):
    def test_reads_size_and_alpha(self):
        for data, expected in [
            (support.png(5, 7), ("png", 5, 7, False, False)), (support.png(5, 7, alpha=True), ("png", 5, 7, True, False)),
            (support.webp(1136, 1704, alpha=True), ("webp", 1136, 1704, True, False)), (support.webp(1672, 941), ("webp", 1672, 941, False, False)),
            (support.webp(1672, 941, lossy=True), ("webp", 1672, 941, False, True)),
        ]:
            info = read_image(data)
            self.assertEqual((info.format, info.width, info.height, info.alpha, info.lossy), expected)

    def test_rejects_damaged_files(self):
        good = support.png(8, 8)
        flipped = bytearray(good)
        flipped[45] ^= 0xFF
        for label, data in {"空檔案": b"", "文字": b"not an image", "PNG 截斷": good[:-20], "PNG 位元錯誤": bytes(flipped),
                            "WebP 截斷": support.webp(8, 8, padding=50)[:-10], "WebP 只有檔頭": b"RIFF\x04\0\0\0WEBP",
                            "JPEG 截斷": b"\xff\xd8\xff\xe0\0\x10JFIF"}.items():
            with self.subTest(label), self.assertRaises(BrokenAsset):
                read_image(data)

    def test_svg_size(self):
        self.assertEqual(read_svg_size('<svg xmlns="x" width="96" height="48">'), (96, 48))
        self.assertEqual(read_svg_size('<svg viewBox="0 0 24 12">'), (24, 12))
        with self.assertRaises(BrokenAsset):
            read_svg_size("<html>")


class ReadCtex(unittest.TestCase):
    def test_reads_what_the_engine_loads(self):
        info = read_ctex(support.ctex(1672, 941, lossy=True, mipmaps=10))
        self.assertEqual((info.width, info.height, info.pixel_format, info.data, info.lossy, info.mipmaps), (1672, 941, "RGB8", "webp", True, 10))
        self.assertEqual(len(info.levels), 11)
        self.assertFalse(read_ctex(support.ctex(8, 8, alpha=True)).lossy)

    def test_rejects_truncated_files(self):
        data = support.ctex(64, 64, padding=100, mipmaps=2)
        for size in (0, 10, 51, 60, len(data) - 1):
            with self.subTest(size), self.assertRaises(BrokenAsset):
                read_ctex(data[:size])


class TextureBytes(unittest.TestCase):
    def test_matches_godot(self):
        # 數值由 Godot 4.7.2 的 Image.get_data_size() 量得，見 docs/ART_COMPRESSION_REPORT.md。
        self.assertEqual(texture_bytes(1672, 941, "RGB8", True), 6290916)
        self.assertEqual(texture_bytes(1136, 1704, "RGBA8", True), 10323472)
        self.assertEqual(texture_bytes(1136, 1704, "RGBA8", False), 7742976)
        self.assertEqual(texture_bytes(1672, 944, "ASTC_4x4", True), 2106064)


if __name__ == "__main__":
    unittest.main()
