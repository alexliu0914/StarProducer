#!/usr/bin/env python3
"""評估一張正式基礎立繪：定位、Alpha、臉部建議座標，以及能不能用局部覆蓋圖製作表情。需要 Pillow 與 numpy。

只讀取立繪，結果寫到另外的目錄，不登記到 expression_sets.json 與美術清單，也不加入遊戲。
建議座標在 base_proposals.json，由人看著圖畫出，綁定檔案的校驗碼。工具負責檢查，不負責猜測。
門檻沿用 delivery_checks.py 與 overlays.py。五官有任何像素不在輪廓內，或不能完全蓋住，就是 ERROR。前者會被判定為臉部以外的改變，後者會露出原本的五官。
碰到人物輪廓的五官可以製作，但每一張表情都必須由人放大確認，結果為 READY_WITH_REVIEW。
結束碼：0 沒有問題，1 有 WARNING，2 有 ERROR，3 無法執行。任何結果都還要人工審核。
用法：python3 tools/art/assess_base.py tang/default 立繪.png --output build/art/base/tang
"""
from __future__ import annotations

import argparse
import hashlib
import json
import pathlib
import sys
import traceback

import numpy as np
from PIL import Image, ImageDraw

import accept_delivery
import delivery_checks as checks
import overlays
from delivery_checks import InvalidBatch, Item
from layering import warp
from overlay_acceptance import FACES
from overlays import ROOT

PROPOSALS = ROOT / "tools/art/base_proposals.json"
FEATURES = overlays.FEATURES
# 半透明像素相對於不透明像素。核准的兩張為 2.1% 與 3.8%，長而飄動的頭髮會較高，因此只提醒。
SOFT_SHARE = 0.05


def load_proposals(path: pathlib.Path = PROPOSALS) -> dict[str, dict]:
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
        bodies = data["bodies"]
        if data["schema"] != 1:
            raise KeyError("schema")
        for name, record in bodies.items():
            if set(record) != {"source", "sha256", "status", "foot", "patch", "face", "features", "locked"} or record["status"] != "PROPOSED" or tuple(record["features"]) != FEATURES:
                raise InvalidBatch(f"{name} 的欄位不符，或狀態不是 PROPOSED")
            overlays._check_area(record["patch"], name)
    except (OSError, UnicodeDecodeError, json.JSONDecodeError, KeyError, TypeError, overlays.InvalidSets) as error:
        raise InvalidBatch(f"建議座標無法使用：{error}") from error
    return bodies


def offset_of(foot: list[int]) -> tuple[int, int]:
    return tuple(round(size * ratio) - at for size, ratio, at in zip(checks.CANVAS, checks.FOOT, foot))


def alpha_values(pixels: np.ndarray) -> dict:
    alpha = pixels[..., 3]
    opaque, soft = alpha >= checks.ALPHA_CEILING, (alpha >= checks.ALPHA_FLOOR) & (alpha < checks.ALPHA_CEILING)
    # 由外側填滿背景，填不到的透明處就是被人物圍住的空隙或破洞。邊緣幾階的雜訊不算。
    outside = Image.fromarray(np.where(np.pad(alpha >= 128, 1), 255, 0).astype(np.uint8)).copy()
    ImageDraw.floodfill(outside, (0, 0), 128)
    enclosed = np.asarray(outside)[1:-1, 1:-1] == 0
    return {"max": int(alpha.max()), "opaque_pixels": int(opaque.sum()), "soft_share": round(float(soft.sum() / max(1, opaque.sum())), 4), "enclosed_pixels": int(enclosed.sum())}


