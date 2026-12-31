#!/usr/bin/env python3
"""交付之前核對 APK：套件名稱、版本、簽章、權限、commit，以及沒有混入開發用的檔案。

內容的隔離規則沿用 check_art_budget。badging 與 certs 為 aapt 與 apksigner 的輸出。
"""
from __future__ import annotations

import argparse
import io
import json
import pathlib
import re
import sys
import zipfile
from dataclasses import dataclass

from analyze_apk import summarize
from check_art_budget import check_package, load_budget, source_checksums
from packages import BrokenPackage, read_package

STAMP = "assets/data/build_info.json"


@dataclass(frozen=True)
class Expected:
    application_id: str
    version_name: str
    version_code: int
    cert_sha256: str
    commit: str


def check_apk(data: bytes, badging: str, certs: str, expected: Expected) -> list[str]:
    """回傳所有問題，沒有問題時為空。"""
    problems = []
    found = re.search(r"^package: name='([^']*)' versionCode='([^']*)' versionName='([^']*)'", badging, re.M)
    actual = found.groups() if found else ("", "", "")
    for label, value, wanted in zip(("套件名稱", "versionCode", "versionName"), actual,
                                    (expected.application_id, str(expected.version_code), expected.version_name)):
        if value != wanted:
            problems.append(f"{label} 應為 {wanted}，實際為 {value or '讀不到'}")
    if "android.permission.INTERNET" in badging:
        problems.append("APK 不得要求網路權限")
    digests = re.findall(r"certificate SHA-256 digest: ([0-9a-f]{64})", certs)
    if digests != [expected.cert_sha256]:
        problems.append(f"簽章的憑證應為登記的 {expected.cert_sha256}，實際為 {'、'.join(digests) or '沒有簽章'}")
    try:
        package = summarize(read_package(data), expected.commit)
    except BrokenPackage as error:
        return problems + [f"無法檢查內容：{error}"]
    if package["architectures"] != ["arm64-v8a"]:
        problems.append(f"架構應只有 arm64-v8a，實際為 {package['architectures']}")
    commit = _commit(data)
    if commit != expected.commit:
        problems.append(f"遊戲內的 commit 應為 {expected.commit}，實際為 {commit or '讀不到'}")
    budget = load_budget()
    problems += [f"{finding.path}：{finding.message}" for finding in check_package(package, budget, source_checksums(budget)) if finding.level == "ERROR"]
    return problems


def _commit(data: bytes) -> str:
    try:
        with zipfile.ZipFile(io.BytesIO(data)) as archive:
            return str(json.loads(archive.read(STAMP))["commit"])
    except (KeyError, ValueError, TypeError):
        return ""


def main(arguments: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="核對交付用的 APK")
    parser.add_argument("apk", type=pathlib.Path)
    parser.add_argument("--badging", type=pathlib.Path, required=True)
    parser.add_argument("--certs", type=pathlib.Path, required=True)
    parser.add_argument("--application-id", required=True)
    parser.add_argument("--version-name", required=True)
    parser.add_argument("--version-code", type=int, required=True)
    parser.add_argument("--cert-sha256", required=True)
    parser.add_argument("--commit", required=True)
    options = parser.parse_args(arguments)
    expected = Expected(options.application_id, options.version_name, options.version_code, options.cert_sha256, options.commit)
    problems = check_apk(options.apk.read_bytes(), options.badging.read_text(encoding="utf-8"), options.certs.read_text(encoding="utf-8"), expected)
    for problem in problems:
        print(f"APK 不符合交付條件：{problem}", file=sys.stderr)
    if not problems:
        print(f"APK 核對通過：{expected.application_id} {expected.version_name}（{expected.version_code}），commit {expected.commit}")
    return 1 if problems else 0


if __name__ == "__main__":
    sys.exit(main())
