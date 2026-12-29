#!/usr/bin/env python3
"""比較兩個版本的容量並產生 Markdown 與 JSON 報告。只用標準函式庫。

基準不存在時標示 BASELINE UNAVAILABLE。建置條件不同時標示 NOT COMPARABLE，不計算差異。
相同的輸入一定產生相同的輸出，報告不含時間。
用法：python3 tools/art/generate_art_report.py --head package.json [--base package.json] [--audit audit.json] --output 目錄
"""
from __future__ import annotations

import argparse
import collections
import json
import pathlib
import sys
from dataclasses import asdict

from check_art_budget import (BUDGET, MIB, Finding, InvalidBudget, InvalidReport, check_audit, check_package, load_budget, load_report,
                              source_checksums)

COMPARED, UNAVAILABLE, DIFFERENT = "COMPARED", "BASELINE UNAVAILABLE", "NOT COMPARABLE"
LABELS = {
    "backgrounds": "背景", "characters": "角色", "portraits": "頭像", "story_cg": "劇情 CG", "icons": "圖示", "other_images": "其他圖片",
    "audio": "音訊", "fonts": "字型", "engine": "引擎", "android": "Android 執行檔與資源", "scripts": "程式", "scenes": "場景與主題",
    "data": "遊戲資料", "metadata": "匯入對應表", "others": "其他", "packaging": "檔頭、對齊與簽章",
}
CONDITIONS = {"kind": "套件種類", "build_mode": "建置模式", "architectures": "CPU 架構", "engine": "Godot 版本"}
KINDS = {"apk": "Android APK", "pck": "遊戲內容包 PCK（含 ICU 資料，不含引擎執行檔，不是 APK 大小）", "zip": "ZIP"}
LISTED = 20


def compare(base: dict | None, head: dict, reason: str = "") -> dict:
    result = {"report": "comparison", "schema": 1, "status": COMPARED, "reasons": [], "base": _identity(base) if base else None,
              "head": _identity(head), "delta": None, "categories": {}, "files": []}
    categories = {name: total["stored"] for name, total in head["categories"].items()}
    if base is None:
        result |= {"status": UNAVAILABLE, "reasons": [reason or "沒有提供基準報告"]}
    else:
        result["reasons"] = [f"{label}不同：{_text(base[field])} 與 {_text(head[field])}" for field, label in CONDITIONS.items()
                             if base[field] != head[field]]
        if result["reasons"]:
            result["status"] = DIFFERENT
    if result["status"] != COMPARED:
        result["categories"] = {name: {"base": None, "head": size, "delta": None} for name, size in sorted(categories.items())}
        return result
    before = {name: total["stored"] for name, total in base["categories"].items()}
    result["delta"] = head["size"] - base["size"]
    result["categories"] = _differences(before, categories)
    # 以原始素材為單位。匯入後的雜湊檔名改變時，仍能對應到同一張圖。
    files = _differences(_by_source(base), _by_source(head))
    changed = [{"source": source, **values} for source, values in files.items() if values["delta"]]
    result["files"] = sorted(changed, key=lambda item: (-abs(item["delta"]), item["source"]))
    return result


def _identity(package: dict) -> dict:
    return {field: package[field] for field in ("commit", "size", "sha256", *CONDITIONS)}


def _text(value) -> str:
    return "、".join(value) or "無" if isinstance(value, list) else str(value)


def _by_source(package: dict) -> dict[str, int]:
    sizes = collections.Counter()
    for entry in package["entries"]:
        # 對應表與素材分開計算，否則兩者的來源相同會混在一起。
        sizes[entry["path"] if entry["category"] == "metadata" else entry["source"]] += entry["stored"]
    return sizes


def _differences(base: dict[str, int], head: dict[str, int]) -> dict[str, dict]:
    return {name: {"base": base.get(name, 0), "head": head.get(name, 0), "delta": head.get(name, 0) - base.get(name, 0)}
            for name in sorted(set(base) | set(head))}


def mib(size: int | None, signed: bool = False) -> str:
    return "—" if size is None else f"{size / MIB:{'+' if signed else ''}.2f} MiB"


def code(text: str) -> str:
    """檔名來自 PR，不可讓它改變報告的版面或插入連結。"""
    cleaned = "".join(character if character.isprintable() else "�" for character in text)
    return f"`{cleaned.replace('`', 'ˋ').replace('|', '｜')}`" if cleaned else ""


