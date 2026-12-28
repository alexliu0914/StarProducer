"""讀取圖片與 Godot 匯入檔的規格。只用標準函式庫，CI 不必安裝套件。

只解析檔頭與結構，不還原像素。截斷或結構損壞會丟出 BrokenAsset。
"""
from __future__ import annotations

import functools
import re
import struct
import xml.etree.ElementTree
import zlib
from dataclasses import dataclass, field

RASTER = {".png", ".webp", ".jpg", ".jpeg"}
# Image::Format 的編號，取自 Godot 4.7.2 的 core/io/image.h。
FORMAT_NAMES = {
    0: "L8", 1: "LA8", 2: "R8", 3: "RG8", 4: "RGB8", 5: "RGBA8",
    22: "BPTC_RGBA", 30: "ETC2_RGB8", 31: "ETC2_RGBA8", 35: "ASTC_4x4", 37: "ASTC_8x8",
}
PIXEL_BYTES = {"L8": 1, "LA8": 2, "R8": 1, "RG8": 2, "RGB8": 3, "RGBA8": 4}
# 區塊壓縮格式：每塊的邊長與位元組數。
BLOCKS = {"BPTC_RGBA": (4, 16), "ETC2_RGB8": (4, 8), "ETC2_RGBA8": (4, 16), "ASTC_4x4": (4, 16), "ASTC_8x8": (8, 16)}
CTEX_DATA = {0: "image", 1: "png", 2: "webp", 3: "basis_universal"}


class BrokenAsset(ValueError):
    """檔案不完整或不是宣稱的格式。"""


def _broken_when_malformed(read):
    """欄位長度或數值不合理時，一律回報為損壞的素材。"""
    @functools.wraps(read)
    def wrapper(*arguments):
        try:
            return read(*arguments)
        except BrokenAsset:
            raise
        except (struct.error, ValueError, IndexError, OverflowError) as error:
            raise BrokenAsset(f"內容不合理：{error}") from error
    return wrapper


@dataclass(frozen=True)
class ImageInfo:
    format: str
    width: int
    height: int
    alpha: bool
    lossy: bool


@dataclass(frozen=True)
class CtexInfo:
    width: int
    height: int
    pixel_format: str
    data: str
    lossy: bool
    # 每一層的位元組數，第一層是原尺寸。VRAM 格式與 Basis Universal 合成一筆。
    levels: tuple[int, ...] = field(default=())
    mipmaps: int = 0


@_broken_when_malformed
def read_image(data: bytes) -> ImageInfo:
    if data[:8] == b"\x89PNG\r\n\x1a\n":
        return _read_png(data)
    if data[:4] == b"RIFF" and data[8:12] == b"WEBP":
        return _read_webp(data)
    if data[:3] == b"\xff\xd8\xff":
        return _read_jpeg(data)
    raise BrokenAsset("無法辨識的圖片格式")


def _read_png(data: bytes) -> ImageInfo:
    position, header, transparent, pixels = 8, None, False, zlib.decompressobj()
    while True:
        if position + 12 > len(data):
            raise BrokenAsset("PNG 被截斷")
        size, kind = struct.unpack_from(">I4s", data, position)
        if position + 12 + size > len(data):
            raise BrokenAsset("PNG 被截斷")
        body = data[position + 8:position + 8 + size]
        checksum = data[position + 8 + size:position + 12 + size]
        if zlib.crc32(kind + body) != int.from_bytes(checksum, "big"):
            raise BrokenAsset(f"PNG 的 {kind.decode('latin-1')} 區塊損壞")
        if kind == b"IHDR":
            header = struct.unpack(">IIBBBBB", body)
        elif kind == b"tRNS":
            transparent = True
        elif kind == b"IDAT":
            try:
                pixels.decompress(body)
            except zlib.error as error:
                raise BrokenAsset("PNG 的像素資料損壞") from error
        elif kind == b"IEND":
            break
        position += 12 + size
    if header is None or not pixels.eof:
        raise BrokenAsset("PNG 缺少檔頭或像素資料")
    return ImageInfo("png", header[0], header[1], transparent or header[3] in (4, 6), False)


def _read_webp(data: bytes) -> ImageInfo:
    # RIFF 的長度不含前 8 個位元組，奇數長度的區塊補一個位元組。
    if struct.unpack_from("<I", data, 4)[0] + 8 > len(data):
        raise BrokenAsset("WebP 被截斷")
    position, size, alpha, lossy = 12, None, False, None
    while position + 8 <= len(data):
        kind, length = struct.unpack_from("<4sI", data, position)
        body = data[position + 8:position + 8 + length]
        if len(body) != length:
            raise BrokenAsset("WebP 的區塊被截斷")
        if kind == b"VP8X" and length >= 10:
            alpha = alpha or bool(body[0] & 0x10)
            size = (int.from_bytes(body[4:7], "little") + 1, int.from_bytes(body[7:10], "little") + 1)
        elif kind == b"VP8L" and length >= 5:
            if body[0] != 0x2F:
                raise BrokenAsset("WebP 無損資料損壞")
            bits = int.from_bytes(body[1:5], "little")
            size, lossy = ((bits & 0x3FFF) + 1, (bits >> 14 & 0x3FFF) + 1), False
            alpha = alpha or bool(bits >> 28 & 1)
        elif kind == b"VP8 " and length >= 10:
            if body[3:6] != b"\x9d\x01\x2a":
                raise BrokenAsset("WebP 有損資料損壞")
            width, height = struct.unpack_from("<HH", body, 6)
            size, lossy = (width & 0x3FFF, height & 0x3FFF), True
        elif kind == b"ALPH":
            alpha = True
        position += 8 + length + (length & 1)
    if size is None or lossy is None:
        raise BrokenAsset("WebP 沒有像素資料")
    return ImageInfo("webp", size[0], size[1], alpha, lossy)