def assess(name: str, path: pathlib.Path, record: dict) -> tuple[dict, dict]:
    """回傳報告與供繪圖使用的像素。"""
    item = Item(path.name, name, checks.REFERENCE, hashlib.sha256(path.read_bytes()).hexdigest())
    findings = []

    def add(level: str, code: str, message: str) -> None:
        findings.append({"level": level, "code": code, "message": message})

    if item.sha256 != record["sha256"]:
        raise InvalidBatch(f"{path.name} 不是建議座標所依據的檔案，換圖後必須重新畫出臉部輪廓")
    pixels = checks.read_png(path, item)
    if pixels is not None:
        checks.check_base(item, pixels)
    for note in item.notes:
        add({"reject": "ERROR", "review": "WARNING"}.get(note.level, "HUMAN"), note.code, note.message)
    report = {"schema": 1, "report": "base-assessment", "body": name, "source": record["source"], "sha256": item.sha256, "base": item.values, "proposal": {key: record[key] for key in ("status", "foot", "patch", "face")}}
    if pixels is None or item.values.get("empty"):
        return finish(report, findings), {}
    report["alpha"] = alpha_values(pixels)
    if report["alpha"]["enclosed_pixels"]:
        add("WARNING", "enclosed", f"人物範圍內有 {report['alpha']['enclosed_pixels']} 個透明像素被人物圍住，請確認是手臂與身體之間的空隙，不是去背的破洞")
    if report["alpha"]["soft_share"] > SOFT_SHARE:
        add("WARNING", "soft-edges", f"半透明像素為不透明像素的 {report['alpha']['soft_share']:.1%}，高於 {SOFT_SHARE:.0%}。多半是飄動的頭髮，請在深色與淺色背景上確認沒有殘留底色")

    foot, area = record["foot"], record["patch"]
    offset = offset_of(foot)
    report["proposal"]["offset"], report["proposal"]["face_on_canvas"] = list(offset), [[x + offset[0], y + offset[1]] for x, y in record["face"]]
    report["proposal"]["patch_in_source"] = [area[0] - offset[0], area[1] - offset[1], area[2], area[3]]
    # 遊戲畫布上的腳底以不透明的鞋底為準，與既有兩位相同。
    solid = np.flatnonzero((pixels[..., 3] >= checks.ALPHA_CEILING).any(axis=1))[-1]
    if abs(foot[1] - int(solid)) > 1 or abs(foot[0] - item.values["foot_center"]) > 2:
        add("ERROR", "foot", f"建議的腳底 {foot} 與量到的 [{item.values['foot_center']}, {solid}] 不同")
    face_canvas = report["proposal"]["face_on_canvas"]
    try:
        overlays._check_face(face_canvas, area, name)
    except overlays.InvalidSets as error:
        add("ERROR", "face-outside-patch", str(error))
    canvas = overlays.to_canvas(Image.fromarray(pixels), foot)
    face = overlays.face_mask(face_canvas, canvas.shape[:2])
    crop = overlays.region(area)
    weight = np.zeros(canvas.shape[:2], np.uint8)
    weight[crop] = overlays.patch_masks(canvas[crop][..., 3])[1]
    visible = canvas[..., 3] > 0
    allowed = face & visible
    report["coverage"] = {"texture_pixels": area[2] * area[3], "drawn_pixels": int((weight > 0).sum()), "feather_pixels": int(((weight > 0) & (weight < 255)).sum()),
                          "face_pixels": int(allowed.sum()), "face_not_covered": int((allowed & (weight < 255)).sum()), "face_never_drawn": int((allowed & (weight == 0)).sum())}
    boxes = {key: [value["box"][0] + offset[0], value["box"][1] + offset[1], value["box"][2] + offset[0], value["box"][3] + offset[1]] for key, value in record["features"].items()}
    old = overlays.silhouette_weight(canvas, area)
    report["features"] = {}
    for key, feature in record["features"].items():
        x0, y0, x1, y1 = feature["box"]
        box = np.s_[y0 + offset[1]:y1 + offset[1], x0 + offset[0]:x1 + offset[0]]
        seen, drawn = visible[box], weight[box]
        values = {"label": feature["label"], "box": feature["box"], "pixels": int(seen.sum()), "covered_share": round(float((drawn[seen] == 255).mean()), 4), "never_drawn_share": round(float((drawn[seen] == 0).mean()), 4)}
        report["features"][key] = values
        # 與人物輪廓的距離不足時，輪廓旁的改變分不出是表情還是色暈。
        values["touches_silhouette"] = bool(overlays.side_zones(canvas, area, face, [boxes[key]]))
        values["silhouette_share"] = round(float((old[box][seen] < 255).mean()), 4)
        values["outside_outline"] = int((seen & ~face[box]).sum())
        if values["outside_outline"]:
            add("ERROR", "feature-outside", f"{feature['label']}有 {values['outside_outline']} 個像素不在建議的臉部輪廓內")
        if values["covered_share"] < 1:
            add("ERROR", "feature-uncovered", f"{feature['label']}只有 {values['covered_share']:.0%} 能完全蓋住，{values['never_drawn_share']:.0%} 完全畫不到。換表情時會露出原本的五官")
    side = [record["features"][key]["label"] for key, value in report["features"].items() if value["touches_silhouette"]]
    report["side_face"] = bool(side)
    if side:
        add("HUMAN", "side-outline", f"{'、'.join(side)}碰到人物輪廓。每一張表情都必須由人放大確認：{'、'.join(checks.SIDE_CHECKS.values())}")
    for lock in record["locked"]:
        add("HUMAN", "locked", f"{lock['label']}：{lock['reason']}")
    report["simulated"] = simulate(record, canvas, face, area, offset, boxes)
    failed = [key for key, value in report["simulated"].items() if value["problems"]]
    clipped = {key: value["clipped_pixels"] for key, value in report["simulated"].items() if value["clipped_pixels"]}
    if clipped:
        worst = max(clipped, key=clipped.get)
        add("WARNING", "clipped", f"模擬表情有像素超出臉部輪廓，已還原為立繪，最多 {clipped[worst]} 個（{worst}）。眉毛上方的空間有限，蓋在眉毛上的頭髮必須保持原樣")
    if failed:
        add("ERROR", "simulated-expressions", f"八種模擬表情有 {len(failed)} 種不能做成覆蓋圖：{'、'.join(failed)}")
    return finish(report, findings), {"pixels": pixels, "canvas": canvas, "face": face, "weight": weight, "silhouette": old, "offset": offset}