def render(comparison: dict, head: dict, findings: list[Finding], audit: dict | None) -> str:
    base, current = comparison["base"], comparison["head"]
    status = comparison["status"]
    lines = [f"# 美術與套件容量報告", "", f"量測對象：{KINDS[current['kind']]}", "", "|項目|基準|目前|差異|", "|---|---:|---:|---:|",
             f"|總容量|{mib(base['size']) if base else status}|{mib(current['size'])}|{mib(comparison['delta'], True) if status == COMPARED else status}|",
             f"|總容量，位元組|{format(base['size'], ',') if base else status}|{current['size']:,}|{format(comparison['delta'], '+,') if status == COMPARED else status}|",
             f"|commit|{code(base['commit']) if base else '—'}|{code(current['commit'])}||"]
    for field, label in CONDITIONS.items():
        if field != "kind":
            lines.append(f"|{label}|{_text(base[field]) if base else '—'}|{_text(current[field])}||")
    lines += [""] + [f"**{status}**：{reason}" for reason in comparison["reasons"]]
    lines += ["", "## 各類資源", "", "|類別|基準|目前|占比|差異|差異位元組|", "|---|---:|---:|---:|---:|---:|"]
    for name, values in sorted(comparison["categories"].items(), key=lambda item: (-item[1]["head"], item[0])):
        delta = values["delta"]
        lines.append(f"|{LABELS.get(name, name)}|{mib(values['base'])}|{mib(values['head'])}|{values['head'] / current['size']:.1%}|"
                     f"{mib(delta, True)}|{'—' if delta is None else f'{delta:+,}'}|")
    if status == COMPARED:
        lines += ["", "## 容量有變化的檔案", ""]
        lines += ["|檔案|差異位元組|目前|", "|---|---:|---:|"] if comparison["files"] else ["沒有變化。"]
        lines += [f"|{code(item['source'])}|{item['delta']:+,}|{item['head']:,}|" for item in comparison["files"][:LISTED]]
        if len(comparison["files"]) > LISTED:
            lines.append(f"\n另有 {len(comparison['files']) - LISTED} 個檔案，見 JSON 報告。")
    lines += ["", f"## 占用最大的 {LISTED} 個檔案", "", "|檔案|套件內占用|解壓後|儲存方式|", "|---|---:|---:|---|"]
    lines += [f"|{code(entry['source'])}|{entry['stored']:,}|{entry['raw']:,}|{entry['method']}|" for entry in head["entries"][:LISTED]]
    if audit:
        lines += ["", "## 素材盤點", "", "|種類|數量|原始檔|匯入後|解碼後估算|", "|---|---:|---:|---:|---:|"]
        lines += [f"|{name}|{total['count']}|{mib(total['bytes'])}|{mib(total['imported_bytes'])}|{mib(total['decoded_bytes'])}|"
                  for name, total in audit["totals"].items()]
    counts = collections.Counter(finding.level for finding in findings)
    lines += ["", "## 檢查結果", "", f"ERROR {counts['ERROR']}、WARNING {counts['WARNING']}、INFO {counts['INFO']}"]
    if findings:
        lines += ["", "|等級|代碼|檔案|說明|", "|---|---|---|---|"]
        lines += [f"|{finding.level}|{finding.code}|{code(finding.path)}|{code(finding.message)}|" for finding in findings]
    return "\n".join(lines) + "\n"


def main(arguments: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="產生容量比較報告")
    parser.add_argument("--head", type=pathlib.Path, required=True)
    parser.add_argument("--base", type=pathlib.Path)
    parser.add_argument("--audit", type=pathlib.Path)
    parser.add_argument("--budget", type=pathlib.Path, default=BUDGET)
    parser.add_argument("--output", type=pathlib.Path, required=True)
    options = parser.parse_args(arguments)
    try:
        budget = load_budget(options.budget)
        sources = source_checksums(budget)
        head = load_report(options.head, "package")
        audit = load_report(options.audit, "audit") if options.audit else None
    except (InvalidBudget, InvalidReport) as error:
        print(f"無法產生報告：{error}", file=sys.stderr)
        return 2
    base, reason = None, ""
    if options.base and not options.base.is_file():
        reason = "基準沒有建置成功，或無法取得"
    elif options.base:
        try:
            base = load_report(options.base, "package")
        except InvalidReport as error:
            reason = str(error)
    findings = (check_audit(audit, budget, sources) if audit else []) + check_package(head, budget, sources)
    comparison = compare(base, head, reason) | {"findings": [asdict(finding) for finding in findings]}
    options.output.mkdir(parents=True, exist_ok=True)
    (options.output / "report.json").write_text(json.dumps(comparison, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    (options.output / "report.md").write_text(render(comparison, head, findings, audit), encoding="utf-8")
    print(f"{comparison['status']} {options.output / 'report.md'}")
    # 有 ERROR 時回傳 1，讓 CI 擋下。報告仍會完整寫出。
    return 1 if any(finding.level == "ERROR" for finding in findings) else 0


if __name__ == "__main__":
    sys.exit(main())
