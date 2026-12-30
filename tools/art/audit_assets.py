#!/usr/bin/env python3
"""盤點遊戲素材：容量、解析度、校驗碼、重複、引用與解碼後的記憶體估算。只用標準函式庫。

只讀取，不修改也不刪除任何檔案。先執行過 Godot 匯入時，會一併列出匯入後的大小。
用法：python3 tools/art/audit_assets.py --json build/art/audit.json
"""
from __future__ import annotations

import argparse
import collections
import hashlib
import json
import pathlib
import re
import subprocess
import sys

from asset_formats import RASTER, BrokenAsset, read_ctex, read_image, read_svg_size, texture_bytes
from check_art_budget import ROOT, InvalidBudget, expected_import, kind_of, load_budget, mismatches

AUDIO = {".ogg", ".mp3", ".wav"}
FONTS = {".ttf", ".otf", ".woff", ".woff2"}
CODE = {".gd", ".tscn", ".tres", ".godot", ".cfg", ".json"}
CODE_ROOTS = ("src", "scenes", "data", "assets")
MANIFEST = "data/art_manifest.json"


def type_of(path: pathlib.PurePath) -> str | None:
    suffix = path.suffix.lower()
    if suffix in RASTER or suffix == ".svg":
        return "image"
    return "audio" if suffix in AUDIO else "font" if suffix in FONTS else None


def audit(root: pathlib.Path, budget: dict) -> dict:
    files = sorted(path for path in (root / "assets").rglob("*") if path.is_file() and type_of(path))
    references = References(root)
    assets = [_describe(root, path, budget, references) for path in files]
    groups = collections.defaultdict(list)
    for asset in assets:
        groups[asset["sha256"]].append(asset["path"])
    totals = collections.defaultdict(lambda: {"count": 0, "bytes": 0, "imported_bytes": 0, "decoded_bytes": 0, "not_imported": 0})
    for asset in assets:
        total = totals[asset["kind"]]
        total["count"] += 1
        total["bytes"] += asset["bytes"]
        total["imported_bytes"] += asset["imported_bytes"] or 0
        total["not_imported"] += asset["imported_bytes"] is None
        total["decoded_bytes"] += asset.get("decoded_bytes") or 0
    return {"report": "audit", "schema": 1, "assets": assets, "totals": dict(sorted(totals.items())),
            "project_mismatches": mismatches(budget["project_settings"], _project_settings(root)),
            "duplicates": sorted(group for group in groups.values() if len(group) > 1), "repository": _tracked_sizes(root)}


def _describe(root: pathlib.Path, path: pathlib.Path, budget: dict, references: "References") -> dict:
    name, data = path.relative_to(root).as_posix(), path.read_bytes()
    kind = kind_of(name, budget)
    settings, imported = _import_settings(root, path)
    usage, evidence = references.find(name, settings.get("uid", "").strip('"'))
    asset = {
        "path": name, "type": type_of(path), "kind": kind["id"] if kind else type_of(path), "bytes": len(data),
        "sha256": hashlib.sha256(data).hexdigest(), "imported_bytes": imported.stat().st_size if imported else None,
        "usage": usage, "evidence": evidence,
    }
    if asset["type"] != "image":
        return asset
    asset["import_mismatches"] = mismatches(expected_import(name, kind, budget), settings) if kind else []
    try:
        if path.suffix.lower() == ".svg":
            width, height = read_svg_size(data.decode("utf-8", "replace"))
            asset |= {"width": width, "height": height, "alpha": True, "lossy_source": False}
        else:
            info = read_image(data)
            asset |= {"width": info.width, "height": info.height, "alpha": info.alpha, "lossy_source": info.lossy}
        texture = read_ctex(imported.read_bytes()) if imported else None
    except BrokenAsset as error:
        return asset | {"error": str(error)}
    # 匯入檔記錄了引擎實際使用的尺寸與格式。匯入設定可以縮小圖片，因此不可用原始檔的尺寸計算。
    # 沒有匯入檔時，以原始尺寸與有無透明推算。
    width, height = (texture.width, texture.height) if texture else (asset["width"], asset["height"])
    pixel_format = texture.pixel_format if texture else "RGBA8" if asset["alpha"] else "RGB8"
    mipmaps = texture.mipmaps > 0 if texture else settings.get("mipmaps/generate", "true") == "true"
    return asset | {
        "imported_size": [texture.width, texture.height] if texture else None, "pixel_format": pixel_format, "mipmaps": mipmaps, "import_lossy": texture.lossy if texture else None,
        "decoded_bytes": texture_bytes(width, height, pixel_format, mipmaps),
    }


