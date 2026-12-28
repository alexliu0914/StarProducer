"""拆解 APK 與 PCK，逐檔列出實際占用的容量，並追溯每個匯入檔的原始素材。

APK 裡的遊戲素材已改名為雜湊檔名。只看檔名無法判斷來源，因此以套件內的 .import 對應表追溯，
再與 assets.sparsepck 的檔案目錄交叉核對。
"""
from __future__ import annotations

import hashlib
import io
import lzma
import re
import struct
import zipfile
import zlib
from dataclasses import dataclass, replace

from asset_formats import BrokenAsset, read_ctex

PCK_MAGIC = b"GDPC"
PACK_ENCRYPTED, PACK_SPARSE = 1, 4
FILE_ENCRYPTED, FILE_REMOVED = 1, 2
SPARSE_INDEX = "assets.sparsepck"
# 由匯出範本或匯出器直接寫入，不列在遊戲檔案的目錄。
TEMPLATE_FILES = {"_cl_"}
METHODS = {zipfile.ZIP_STORED: "stored", zipfile.ZIP_DEFLATED: "deflated", zipfile.ZIP_BZIP2: "bzip2", zipfile.ZIP_LZMA: "lzma"}
AUDIO = (".ogg", ".oggvorbisstr", ".mp3", ".mp3str", ".wav", ".sample")
FONTS = (".fontdata", ".ttf", ".otf", ".woff", ".woff2")
IMAGES = (".ctex", ".png", ".webp", ".jpg", ".jpeg", ".svg")
# android:debuggable 的資源編號，只有 Debug 範本的 AndroidManifest.xml 會設定。
DEBUGGABLE = 0x0101000F


class BrokenPackage(ValueError):
    """套件不完整、已加密或格式未知，無法宣稱檢查過內容。"""


@dataclass(frozen=True)
class Entry:
    """套件中的一個檔案。path 為 res:// 之後的路徑，不屬於遊戲內容的檔案則為 ZIP 內的路徑。"""

    path: str
    stored: int
    raw: int
    method: str
    sha256: str
    game: bool
    # 匯入檔對應的原始素材路徑，其餘檔案與 path 相同。
    source: str
    category: str
    # ctex 的規格，其他檔案為 None。讀不出來時只有 error。
    texture: dict | None = None


@dataclass(frozen=True)
class Package:
    kind: str
    size: int
    sha256: str
    entries: tuple[Entry, ...]
    architectures: tuple[str, ...]
    build_mode: str
    engine: str
    # 不影響容量，但代表內容無法完整核對的情況。
    problems: tuple[str, ...]

    @property
    def overhead(self) -> int:
        """檔頭、對齊與簽章區塊，不屬於任何檔案。"""
        return self.size - sum(entry.stored for entry in self.entries)


@dataclass(frozen=True)
class _File:
    path: str
    body: bytes
    stored: int
    method: str
    game: bool


@dataclass
class _Contents:
    kind: str
    files: list[_File]
    engine: str
    problems: list[str]
    architectures: tuple[str, ...] = ()
    build_mode: str = "unknown"


def read_package(data: bytes) -> Package:
    contents = _read_contents(data)
    return Package(contents.kind, len(data), hashlib.sha256(data).hexdigest(), tuple(_resolve(contents.files)),
                   contents.architectures, contents.build_mode, contents.engine, tuple(contents.problems))


def _read_contents(data: bytes) -> _Contents:
    if data[:4] == PCK_MAGIC:
        contents = _read_pck(data)
    elif zipfile.is_zipfile(io.BytesIO(data)):
        contents = _read_zip(data)
    else:
        raise BrokenPackage("不是 APK 或 PCK，或檔案已損壞")
    _expand_nested(contents)
    return contents


