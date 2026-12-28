#!/usr/bin/env python3
"""分析 APK 或 PCK 的實際占用，輸出 JSON。只用標準函式庫。

用法：python3 tools/art/analyze_apk.py 檔案 --json build/art/package.json [--commit SHA]
"""
from __future__ import annotations

import argparse
import collections
import json
import pathlib
import sys
from dataclasses import asdict

from packages import BrokenPackage, Package, read_package


def summarize(package: Package, commit: str) -> dict:
    categories = collections.defaultdict(lambda: {"count": 0, "stored": 0, "raw": 0})
    for entry in package.entries:
        total = categories[entry.category]
        total["count"] += 1
        total["stored"] += entry.stored
        total["raw"] += entry.raw
    categories["packaging"] = {"count": 0, "stored": package.overhead, "raw": package.overhead}
    entries = [asdict(entry) for entry in sorted(package.entries, key=lambda entry: (-entry.stored, entry.path))]
    return {"report": "package", "schema": 1, "kind": package.kind, "commit": commit, "size": package.size, "sha256": package.sha256,
            "architectures": list(package.architectures), "build_mode": package.build_mode, "engine": package.engine,
            "problems": list(package.problems), "categories": dict(sorted(categories.items())), "entries": entries}


def main(arguments: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="分析 APK 或 PCK 的容量")
    parser.add_argument("package", type=pathlib.Path)
    parser.add_argument("--json", type=pathlib.Path, required=True)
    parser.add_argument("--commit", default="", help="建置來源的 commit SHA")
    options = parser.parse_args(arguments)
    try:
        report = summarize(read_package(options.package.read_bytes()), options.commit)
    except (OSError, BrokenPackage) as error:
        print(f"無法分析 {options.package}：{error}", file=sys.stderr)
        return 2
    options.json.parent.mkdir(parents=True, exist_ok=True)
    options.json.write_text(json.dumps(report, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    print(f"{report['kind']} {report['size'] / 1048576:.2f} MiB（{report['size']:,} 位元組），{len(report['entries'])} 個檔案，{'、'.join(report['architectures']) or '無原生函式庫'}，{report['build_mode']}")
    for problem in report["problems"]:
        print(f"問題 {problem}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