def simulate(record: dict, canvas: np.ndarray, face: np.ndarray, area: list[int], offset: tuple[int, int], boxes: dict[str, list[int]]) -> dict:
    """SIMULATED：以位移產生八種表情，確認這張臉實際走完覆蓋圖的檢查與重組。不是美術。

    範圍以外沒有改變，因此只計算覆蓋範圍，結果與整張計算相同。
    """
    crop = overlays.region(area)
    canvas, face = canvas[crop], face[crop]
    near = [(x0 - area[0], y0 - area[1], x1 - area[0], y1 - area[1]) for x0, y0, x1, y1 in boxes.values()]
    offset, area = (offset[0] - area[0], offset[1] - area[1]), [0, 0, area[2], area[3]]
    features = {key: (cx + offset[0], cy + offset[1], rx, ry) for key, (cx, cy, rx, ry) in ((key, value["warp"]) for key, value in record["features"].items())}
    result = {}
    for name, settings in FACES.items():
        moved = warp(canvas, features, settings)
        moved[..., 3] = canvas[..., 3]
        clipped = int((overlays.changed_pixels(canvas, moved) & ~face).sum())
        full = np.where((face & (canvas[..., 3] > 0))[..., None], moved, canvas)
        # 輪廓不可改變，因此只換顏色。
        full[..., 3] = canvas[..., 3]
        check = overlays.check_expression(canvas, full, area, face, near)
        result[name] = {"problems": sorted({problem.code for problem in check.problems}), "uncovered_pixels": check.values["uncovered_pixels"], "clipped_pixels": clipped, "clearance": check.values["clearance"], "side_pixels": check.values["side_pixels"], "human_review": check.values["human_review"],
                        "largest_error": int(overlays.difference(overlays.compose(canvas, overlays.build_patch(canvas, full, area, face), area), full).max())}
    return result


def finish(report: dict, findings: list[dict]) -> dict:
    count = {level: sum(item["level"] == level for item in findings) for level in ("ERROR", "WARNING", "HUMAN")}
    overlay_codes = ("feature-uncovered", "feature-outside", "simulated-expressions", "face-outside-patch")
    base = [item for item in findings if item["level"] == "ERROR" and item["code"] not in overlay_codes]
    report["findings"], report["count"] = findings, count
    # 三件事分開回答：立繪本身、表情能不能做，以及還要人看什麼。
    report["base_result"] = "ERROR" if base else "PASS"
    report["expression_result"] = "NOT_READY" if count["ERROR"] else "READY_WITH_REVIEW" if report.get("side_face") else "READY"
    report["human_review"] = "PENDING"
    return report