def _read_zip(data: bytes) -> _Contents:
    try:
        with zipfile.ZipFile(io.BytesIO(data)) as archive:
            items = [(info, archive.read(info)) for info in archive.infolist() if not info.is_dir()]
    except (zipfile.BadZipFile, zlib.error, lzma.LZMAError, EOFError, OSError, ValueError, RuntimeError) as error:
        raise BrokenPackage(f"ZIP 無法完整讀取：{error}") from error
    bodies = {info.filename: body for info, body in items}
    apk = "AndroidManifest.xml" in bodies
    prefix = "assets/" if apk else ""
    files = [_File(info.filename.removeprefix(prefix), body, info.compress_size,
                   METHODS.get(info.compress_type, f"method_{info.compress_type}"), info.filename.startswith(prefix)) for info, body in items]
    names = [info.filename for info, _ in items]
    problems = [f"重複的項目 {name}" for name in sorted({name for name in names if names.count(name) > 1})]
    engine = "unknown"
    if prefix + SPARSE_INDEX in bodies:
        engine, listing = _read_directory(bodies[prefix + SPARSE_INDEX])
        problems += _cross_check(listing, {file.path: file.body for file in files if file.game})
    elif apk:
        problems.append(f"找不到 {SPARSE_INDEX}，無法核對遊戲檔案的完整清單")
    native = tuple(sorted({name.split("/")[1] for name in bodies if re.match(r"lib/[^/]+/", name)}))
    mode = _build_mode(bodies["AndroidManifest.xml"]) if apk else "unknown"
    return _Contents("apk" if apk else "zip", files, engine, problems, native, mode)


def _read_pck(data: bytes) -> _Contents:
    engine, listing = _read_directory(data)
    files, problems = [], []
    for path, offset, size, digest in listing:
        body = data[offset:offset + size]
        if len(body) != size:
            raise BrokenPackage(f"PCK 被截斷：{path}")
        if hashlib.md5(body, usedforsecurity=False).digest() != digest:
            problems.append(f"{path} 的內容與目錄的 MD5 不符")
        files.append(_File(path, body, size, "stored", True))
    return _Contents("pck", files, engine, problems)


def _read_directory(data: bytes) -> tuple[str, list[tuple[str, int, int, bytes]]]:
    """Godot 的 PCK 目錄，第 2 到 4 版。APK 的 assets.sparsepck 只有目錄，檔案本身在 ZIP 內。"""
    try:
        if data[:4] != PCK_MAGIC:
            raise BrokenPackage("PCK 檔頭錯誤")
        version, major, minor, patch, flags, base = struct.unpack_from("<5IQ", data, 4)
        if version not in (2, 3, 4):
            raise BrokenPackage(f"不支援第 {version} 版的 PCK")
        if flags & PACK_ENCRYPTED:
            raise BrokenPackage("PCK 目錄已加密，無法檢查內容")
        position = 32 + 64 if version == 2 else struct.unpack_from("<Q", data, 32)[0]
        count = struct.unpack_from("<I", data, position)[0]
        position += 4
        listing = []
        for _ in range(count):
            length = struct.unpack_from("<I", data, position)[0]
            path = data[position + 4:position + 4 + length].rstrip(b"\0").decode("utf-8").removeprefix("res://")
            position += 4 + length
            offset, size, digest, file_flags = struct.unpack_from("<QQ16sI", data, position)
            position += 36
            if file_flags & FILE_ENCRYPTED:
                raise BrokenPackage(f"{path} 已加密，無法檢查內容")
            if not file_flags & FILE_REMOVED:
                listing.append((path, base + offset, size, digest))
    except (struct.error, UnicodeDecodeError, OverflowError) as error:
        raise BrokenPackage("PCK 目錄損壞") from error
    return f"{major}.{minor}.{patch}", listing


def _cross_check(listing: list[tuple[str, int, int, bytes]], bodies: dict[str, bytes]) -> list[str]:
    """目錄與 ZIP 必須互相對得上，兩邊都沒有多出或缺少的遊戲檔案。"""
    problems = []
    for path, _, size, digest in listing:
        body = bodies.get(path)
        if body is None:
            problems.append(f"目錄列出 {path}，但 APK 裡沒有")
        elif len(body) != size or hashlib.md5(body, usedforsecurity=False).digest() != digest:
            problems.append(f"{path} 與目錄記錄的內容不同")
    unlisted = sorted(set(bodies) - {path for path, *_ in listing} - {SPARSE_INDEX} - TEMPLATE_FILES)
    return problems + [f"{path} 不在目錄內" for path in unlisted]