def _read_jpeg(data: bytes) -> ImageInfo:
    if data.rstrip(b"\x00")[-2:] != b"\xff\xd9":
        raise BrokenAsset("JPEG 被截斷")
    position = 2
    while position + 9 < len(data):
        marker = data[position + 1]
        if data[position] != 0xFF:
            break
        if 0xC0 <= marker <= 0xCF and marker not in (0xC4, 0xC8, 0xCC):
            height, width = struct.unpack_from(">HH", data, position + 5)
            return ImageInfo("jpeg", width, height, False, True)
        position += 2 + struct.unpack_from(">H", data, position + 2)[0]
    raise BrokenAsset("JPEG 沒有尺寸資訊")


@_broken_when_malformed
def read_svg_size(text: str) -> tuple[int, int]:
    """以 width 與 height 屬性為準。沒有或使用百分比時用 viewBox。"""
    try:
        root = xml.etree.ElementTree.fromstring(text)
    except xml.etree.ElementTree.ParseError as error:
        raise BrokenAsset(f"SVG 無法解析：{error}") from error
    if root.tag.rsplit("}", 1)[-1] != "svg":
        raise BrokenAsset("不是 SVG")
    size = [re.fullmatch(r"\s*(\d+(?:\.\d+)?)(?:px)?\s*", root.get(name, "")) for name in ("width", "height")]
    if all(size):
        return tuple(round(float(match[1])) for match in size)
    box = re.split(r"[\s,]+", root.get("viewBox", "").strip())
    if len(box) != 4:
        raise BrokenAsset("SVG 沒有尺寸")
    return round(float(box[2])), round(float(box[3]))


def read_ctex(data: bytes) -> CtexInfo:
    return _walk_ctex(data)[0]


def ctex_payloads(data: bytes) -> list[bytes]:
    """逐層取出內嵌的 PNG 或 WebP，用來檢查玩家實際看到的像素。"""
    info, payloads = _walk_ctex(data)
    if info.data not in ("png", "webp"):
        raise BrokenAsset(f"{info.data} 沒有內嵌圖片")
    return payloads


@_broken_when_malformed
def _walk_ctex(data: bytes) -> tuple[CtexInfo, list[bytes]]:
    """CompressedTexture2D 的檔案格式，見 Godot 的 resource_importer_texture.cpp。"""
    if data[:4] != b"GST2" or len(data) < 52:
        raise BrokenAsset("不是 Godot 的 ctex")
    # 魔術字、版本、寬、高、旗標、mipmap 上限與三個保留欄位之後才是圖片資料。
    kind, width, height, mipmaps, pixel_format = struct.unpack_from("<IHHII", data, 36)
    name = CTEX_DATA.get(kind)
    if name is None:
        raise BrokenAsset(f"ctex 的資料格式 {kind} 未知")
    position, payloads = 52, []
    format_name = FORMAT_NAMES.get(pixel_format, f"format_{pixel_format}")
    if name == "image":
        payloads.append(data[position:])
        expected = texture_bytes(width, height, format_name, mipmaps > 0)
        if expected is not None and len(payloads[0]) != expected:
            raise BrokenAsset("ctex 的像素資料長度不符")
    else:
        for _ in range(1 if name == "basis_universal" else mipmaps + 1):
            if position + 4 > len(data):
                raise BrokenAsset("ctex 被截斷")
            size = struct.unpack_from("<I", data, position)[0]
            payload = data[position + 4:position + 4 + size]
            if len(payload) != size:
                raise BrokenAsset("ctex 被截斷")
            if name == "png":
                # Godot 的 PNG 在檔頭之前另外加上 4 個位元組。
                if payload[:4] != b"PNG ":
                    raise BrokenAsset("ctex 內的 PNG 標記不符")
                payload = payload[4:]
            payloads.append(payload)
            position += 4 + size
    lossy = True
    if name in ("png", "webp"):
        # 每一層都是獨立的圖片。只看第一層會漏掉損壞的 mipmap，縮小顯示時才出現。
        images = [read_image(payload) for payload in payloads]
        for level, image in enumerate(images):
            if (image.width, image.height) != (max(1, width >> level), max(1, height >> level)):
                raise BrokenAsset(f"ctex 第 {level} 層的尺寸不符")
        lossy = images[0].lossy
    if name == "image" and format_name in PIXEL_BYTES:
        lossy = False
    info = CtexInfo(width, height, format_name, name, lossy,
                    tuple(len(payload) for payload in payloads), mipmaps)
    return info, payloads


def texture_bytes(width: int, height: int, pixel_format: str, mipmaps: bool) -> int | None:
    """解碼後的大小，mipmap 一直算到 1×1，與 Godot 的 Image::get_image_data_size 相同。沒有收錄的格式回傳 None。"""
    if pixel_format not in BLOCKS and pixel_format not in PIXEL_BYTES:
        return None
    total = 0
    while True:
        if pixel_format in BLOCKS:
            side, block = BLOCKS[pixel_format]
            total += -(-width // side) * -(-height // side) * block
        else:
            total += width * height * PIXEL_BYTES[pixel_format]
        if not mipmaps or (width == 1 and height == 1):
            return total
        width, height = max(1, width // 2), max(1, height // 2)
