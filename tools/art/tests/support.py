"""測試共用的樣本產生器。所有檔案都在暫存目錄即時產生，不使用正式美術。"""
import hashlib
import io
import pathlib
import struct
import sys
import tempfile
import unittest
import zipfile
import zlib

TOOLS = pathlib.Path(__file__).resolve().parents[1]
sys.path.insert(0, str(TOOLS))


def png(width=4, height=3, alpha=False, fill=b"\x10\x80\xf0\xff") -> bytes:
    def chunk(kind, body):
        return struct.pack(">I", len(body)) + kind + body + struct.pack(">I", zlib.crc32(kind + body))

    channels = 4 if alpha else 3
    rows = b"".join(b"\0" + fill[:channels] * width for _ in range(height))
    header = struct.pack(">IIBBBBB", width, height, 8, 6 if alpha else 2, 0, 0, 0)
    return b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", header) + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b"")


def webp(width=4, height=3, alpha=False, lossy=False, padding=0) -> bytes:
    """只有檔頭正確的 WebP，足以測試規格的讀取。padding 用來控制檔案大小。"""
    if lossy:
        body = b"\0\0\0\x9d\x01\x2a" + struct.pack("<HH", width, height) + b"\0" * padding
        kind = b"VP8 "
    else:
        body = b"\x2f" + ((width - 1) | (height - 1) << 14 | alpha << 28).to_bytes(4, "little") + b"\0" * padding
        kind = b"VP8L"
    chunk = kind + struct.pack("<I", len(body)) + body + b"\0" * (len(body) & 1)
    return b"RIFF" + struct.pack("<I", 4 + len(chunk)) + b"WEBP" + chunk


def ctex(width=4, height=3, alpha=False, lossy=False, padding=0, mipmaps=0) -> bytes:
    header = b"GST2" + struct.pack("<IIIIiIII", 1, width, height, 0, -1, 0, 0, 0)
    body = struct.pack("<IHHII", 2, width, height, mipmaps, 5 if alpha else 4)
    for level in range(mipmaps + 1):
        image = webp(max(1, width >> level), max(1, height >> level), alpha, lossy, padding >> level)
        body += struct.pack("<I", len(image)) + image
    return header + body


def pck(files: dict[str, bytes], version=4, flags=2, bodies=True, file_flags=0) -> bytes:
    """bodies 為 False 時只有目錄，等同 APK 內的 assets.sparsepck。"""
    data, directory = b"", struct.pack("<I", len(files))
    for path, body in files.items():
        name = path.encode()
        name += b"\0" * (-len(name) % 4)
        offset = len(data) if bodies else 0
        directory += struct.pack("<I", len(name)) + name + struct.pack("<QQ", offset, len(body)) + hashlib.md5(body).digest()
        directory += struct.pack("<I", file_flags)
        data += body if bodies else b""
    if version == 2:
        base = 96 + len(directory)
        return b"GDPC" + struct.pack("<5IQ", 2, 4, 7, 2, flags, base) + b"\0" * 64 + directory + data
    return b"GDPC" + struct.pack("<5IQQ", version, 4, 7, 2, flags, 104, 104 + len(data)) + b"\0" * 64 + data + directory


def manifest(debug: bool | None = True) -> bytes:
    """最小的二進位 AndroidManifest.xml。debug 為 None 時沒有 debuggable 屬性，等同 Release。"""
    resources = struct.pack("<HHI", 0x0180, 8, 12) + struct.pack("<I", 0x0101000F if debug is not None else 0x01010001)
    attribute = struct.pack("<IIIHBBI", 0xFFFFFFFF, 0, 0xFFFFFFFF, 8, 0, 0x12, 0xFFFFFFFF if debug else 0)
    element = struct.pack("<II", 0xFFFFFFFF, 0) + struct.pack("<HHHHHH", 20, 20, 1, 0, 0, 0) + attribute
    start = struct.pack("<HHI", 0x0102, 16, 16 + len(element)) + struct.pack("<II", 1, 0xFFFFFFFF) + element
    body = resources + start
    return struct.pack("<HHI", 3, 8, 8 + len(body)) + body


def vram_ctex(width=64, height=64, pixel_format=35, body=None) -> bytes:
    """VRAM 壓縮的 ctex，預設為 ASTC 4×4，不含 mipmap。"""
    header = b"GST2" + struct.pack("<IIIIiIII", 1, width, height, 0, -1, 0, 0, 0)
    size = (width // 4) * (height // 4) * 16
    return header + struct.pack("<IHHII", 0, width, height, 0, pixel_format) + (bytes(size) if body is None else body)


def import_pair(source: str, texture: bytes, extension="ctex", key="path") -> dict[str, bytes]:
    """匯入後的檔案與對應表，如同 Godot 匯出的樣子。"""
    target = f".godot/imported/{source.rsplit('/', 1)[-1]}-{hashlib.md5(source.encode()).hexdigest()}.{extension}"
    return {target: texture, source + ".import": f'[remap]\n\nimporter="texture"\n{key}="res://{target}"\n'.encode()}


def apk(files: dict[str, bytes], methods: dict[str, int] | None = None, debug: bool | None = True, abi="arm64-v8a", listing=True, extra=None) -> bytes:
    """files 為遊戲檔案。extra 是 ZIP 內的其他檔案，不經目錄登記。"""
    output = io.BytesIO()
    with zipfile.ZipFile(output, "w") as archive:
        archive.writestr("AndroidManifest.xml", manifest(debug), zipfile.ZIP_DEFLATED)
        archive.writestr(f"lib/{abi}/libgodot_android.so", b"engine" * 100, zipfile.ZIP_DEFLATED)
        for path, body in files.items():
            archive.writestr("assets/" + path, body, (methods or {}).get(path, zipfile.ZIP_STORED))
        if listing:
            archive.writestr("assets/assets.sparsepck", pck(files, bodies=False, flags=6))
        for path, body in (extra or {}).items():
            archive.writestr(path, body)
    return output.getvalue()


class FolderCase(unittest.TestCase):
    """每個測試有自己的暫存目錄，路徑刻意包含空白與中文。"""

    def setUp(self) -> None:
        temporary = tempfile.TemporaryDirectory(prefix="美術 工具 ")
        self.addCleanup(temporary.cleanup)
        self.folder = pathlib.Path(temporary.name)

    def write(self, name: str, content: bytes | str) -> pathlib.Path:
        path = self.folder / name
        path.parent.mkdir(parents=True, exist_ok=True)
        path.write_bytes(content if isinstance(content, bytes) else content.encode())
        return path