def _expand_nested(contents: _Contents) -> None:
    """套件裡若還有 PCK 或 ZIP，一併列出內容。讀不出來就記為問題，不可當作沒事。"""
    for file in list(contents.files):
        if not file.game or file.path == SPARSE_INDEX or file.body[:4] not in (PCK_MAGIC, b"PK\x03\x04"):
            continue
        try:
            inner = _read_contents(file.body)
        except BrokenPackage as error:
            contents.problems.append(f"{file.path} 是封裝資源，但無法檢查：{error}")
            continue
        contents.problems += [f"{file.path}：{problem}" for problem in inner.problems]
        # 容量已計入外層檔案，因此占用記為 0，只供檢查來源。
        contents.files += [replace(item, path=f"{file.path}/{item.path}", stored=0, game=True) for item in inner.files]


def _resolve(files: list[_File]) -> list[Entry]:
    sources = {}
    packs = [file.path + "/" for file in files if file.game and file.path.endswith((".pck", ".zip"))]
    for file in files:
        if file.game and file.path.endswith((".import", ".remap")):
            pack = next((pack for pack in packs if file.path.startswith(pack)), "")
            for target in re.findall(r'^path(?:\.\w+)?="res://([^"]+)"', file.body.decode("utf-8", "replace"), re.M):
                sources[pack + target] = file.path.rsplit(".", 1)[0]
    entries = []
    for file in files:
        source = sources.get(file.path, file.path)
        entries.append(Entry(file.path, file.stored, len(file.body), file.method, hashlib.sha256(file.body).hexdigest(),
                             file.game, source, _category(file, source), _texture(file)))
    return entries


def _texture(file: _File) -> dict | None:
    if not file.path.endswith(".ctex"):
        return None
    try:
        info = read_ctex(file.body)
    except BrokenAsset as error:
        return {"error": str(error)}
    return {"width": info.width, "height": info.height, "pixel_format": info.pixel_format, "data": info.data,
            "lossy": info.lossy, "mipmaps": info.mipmaps}


def _category(file: _File, source: str) -> str:
    if not file.game:
        if file.path.startswith("lib/"):
            return "engine"
        return "android"
    path, target = file.path.lower(), source.lower()
    if path.startswith("icudt"):
        return "engine"
    if path.endswith((".import", ".remap")) or path in (SPARSE_INDEX, "project.binary", "_cl_") or path.startswith(".godot/") and path.endswith((".cfg", ".bin")):
        return "metadata"
    if path.endswith(FONTS) or target.endswith(FONTS):
        return "fonts"
    if path.endswith(AUDIO) or target.endswith(AUDIO):
        return "audio"
    if path.endswith(IMAGES):
        for part, category in (("assets/art/backgrounds/", "backgrounds"), ("assets/art/characters/", "characters"),
                               ("assets/art/portraits/", "portraits"), ("assets/art/cg/", "story_cg"),
                               ("icon", "icons")):
            if part in target:
                return category
        return "other_images"
    if path.endswith((".gdc", ".gd")):
        return "scripts"
    if path.startswith("data/"):
        return "data"
    if path.endswith((".scn", ".res", ".tscn", ".tres")):
        return "scenes"
    return "others"


def _build_mode(manifest: bytes) -> str:
    """從二進位的 AndroidManifest.xml 判斷 Debug 或 Release。"""
    try:
        position = struct.unpack_from("<H", manifest, 2)[0]
        names: tuple[int, ...] = ()
        while position + 8 <= len(manifest):
            kind, header, size = struct.unpack_from("<HHI", manifest, position)
            if size < 8:
                return "unknown"
            if kind == 0x0180:  # 屬性名稱對應的資源編號。
                names = struct.unpack_from(f"<{(size - header) // 4}I", manifest, position + header)
            elif kind == 0x0102:  # 元素開頭。
                start, width, count = struct.unpack_from("<HHH", manifest, position + header + 8)
                for index in range(count):
                    attribute = position + header + start + index * width
                    name = struct.unpack_from("<I", manifest, attribute + 4)[0]
                    if name < len(names) and names[name] == DEBUGGABLE:
                        return "debug" if struct.unpack_from("<I", manifest, attribute + 16)[0] else "release"
            position += size
    except struct.error:
        return "unknown"
    return "release" if names else "unknown"
