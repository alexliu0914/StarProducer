#!/usr/bin/env python3
"""依 tools/art/art_budget.json 檢查素材與套件。

容量超標只列 WARNING。原始底稿混入遊戲或套件、違反資源隔離、匯入設定不符或二次有損時列 ERROR，並回傳 1。輸入無法讀取時回傳 2。
用法：python3 tools/art/check_art_budget.py [--audit audit.json] [--package package.json]
"""
from __future__ import annotations

import argparse
import datetime
import fnmatch
import json
import math
import pathlib
import re
import sys
from dataclasses import asdict, dataclass

ROOT = pathlib.Path(__file__).resolve().parents[2]
BUDGET = ROOT / "tools/art/art_budget.json"
KIB, MIB = 1024, 1024 * 1024
RAW_IMAGES = (".png", ".webp", ".jpg", ".jpeg", ".psd", ".psb", ".kra", ".xcf", ".clip", ".tif", ".tiff", ".bmp", ".tga", ".exr", ".ai")


class InvalidBudget(ValueError):
    """容量設定不合法。"""


class InvalidReport(ValueError):
    """報告不存在、不是 JSON 或版本不符。"""


@dataclass(frozen=True)
class Finding:
    level: str
    code: str
    path: str
    message: str


# 立繪的臉部以預設品質匯入時至少要有這麼多 dB，未達時才可以調高品質。ART-OPT-002 核准，不可調整。
FACE_DB = 40.0
QUALITY = "compress/lossy_quality"


def load_budget(path: pathlib.Path = BUDGET) -> dict:
    try:
        budget = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, UnicodeDecodeError, json.JSONDecodeError) as error:
        raise InvalidBudget(f"無法讀取容量設定：{error}") from error
    _shape(budget, {"schema": int, "kinds": list, "body_quality": list, "project_settings": dict, "package": dict, "isolation": dict}, "設定")
    if budget["schema"] != 1:
        raise InvalidBudget(f"不支援的 schema：{budget['schema']}")
    for kind in budget["kinds"]:
        _shape(kind, {"id": str, "label": str, "paths": list, "max_kib": int, "max_size": list, "import": dict}, "kinds")
        _values(kind["import"], f"{kind['id']}.import")
        _positive(kind["max_kib"], f"{kind['id']}.max_kib")
        if len(kind["max_size"]) != 2:
            raise InvalidBudget(f"{kind['id']}.max_size 必須是寬與高")
        for side in kind["max_size"]:
            _positive(side, f"{kind['id']}.max_size")
        if not kind["paths"] or not all(isinstance(pattern, str) and pattern for pattern in kind["paths"]):
            raise InvalidBudget(f"{kind['id']}.paths 必須是路徑樣式")
    _unique([kind["id"] for kind in budget["kinds"]], "kinds")
    for record in budget["body_quality"]:
        _body_quality(record, budget)
    if len({record["path"] for record in budget["body_quality"]}) != len(budget["body_quality"]):
        raise InvalidBudget("body_quality 的路徑重複")
    _values(budget["project_settings"], "project_settings")
    package = budget["package"]
    _shape(package, {"stage": str, "stages": list, "warning_mib": int, "reassess_mib": int}, "package")
    for stage in package["stages"]:
        _shape(stage, {"id": str, "label": str, "max_mib": int}, "stages")
    _unique([stage["id"] for stage in package["stages"]], "stages")
    if package["stage"] not in [stage["id"] for stage in package["stages"]]:
        raise InvalidBudget(f"stage {package['stage']} 不在 stages 內")
    limits = [stage["max_mib"] for stage in package["stages"]] + [package["warning_mib"], package["reassess_mib"]]
    for limit in limits:
        _positive(limit, "package")
    if limits != sorted(set(limits)):
        raise InvalidBudget("各階段、警告與重新評估的容量必須遞增")
    _shape(budget["isolation"], {"game_roots": list, "source_checksums": list}, "isolation")
    if not budget["isolation"]["game_roots"] or not all(str(root).endswith("/") for root in budget["isolation"]["game_roots"]):
        raise InvalidBudget("game_roots 必須是以 / 結尾的目錄")
    return budget


