#!/usr/bin/env python3
"""由完整對齊的表情圖產生局部覆蓋圖，並檢查能不能安全使用。需要 Pillow 與 numpy。

來源目錄放 <表情 ID>.png，尺寸與格式和基礎立繪的原圖相同。只讀取原圖，結果一律寫到另外的目錄。
碰到人物輪廓的五官（側臉）必須由人放大確認，因此即使每張都可用，結束碼仍是 1。
只處理已登記到遊戲的服裝。核准試作的藝人一律使用 accept_delivery.py，才會標示來源並分開存放。
每張圖的結果是 patch（可用）、full-figure（輪廓改變，只能用整張立繪）或 rejected（退件）。有任何一張不可用就回傳 1。
普通表情不可用時，其他表情也不輸出，因為缺少 neutral 的一組不能使用。
用法：python3 tools/art/build_overlays.py mu_default --source 交付目錄 --output build/art/overlays/mu_default
      python3 tools/art/build_overlays.py mu_default --verify 已產生的目錄
"""
from __future__ import annotations

import argparse
import json
import pathlib
import sys

import numpy as np
from PIL import Image, UnidentifiedImageError

import overlays
from asset_formats import BrokenAsset, read_image
from overlays import EXPRESSIONS, NEUTRAL, ROOT, Check, InvalidSets, Problem

PROTECTED = ("art_sources", "assets")


def safe_output(output: pathlib.Path, source: pathlib.Path) -> pathlib.Path:
    """原圖與正式素材不可被覆寫，包含經由符號連結的路徑。"""
    output, source = output.resolve(), source.resolve()
    if any(part.lower() in PROTECTED for part in output.parts) or output == source or source in output.parents or output in source.parents:
        raise InvalidSets(f"不可輸出到 {output}，請指定原圖與正式素材以外的目錄")
    return output


def read_source(path: pathlib.Path, foot: list[int], size: tuple[int, int]) -> tuple[np.ndarray | None, Problem | None]:
    try:
        with Image.open(path) as image:
            image.load()
            if image.mode != "RGBA" or image.size != size:
                return None, Problem("format", f"必須是 {size[0]}×{size[1]} 的 RGBA，實際為 {image.width}×{image.height} 的 {image.mode}")
            return overlays.to_canvas(image, foot), None
    except (UnidentifiedImageError, Image.DecompressionBombError, OSError, SyntaxError, ValueError) as error:
        return None, Problem("unreadable", f"無法解碼：{error}")


def outcome(check: Check) -> str:
    if not check.problems:
        return "patch"
    return "full-figure" if any(problem.code == "silhouette" for problem in check.problems) else "rejected"