def _project_settings(root: pathlib.Path) -> dict[str, str]:
    """project.godot 的設定，鍵包含所在的區段。"""
    settings, section = {}, ""
    path = root / "project.godot"
    for line in path.read_text(encoding="utf-8").splitlines() if path.is_file() else []:
        if match := re.fullmatch(r"\[(\w+)\]", line.strip()):
            section = match[1]
        elif match := re.match(r"([\w/.]+)=(.*)$", line):
            settings[f"{section}/{match[1]}"] = match[2]
    return settings


def _import_settings(root: pathlib.Path, path: pathlib.Path) -> tuple[dict[str, str], pathlib.Path | None]:
    sidecar = path.with_name(path.name + ".import")
    if not sidecar.exists():
        return {}, None
    settings = dict(re.findall(r"^([\w/.]+)=(.*)$", sidecar.read_text(encoding="utf-8"), re.M))
    # 有平台版本時取 Android 使用的那一份。
    for key in ("path.astc", "path.etc2", "path"):
        if key in settings:
            target = root / settings[key].strip('"').removeprefix("res://")
            return settings, target if target.is_file() else None
    return settings, None


class References:
    """尋找素材的引用。動態組成的路徑以清單與程式中的格式字串推斷，結果只供人工確認。"""

    def __init__(self, root: pathlib.Path) -> None:
        paths = [root / "project.godot"] + [path for folder in CODE_ROOTS for path in sorted((root / folder).rglob("*")) if path.suffix in CODE]
        self._texts = {path.relative_to(root).as_posix(): path.read_text(encoding="utf-8", errors="replace") for path in paths if path.is_file()}
        self._files: dict[str, list[str]] = collections.defaultdict(list)
        manifest = root / MANIFEST
        records = json.loads(manifest.read_text(encoding="utf-8"))["assets"] if manifest.is_file() else []
        for record in records:
            # 遊戲也接受與清單同名的 png。
            self._files["assets/art/" + record["file"].rsplit(".", 1)[0]].append(record["id"])
            if record.get("placeholder"):
                self._files["assets/placeholder/" + record["placeholder"].rsplit(".", 1)[0]].append(record["id"])
        code = "\n".join(text for name, text in self._texts.items() if name.endswith(".gd"))
        self._patterns = {literal: re.compile(re.escape(literal).replace("%s", r"\w+") + r"\Z")
                          for literal in re.findall(r'"([a-z_]+_%s[a-z_%]*)"', code)}

    def find(self, path: str, uid: str) -> tuple[str, str]:
        for name, text in self._texts.items():
            if f"res://{path}" in text or uid and uid in text:
                return "direct", name
        ids = self._files.get(path.rsplit(".", 1)[0], [])
        for asset_id in ids:
            for name, text in self._texts.items():
                if name != MANIFEST and re.search(rf'"{re.escape(asset_id)}"', text):
                    return "manifest", f"{asset_id}，{name}"
            for literal, pattern in self._patterns.items():
                if pattern.match(asset_id):
                    return "dynamic", f"{asset_id}，格式字串 {literal}"
        return "unreferenced", f"清單中的 {ids[0]} 沒有被使用" if ids else "清單與程式都沒有提到"


def _tracked_sizes(root: pathlib.Path) -> dict[str, int] | None:
    """Git 追蹤的檔案依最上層目錄加總。這是工作目錄的大小，不是版本庫歷史，也不是 APK。"""
    listing = subprocess.run(["git", "-C", str(root), "ls-files", "-z"], capture_output=True, check=False)
    if listing.returncode:
        return None
    sizes = collections.Counter()
    for name in listing.stdout.decode("utf-8").split("\0"):
        if name and (root / name).is_file():
            sizes[name.split("/")[0] if "/" in name else "."] += (root / name).stat().st_size
    return dict(sorted(sizes.items()))


def main(arguments: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="盤點遊戲素材")
    parser.add_argument("--root", type=pathlib.Path, default=ROOT)
    parser.add_argument("--json", type=pathlib.Path, required=True)
    options = parser.parse_args(arguments)
    try:
        report = audit(options.root, load_budget())
    except InvalidBudget as error:
        print(f"無法盤點：{error}", file=sys.stderr)
        return 2
    options.json.parent.mkdir(parents=True, exist_ok=True)
    options.json.write_text(json.dumps(report, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    for kind, total in report["totals"].items():
        print(f"{kind} {total['count']} 個，原始檔 {total['bytes'] / 1048576:.2f} MiB，匯入後 {total['imported_bytes'] / 1048576:.2f} MiB")
    print(f"完全重複 {len(report['duplicates'])} 組，疑似未使用 {sum(asset['usage'] == 'unreferenced' for asset in report['assets'])} 個")
    return 0


if __name__ == "__main__":
    sys.exit(main())
