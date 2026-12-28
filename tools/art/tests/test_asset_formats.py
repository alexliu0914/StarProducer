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

    def test_lossy_webp_keeps_its_alpha_flag(self):
        """品質 95 的人物就是這種格式：VP8X 標頭、ALPH 區塊與有損的顏色。"""
        def chunk(kind, body):
            return kind + support.struct.pack("<I", len(body)) + body + b"\0" * (len(body) & 1)

        color = support.webp(20, 30, lossy=True)[12:]
        for extended, alpha in ((chunk(b"VP8X", b"\x10\0\0\0" + bytes([19, 0, 0, 29, 0, 0])), b""), (b"", chunk(b"ALPH", b"\0\0"))):
            body = b"WEBP" + extended + alpha + color
            info = read_image(b"RIFF" + support.struct.pack("<I", len(body)) + body)
            self.assertEqual((info.width, info.height, info.alpha, info.lossy), (20, 30, True, True))

    def test_reads_jpeg(self):
        data = b"\xff\xd8\xff\xe0\0\x04JF\xff\xc0\0\x0b\x08" + support.struct.pack(">HH", 30, 20) + b"\x01\x01\x11\0" + b"\xff\xd9"
        info = read_image(data)
        self.assertEqual((info.format, info.width, info.height, info.lossy), ("jpeg", 20, 30, True))

    def test_png_checksums_are_verified(self):
        data = bytearray(support.png(8, 8))
        data[-13] ^= 1
        with self.assertRaisesRegex(BrokenAsset, "損壞"):
            read_image(bytes(data))

    def test_impossible_lengths_are_reported_as_damage(self):
        header = support.struct.pack(">I", 2) + b"IHDR\0\0"
        short = b"\x89PNG\r\n\x1a\n" + header + support.struct.pack(">I", support.zlib.crc32(b"IHDR\0\0")) + support.png()[33:]
        with self.assertRaises(BrokenAsset):
            read_image(short)

    def test_svg_size(self):
        for text, expected in {
            '<svg xmlns="http://www.w3.org/2000/svg" width="96" height="48"/>': (96, 48), "<svg width='96' height='48px'/>": (96, 48),
            '<svg viewBox="0 0 24 12"/>': (24, 12), '<svg width="100%" height="100%" viewBox="0 0 24 12"/>': (24, 12),
        }.items():
            self.assertEqual(read_svg_size(text), expected)
        for text in ("<html/>", "<svg", "<svg/>", '<svg viewBox="0 0 24"/>', '<svg viewBox="a b c d"/>', '<svg width="1.2.3" height="4"/>'):
            with self.subTest(text), self.assertRaises(BrokenAsset):
                read_svg_size(text)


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


    def test_reads_png_encoded_textures(self):
        def level(width, height):
            image = b"PNG " + support.png(width, height, alpha=True)
            return support.struct.pack("<I", len(image)) + image

        header = support.ctex(8, 4)[:36] + support.struct.pack("<IHHII", 1, 8, 4, 1, 5)
        info = read_ctex(header + level(8, 4) + level(4, 2))
        self.assertEqual((info.data, info.lossy, info.mipmaps), ("png", False, 1))
        with self.assertRaises(BrokenAsset):
            read_ctex(header + level(8, 4) + level(4, 2).replace(b"PNG ", b"ABC "))

    def test_every_mipmap_is_checked(self):
        good = support.ctex(64, 64, mipmaps=2)
        for level in (1, 2):
            image = support.webp(64 >> level, 64 >> level)
            position = good.index(image)
            for label, damaged in {"內容損壞": image[:12] + b"XXXX" + image[16:], "尺寸不符": support.webp(63 >> level, 64 >> level)}.items():
                with self.subTest(level=level, label=label), self.assertRaises(BrokenAsset):
                    read_ctex(good[:position] + damaged + good[position + len(image):])

    def test_vram_textures_must_be_complete(self):
        info = read_ctex(support.vram_ctex())
        self.assertEqual((info.pixel_format, info.lossy), ("ASTC_4x4", True))
        for body in (b"", b"\0" * 100):
            with self.assertRaises(BrokenAsset):
                read_ctex(support.vram_ctex(body=body))
        # 沒有收錄的格式無法核對長度，也不可讓盤點中斷。
        self.assertIsNone(texture_bytes(64, 64, read_ctex(support.vram_ctex(pixel_format=33)).pixel_format, False))


class TextureBytes(unittest.TestCase):
    def test_matches_godot(self):
        # 數值由 Godot 4.7.2 的 Image.get_data_size() 量得，見 docs/ART_COMPRESSION_REPORT.md。
        self.assertEqual(texture_bytes(1672, 941, "RGB8", True), 6290916)
        self.assertEqual(texture_bytes(1136, 1704, "RGBA8", True), 10323472)
        self.assertEqual(texture_bytes(1136, 1704, "RGBA8", False), 7742976)
        self.assertEqual(texture_bytes(1672, 944, "ASTC_4x4", True), 2106064)


if __name__ == "__main__":
    unittest.main()