def build(record: dict, owner: str, source: pathlib.Path, output: pathlib.Path) -> dict:
    """owner 是這批表情圖所依據的服裝。同組的其他服裝也要逐一檢查能不能共用。"""
    output = safe_output(output, source)
    figures, sizes = {}, {}
    for body, entry in record["bodies"].items():
        with Image.open(ROOT / entry["reference"]) as image:
            figures[body], sizes[body] = overlays.to_canvas(image, entry["foot"]), image.size
    base, area = figures[owner], record["patch"]
    face, boxes = overlays.face_mask(record["face"], base.shape[:2]), record["features"].values()
    report = {"set": record["id"], "owner": owner, "patch": area, "limits": overlays.LIMITS, "sharing": {}, "expressions": {}}
    for body, other in figures.items():
        if body != owner:
            check = overlays.check_sharing(base, other, area)
            report["sharing"][body] = {"usable": not check.problems, "values": check.values, "problems": [vars(problem) for problem in check.problems]}
    output.mkdir(parents=True, exist_ok=True)
    for stale in output.glob("patch_*.webp"):
        stale.unlink()
    known = {source / f"{name}.png" for name in EXPRESSIONS}
    report["unknown_files"] = sorted(path.name for path in source.glob("*.png") if path not in known and path.stem != "reference")
    for name in EXPRESSIONS:
        path = source / f"{name}.png"
        if path.is_file():
            full, problem = read_source(path, record["bodies"][owner]["foot"], sizes[owner])
        elif name == NEUTRAL:
            full, problem = base, None
        else:
            report["expressions"][name] = {"outcome": "missing", "values": {}, "problems": []}
            continue
        check = Check(problems=[problem]) if problem else overlays.check_expression(base, full, area, face, boxes)
        if name == NEUTRAL and not problem:
            # 普通表情就是核准的立繪。交付了不同的版本，代表其他表情依據的底圖可能也不對。
            check.limit("neutral", overlays.difference(base, full).max(), "neutral-differs", "普通表情與核准的立繪不同")
            full = base
        result = outcome(check)
        report["expressions"][name] = {"outcome": result, "values": check.values, "problems": [vars(item) for item in check.problems],
                                       "human_review": name != NEUTRAL and check.values.get("human_review", False)}
        if result == "patch":
            Image.fromarray(overlays.build_patch(base, full, area, face)).save(output / f"patch_{name}.webp", "WEBP", lossless=True, quality=80, method=6, exact=True)
    report["neutral_complete"] = report["expressions"][NEUTRAL]["outcome"] == "patch"
    if not report["neutral_complete"]:
        for unusable in output.glob("patch_*.webp"):
            unusable.unlink()
    (output / "report.json").write_text(json.dumps(report, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    (output / "report.md").write_text(render(report), encoding="utf-8")
    return report


def render(report: dict) -> str:
    lines = [f"# {report['set']} 的表情覆蓋圖", "", f"依據 `{report['owner']}`，範圍 {report['patch']}。", "",
             "|表情|結果|輪廓最大差|羽化帶平均／99%|臉部以外改變的像素|臉部以外平均／最大差|臉旁平均／99%|臉部平均差|沒有蓋住的像素|間距|", "|---|---|---:|---:|---:|---:|---:|---:|---:|---:|"]
    for name, item in report["expressions"].items():
        value = item["values"].get
        lines.append(f"|{name}|{item['outcome']}|{value('alpha', '—')}|{value('ring_mean', '—')}／{value('ring_p99', '—')}|{value('outside_pixels', '—')}|"
                     f"{value('outside_mean', '—')}／{value('outside_max', '—')}|{value('beside_mean', '—')}／{value('beside_p99', '—')}|{value('face_mean', '—')}|"
                     f"{value('uncovered_pixels', '—')}|{value('clearance', '—')}|")
    problems = [f"* {name}：{problem['message']}" for name, item in report["expressions"].items() for problem in item["problems"]]
    problems += [f"* 不可與 {body} 共用：{problem['message']}" for body, item in report["sharing"].items() for problem in item["problems"]]
    problems += [f"* {name}：五官碰到人物輪廓，必須由人放大確認色暈、殘影、白邊、黑邊與截斷" for name, item in report["expressions"].items() if item.get("human_review")]
    problems += [] if report["neutral_complete"] else ["* 普通表情不可用，因此沒有輸出任何覆蓋圖"]
    problems += [f"* 不認識的檔案 {name}" for name in report["unknown_files"]]
    return "\n".join(lines + ["", "## 問題", ""] + (problems or ["沒有。"])) + "\n"


def verify(record: dict, owner: str, folder: pathlib.Path) -> tuple[list[Problem], list[str]]:
    """檢查已產生的一組覆蓋圖，包含每一套共用的服裝。回傳問題，以及必須由人確認輪廓的表情。"""
    patches, problems = {}, []
    allowed = {f"patch_{name}.webp" for name in EXPRESSIONS}
    for path in sorted(folder.iterdir()):
        if path.name not in allowed:
            # 副檔名、大小寫或位置不同的覆蓋圖若被略過，就會誤判為完整。
            if path.name not in ("report.json", "report.md"):
                problems.append(Problem("unknown-file", f"不認識的檔案或目錄 {path.name}"))
            continue
        name = path.stem.removeprefix("patch_")
        try:
            data = path.read_bytes()
            if read_image(data).lossy:
                problems.append(Problem("lossy", f"{name} 是有損壓縮"))
            with Image.open(path) as image:
                patches[name] = np.asarray(image.convert("RGBA"))
        except (BrokenAsset, UnidentifiedImageError, Image.DecompressionBombError, OSError, SyntaxError, ValueError) as error:
            problems.append(Problem("unreadable", f"{name} 無法解碼：{error}"))
    if record["patches"] and set(record["patches"]) != set(patches):
        problems.append(Problem("not-registered", f"設定列出 {'、'.join(sorted(record['patches']))}，目錄內為 {'、'.join(sorted(patches)) or '沒有'}"))
    entry = record["bodies"][owner]
    with Image.open(ROOT / entry["reference"]) as image:
        base = overlays.to_canvas(image, entry["foot"])
    found, review = overlays.check_delivered(base, patches, record["patch"], overlays.face_mask(record["face"], base.shape[:2]), record["features"].values())
    problems += found
    for body, other in record["bodies"].items():
        if body != owner and patches:
            with Image.open(ROOT / other["reference"]) as image:
                problems += overlays.check_sharing(base, overlays.to_canvas(image, other["foot"]), record["patch"]).problems
    return problems, review


def describe(record: dict, folder: pathlib.Path) -> str:
    """檢查通過時的說明。只交付一部分表情也算完整，因此列出還缺哪些，以及設定是否已登記。"""
    found = [name for name in EXPRESSIONS if (folder / f"patch_{name}.webp").is_file()]
    if not found:
        return "沒有覆蓋圖，會顯示原始立繪"
    missing = "、".join(name for name in EXPRESSIONS if name not in found) or "沒有"
    return f"完整。包含 {'、'.join(found)}。還沒有：{missing}。{'' if record['patches'] else 'expression_sets.json 還沒有登記這些覆蓋圖。'}"


def main(arguments: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="產生表情覆蓋圖")
    parser.add_argument("set")
    parser.add_argument("--source", type=pathlib.Path)
    parser.add_argument("--output", type=pathlib.Path)
    parser.add_argument("--verify", type=pathlib.Path, help="只檢查已產生的覆蓋圖，不能與 --source、--output 同時使用")
    parser.add_argument("--body", help="表情圖依據的服裝，預設為這一組的第一套")
    options = parser.parse_args(arguments)
    folder = options.verify or options.source
    if bool(options.verify) == bool(options.source and options.output) or options.verify and (options.source or options.output):
        parser.error("請指定 --source 與 --output，或只指定 --verify")
    try:
        record = next((item for item in overlays.load_sets()["sets"] if item["id"] == options.set), None)
        if record is None or not folder.is_dir() or options.body and options.body not in record["bodies"]:
            raise InvalidSets(f"沒有 {options.set} 這一組、{options.body or '預設'} 這套服裝，或目錄不存在")
        owner = options.body or next(iter(record["bodies"]))
        if options.verify:
            problems, review = verify(record, owner, options.verify)
            print("\n".join(problem.message for problem in problems) or describe(record, options.verify))
            if review:
                print(f"必須由人放大確認遠側的輪廓：{'、'.join(review)}")
            return 1 if problems or review else 0
        report = build(record, owner, options.source, options.output)
    except InvalidSets as error:
        print(f"無法產生：{error}", file=sys.stderr)
        return 2
    print(render(report))
    delivered = [item["outcome"] for item in report["expressions"].values() if item["outcome"] != "missing"]
    usable = all(result == "patch" for result in delivered) and all(item["usable"] for item in report["sharing"].values()) and not report["unknown_files"] \
        and not any(item.get("human_review") for item in report["expressions"].values())
    return 0 if usable else 1


if __name__ == "__main__":
    sys.exit(main())