def _shape(value, fields: dict, where: str) -> None:
    """型別與欄位必須完全相符，未知欄位多半是打錯字。"""
    if not isinstance(value, dict):
        raise InvalidBudget(f"{where} 必須是物件")
    if set(value) != set(fields):
        raise InvalidBudget(f"{where} 的欄位不符：{sorted(set(value) ^ set(fields))}")
    for name, kind in fields.items():
        if not isinstance(value[name], kind) or isinstance(value[name], bool):
            raise InvalidBudget(f"{where}.{name} 的型別錯誤")


def _body_quality(record: dict, budget: dict) -> None:
    """個別立繪的匯入品質。只能調高，而且必須是臉部達到 FACE_DB 的最低品質，附上由預設值起每 0.01 的實測。"""
    _shape(record, {"path": str, "source": str, "sha256": str, "approved": str, "quality": float, "face_db": dict}, "body_quality")
    name, kind = record["path"], kind_of(record["path"], budget)
    if kind is None or kind["id"] != "character_body" or pathlib.PurePosixPath(name).suffix or ".." in pathlib.PurePosixPath(name).parts:
        raise InvalidBudget(f"{name} 不是角色立繪，或包含副檔名")
    try:
        datetime.date.fromisoformat(record["approved"])
    except ValueError as error:
        raise InvalidBudget(f"{name} 的核准日期不正確：{record['approved']}") from error
    if not re.fullmatch(r"[0-9a-f]{64}", record["sha256"]) or not record["source"]:
        raise InvalidBudget(f"{name} 必須記錄原圖的路徑與 SHA-256")
    default, chosen = round(kind["import"][QUALITY] * 100), round(record["quality"] * 100)
    if abs(record["quality"] * 100 - chosen) > 1e-6 or not default < chosen <= 100:
        raise InvalidBudget(f"{name} 的品質 {record['quality']} 必須高於預設的 {default / 100}，不可降低")
    steps = [f"{step / 100:.2f}" for step in range(default, chosen + 1)]
    if list(record["face_db"]) != steps or not all(isinstance(value, float) and math.isfinite(value) for value in record["face_db"].values()):
        raise InvalidBudget(f"{name} 必須依序記錄 {'、'.join(steps)} 的臉部 dB")
    *lower, reached = record["face_db"].values()
    if any(value >= FACE_DB for value in lower) or not reached >= FACE_DB:
        raise InvalidBudget(f"{name} 的品質必須是臉部達到 {FACE_DB:g} dB 的最低值。預設品質已經達到時不可另外指定")


def expected_import(path: str, kind: dict, budget: dict) -> dict:
    """這個檔案應有的匯入設定。個別核准的立繪換成它的品質，其餘與種類相同。"""
    name = str(pathlib.PurePosixPath(path).with_suffix(""))
    chosen = next((record["quality"] for record in budget["body_quality"] if record["path"] == name), None)
    return kind["import"] if chosen is None else kind["import"] | {QUALITY: chosen}


def _positive(value, where: str) -> None:
    if not isinstance(value, int) or isinstance(value, bool) or value <= 0:
        raise InvalidBudget(f"{where} 必須是正整數")


def _values(settings: dict, where: str) -> None:
    for name, value in settings.items():
        if not isinstance(value, (bool, int, float)):
            raise InvalidBudget(f"{where} 的 {name} 必須是數字或布林值")


def mismatches(expected: dict, actual: dict[str, str]) -> list[str]:
    """逐項比對 Godot 設定檔中的值。沒有寫出的項目使用引擎預設，因此也算不符，避免升級引擎後預設改變。"""
    found = []
    for name, wanted in expected.items():
        text = actual.get(name)
        same = text == str(wanted).lower() if isinstance(wanted, bool) else _number(text) == wanted
        if not same:
            found.append(f"{name} 應為 {str(wanted).lower()}，目前為 {'未設定' if text is None else text}")
        # Godot 允許以「名稱.平台」覆寫專案設定，基本值看起來正確也可能沒有作用。
        found += [f"{other} 覆寫了 {name}" for other in actual if other.startswith(f"{name}.")]
    return found


def _number(text: str | None) -> float | None:
    try:
        return float(text)
    except (TypeError, ValueError):
        return None


def _unique(names: list[str], where: str) -> None:
    if not names or len(names) != len(set(names)):
        raise InvalidBudget(f"{where} 不可為空或重複")