def picture(report: dict, data: dict, path: pathlib.Path) -> None:
    """左為全身與規定範圍，中為臉部輪廓與遮罩，右為深色與淺色背景。紅色畫不到，橘色離人物輪廓太近、必須由人確認。"""
    pixels, offset, area = data["pixels"], data["offset"], report["proposal"]["patch"]
    whole = accept_delivery.on(pixels, (120, 124, 134))
    draw = ImageDraw.Draw(whole, "RGBA")
    for low, high in (checks.HEAD_TOP, checks.FOOT_BOTTOM):
        draw.rectangle((0, low, whole.width, high), fill=(0, 220, 120, 130))
    x, y = area[0] - offset[0], area[1] - offset[1]
    draw.rectangle((x, y, x + area[2], y + area[3]), outline=(90, 160, 255, 255), width=4)
    size = 720
    sheet = Image.new("RGB", (480 + size + 360, size), (16, 22, 42))
    sheet.paste(whole.resize((480, 720), Image.Resampling.LANCZOS), (0, 0))
    crop = overlays.region(area)
    shown = np.asarray(accept_delivery.on(data["canvas"][crop], (128, 128, 128))).astype(float)
    face, weight, old = data["face"][crop] & (data["canvas"][crop][..., 3] > 0), data["weight"][crop], data["silhouette"][crop]
    for where, colour in ((face & (weight == 0), (255, 0, 0)), (face & (weight > 0) & (old < 255), (255, 170, 0))):
        shown[where] = shown[where] * 0.45 + np.array(colour) * 0.55
    close = Image.fromarray(shown.astype(np.uint8)).resize((size, size), Image.Resampling.LANCZOS)
    scale, line = size / area[2], [((px - area[0] + 0.5) * size / area[2], (py - area[1] + 0.5) * size / area[3]) for px, py in report["proposal"]["face_on_canvas"]]
    draw = ImageDraw.Draw(close)
    draw.line(line + line[:1], fill=(0, 255, 120), width=3)
    draw.rectangle([overlays.REACH * scale, overlays.REACH * scale, size - overlays.REACH * scale, size - overlays.REACH * scale], outline=(90, 160, 255))
    sheet.paste(close, (480, 0))
    wide = overlays.region([area[0] - 40, max(0, area[1] - 130), 272, 272])
    for index, colour in enumerate(((250, 250, 250), (10, 12, 24))):
        sheet.paste(accept_delivery.on(data["canvas"][wide], colour).resize((360, 360), Image.Resampling.LANCZOS), (480 + size, 360 * index))
    path.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(path, quality=88)


def write_masks(report: dict, data: dict, folder: pathlib.Path, name: str) -> None:
    """允許修改範圍（原圖座標，給美術端）與覆蓋圖實際的遮罩（畫布座標中的 192×192）。兩者不是同一件事。"""
    alpha = data["pixels"][..., 3]
    inside = overlays.face_mask(report["proposal"]["face"], alpha.shape) & (alpha >= checks.ALPHA_FLOOR)
    Image.fromarray(inside).convert("1").save(folder / f"face-{name}.png", optimize=True)
    Image.fromarray(data["weight"][overlays.region(report["proposal"]["patch"])]).save(folder / f"overlay-mask-{name}.png", optimize=True)


def main(arguments: list[str] | None = None) -> int:
    parser = accept_delivery.Parser(description="評估正式基礎立繪")
    parser.add_argument("body")
    parser.add_argument("picture", type=pathlib.Path)
    parser.add_argument("--output", type=pathlib.Path, required=True)
    parser.add_argument("--proposals", type=pathlib.Path, default=PROPOSALS)
    options = parser.parse_args(arguments)
    try:
        output = options.output.resolve()
        if any(part.lower() in ("art_sources", "assets") for part in output.parts) or output == options.picture.resolve().parent:
            raise InvalidBatch(f"不可輸出到 {output}")
        proposals = load_proposals(options.proposals)
        if options.body not in proposals or not options.picture.is_file():
            raise InvalidBatch(f"沒有 {options.body} 的建議座標，或立繪不存在")
        report, data = assess(options.body, options.picture, proposals[options.body])
        output.mkdir(parents=True, exist_ok=True)
        name = options.body.replace("/", "-")
        if data:
            picture(report, data, output / f"base-{name}.jpg")
            write_masks(report, data, output, name)
        accept_delivery.write(output / f"base-{name}.json", json.dumps(accept_delivery.overlays_finite(report), ensure_ascii=False, indent=1) + "\n")
    except InvalidBatch as error:
        print(f"無法評估：{error}", file=sys.stderr)
        return 3
    except Exception:  # 中斷不可變成 Python 預設的 1。
        traceback.print_exc()
        return 3
    print(f"{options.body}：立繪 {report['base_result']}，表情製作 {report['expression_result']}，人工審核 {report['human_review']}")
    for item in report["findings"]:
        print(f"{item['level']} {item['code']} {item['message']}")
    return 2 if report["count"]["ERROR"] else 1 if report["count"]["WARNING"] else 0


if __name__ == "__main__":
    sys.exit(main())