def kind_of(path: str, budget: dict) -> dict | None:
    """依設定的順序比對，第一個符合的為準。"""
    return next((kind for kind in budget["kinds"] if any(fnmatch.fnmatchcase(path, pattern) for pattern in kind["paths"])), None)


def source_checksums(budget: dict, root: pathlib.Path = ROOT) -> dict[str, str]:
    """原始底稿的 SHA-256 與路徑。清單遺失就無法把關，因此視為設定錯誤。"""
    known = {}
    for name in budget["isolation"]["source_checksums"]:
        try:
            lines = (root / name).read_text(encoding="utf-8").splitlines()
        except (OSError, UnicodeDecodeError) as error:
            raise InvalidBudget(f"無法讀取底稿校驗碼 {name}：{error}") from error
        for line in filter(str.strip, lines):
            digest, _, path = line.partition("  ")
            if len(digest) != 64 or not path:
                raise InvalidBudget(f"{name} 的格式錯誤：{line}")
            known[digest] = path
    return known


def check_audit(audit: dict, budget: dict, sources: dict[str, str]) -> list[Finding]:
    findings = [Finding("ERROR", "project-settings", "project.godot", text) for text in audit["project_mismatches"]]
    for asset in audit["assets"]:
        path = asset["path"]
        if asset["sha256"] in sources:
            findings.append(Finding("ERROR", "source-in-game", path, f"內容就是原始底稿 {sources[asset['sha256']]}，不可放在遊戲目錄"))
        if asset.get("error"):
            findings.append(Finding("ERROR", "broken-asset", path, asset["error"]))
            continue
        if asset["type"] != "image":
            continue
        # 二次有損與種類無關，放在任何位置都不行。
        if asset["lossy_source"]:
            findings.append(Finding("ERROR", "lossy-source", path, "原始檔已是有損壓縮，匯入時會再壓縮一次。請改用無損檔"))
        kind = kind_of(path, budget)
        if kind is None:
            findings.append(Finding("WARNING", "unknown-kind", path, "容量設定沒有這類圖片"))
            continue
        # 匯入檔才是 APK 內的占用。還沒匯入時退回原始檔大小，並在訊息中說明。
        imported = asset.get("imported_bytes")
        size, basis = (imported, "匯入後") if imported else (asset["bytes"], "原始檔（尚未匯入）")
        if size > kind["max_kib"] * KIB:
            findings.append(Finding("WARNING", "over-budget", path,
                                    f"{kind['label']} {basis} {size / KIB:.0f} KiB，目標 {kind['max_kib']} KiB"))
        width, height = asset.get("imported_size") or (asset["width"], asset["height"])
        if width > kind["max_size"][0] or height > kind["max_size"][1]:
            findings.append(Finding("WARNING", "over-resolution", path,
                                    f"{width}×{height} 超過 {kind['max_size'][0]}×{kind['max_size'][1]}"))
        findings += [Finding("ERROR", "import-settings", path, text) for text in asset["import_mismatches"]]
    for group in audit["duplicates"]:
        findings.append(Finding("WARNING", "duplicate", group[0], "內容完全相同：" + "、".join(group[1:])))
    for asset in audit["assets"]:
        if asset["usage"] == "unreferenced":
            findings.append(Finding("INFO", "maybe-unused", asset["path"], "找不到引用，請人工確認，不可自動刪除"))
    return findings


def check_package(package: dict, budget: dict, sources: dict[str, str]) -> list[Finding]:
    findings = [Finding("ERROR", "unverifiable", "", problem) for problem in package["problems"]]
    roots = tuple(budget["isolation"]["game_roots"])
    # 草稿匯入後內容會重新編碼，校驗碼對不上，因此也比對原始檔名。
    drafts = {pathlib.PurePosixPath(path).stem: path for path in sources.values() if path.startswith("art/source/")}
    for entry in package["entries"]:
        path, source = entry["path"], entry["source"]
        if entry["sha256"] in sources:
            findings.append(Finding("ERROR", "source-in-package", path, f"內容就是原始底稿 {sources[entry['sha256']]}"))
        if not entry["game"]:
            continue
        lowered = path.lower()
        if lowered.endswith(RAW_IMAGES):
            findings.append(Finding("ERROR", "raw-image-in-package", path, "未經匯入的圖片直接進入套件"))
        if lowered.endswith(".ctex") and source == path:
            findings.append(Finding("ERROR", "untraceable-texture", path, "套件內沒有對應的 .import，無法追溯來源"))
        # 匯入檔依來源判斷，不看輸出的副檔名。Godot 有多種圖片匯入器，輸出各不相同。
        elif source != path and source.lower().endswith((*RAW_IMAGES, ".svg")):
            if not lowered.endswith(".ctex"):
                # Image 匯入器的 .image 只在原檔前面加上標頭，整張原圖都在裡面。
                findings.append(Finding("ERROR", "raw-image-in-package", path, f"{source} 沒有匯入成貼圖，套件可能含有完整的原圖"))
            if not source.startswith("assets/"):
                findings.append(Finding("ERROR", "outside-game-roots", path, f"來源 {source} 不在 assets/"))
            elif pathlib.PurePosixPath(source).stem in drafts:
                findings.append(Finding("ERROR", "source-in-package", path, f"來源 {source} 與底稿 {drafts[pathlib.PurePosixPath(source).stem]} 同名"))
        if lowered.endswith(".ctex"):
            if entry["texture"].get("error"):
                findings.append(Finding("ERROR", "broken-asset", path, entry["texture"]["error"]))
        elif "/" in source and not source.startswith((*roots, ".godot/")):
            findings.append(Finding("ERROR", "outside-game-roots", path, "不屬於遊戲目錄的檔案進入套件"))
    limits = budget["package"]
    if package["kind"] == "apk":
        size = package["size"] / MIB
        stage = next(stage for stage in limits["stages"] if stage["id"] == limits["stage"])
        for limit, code, label in ((limits["reassess_mib"], "reassess", "重新評估"), (limits["warning_mib"], "capacity", "容量警告"),
                                   (stage["max_mib"], "over-stage", stage["label"])):
            if size > limit:
                findings.append(Finding("WARNING", code, "", f"APK {size:.2f} MiB，超過{label}的 {limit} MiB"))
                break
    return findings


REPORT_FIELDS = {
    "package": {"kind": str, "commit": str, "size": int, "sha256": str, "architectures": list, "build_mode": str, "engine": str,
                "problems": list, "categories": dict, "entries": list},
    "audit": {"assets": list, "totals": dict, "duplicates": list, "project_mismatches": list},
}


def load_report(path: pathlib.Path, kind: str) -> dict:
    try:
        report = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, UnicodeDecodeError, json.JSONDecodeError) as error:
        raise InvalidReport(f"{path.name} 無法讀取：{error}") from error
    if not isinstance(report, dict) or report.get("report") != kind or report.get("schema") != 1:
        raise InvalidReport(f"{path.name} 不是第 1 版的 {kind} 報告")
    wrong = [name for name, expected in REPORT_FIELDS[kind].items() if not isinstance(report.get(name), expected)]
    if wrong:
        raise InvalidReport(f"{path.name} 缺少欄位或型別錯誤：{'、'.join(wrong)}")
    return report


def main(arguments: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="檢查美術容量與資源隔離")
    parser.add_argument("--audit", type=pathlib.Path)
    parser.add_argument("--package", type=pathlib.Path)
    parser.add_argument("--budget", type=pathlib.Path, default=BUDGET)
    parser.add_argument("--json", type=pathlib.Path)
    options = parser.parse_args(arguments)
    if not options.audit and not options.package:
        parser.error("至少指定 --audit 或 --package")
    findings = []
    try:
        budget = load_budget(options.budget)
        sources = source_checksums(budget)
        if options.audit:
            findings += check_audit(load_report(options.audit, "audit"), budget, sources)
        if options.package:
            findings += check_package(load_report(options.package, "package"), budget, sources)
    except (InvalidBudget, InvalidReport) as error:
        print(f"無法檢查：{error}", file=sys.stderr)
        return 2
    for finding in findings:
        print(f"{finding.level} {finding.code} {finding.path} {finding.message}")
    counts = {level: sum(finding.level == level for finding in findings) for level in ("ERROR", "WARNING", "INFO")}
    print(f"容量檢查：ERROR {counts['ERROR']}、WARNING {counts['WARNING']}、INFO {counts['INFO']}")
    if options.json:
        options.json.write_text(json.dumps([asdict(finding) for finding in findings], ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    return 1 if counts["ERROR"] else 0


if __name__ == "__main__":
    sys.exit(main())
