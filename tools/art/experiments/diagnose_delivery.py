#!/usr/bin/env python3
"""退件原因的診斷：為真實的交付圖量出五官位移、殘影、容量與重組，並畫出對照圖。需要 Pillow 與 numpy，約一分鐘。

**不是驗收**。正式判定一律以 accept_delivery.py 為準，這裡的合成與試算都不可當成正式素材。只讀取交付圖，結果寫到另外的目錄。
「只換臉部」是可行性試算：把交付圖的臉直接貼進核准的臉部遮罩，扣掉膚色的中位差，邊緣漸層，再以正式的檢查量一次。
用法：python3 tools/art/experiments/diagnose_delivery.py 批次目錄 --archive 美術分支的目錄 --output build/art/diagnosis
"""
from __future__ import annotations

import argparse
import json
import pathlib
import sys

import numpy as np
from PIL import Image

sys.path[:0] = [str(pathlib.Path(__file__).resolve().parent), str(pathlib.Path(__file__).resolve().parents[1])]
import accept_delivery  # noqa: E402
import align_expression as study  # noqa: E402
import delivery_checks as checks  # noqa: E402
import legacy_overlay  # noqa: E402
import overlays  # noqa: E402
import trial_artists  # noqa: E402
from compression_sheets import HEAT_GAIN, TILE, heat, sheet  # noqa: E402
from edge_acceptance import LABELS  # noqa: E402

# 五官位移最多找這麼遠，單位為像素。
SEARCH = 16


def bodies_of(archive: pathlib.Path, wanted: set[str] | None = None) -> dict[str, checks.Body]:
    """已登記的服裝，加上核准試作中指定的那些。wanted 為 None 時載入全部試作。"""
    sets = overlays.load_sets()
    trials = [trial_artists.as_set(name, record, archive) for name, record in trial_artists.load().items() if wanted is None or name in wanted]
    return checks.registered_bodies(sets | {"sets": sets["sets"] + trials})


def grey(pixels: np.ndarray) -> np.ndarray:
    return study.eight_bit(study.on_grey(study.premultiply(pixels)))


def displacement(base: np.ndarray, delivery: np.ndarray, box: tuple[int, int, int, int]) -> dict:
    """立繪上的一塊在交付圖中移到哪裡。以亮度的相關係數比對，表情改變時相關會降低，只能當成大約的位置。"""
    left, top, right, bottom = box
    bright = [pixels[..., :3].astype(np.float64) @ np.array([0.299, 0.587, 0.114]) for pixels in (base, delivery)]
    wanted = bright[0][top:bottom, left:right] - bright[0][top:bottom, left:right].mean()
    best = (-1.0, 0, 0)
    for dy in range(-SEARCH, SEARCH + 1):
        for dx in range(-SEARCH, SEARCH + 1):
            found = bright[1][top + dy:bottom + dy, left + dx:right + dx]
            found = found - found.mean()
            best = max(best, (float((wanted * found).sum() / np.sqrt((wanted ** 2).sum() * (found ** 2).sum())), dx, dy))
    return {"correlation": round(best[0], 3), "dx": best[1], "dy": best[2]}


def describe(item: checks.Item) -> dict:
    return {"decision": item.decision, "notes": [note.message for note in item.notes if note.level != "info"]}


def diagnose(body: checks.Body, expression: str, delivery: np.ndarray, output: pathlib.Path) -> tuple[dict, dict[str, np.ndarray]]:
    prepared = checks.Prepared.load(body)
    base, area = prepared.source, list(body.patch)
    result = study.analyse(base, delivery, body.alignment_box, body.outline)
    allowed, pixels = result["allowed"], result["face_pixels"]
    old = study.compose(base, pixels, legacy_overlay.alignment_mask(base[..., 3], allowed))
    full = checks.on_canvas(result["composite"], prepared)
    patch = overlays.build_patch(prepared.canvas, full, area, prepared.face)
    name = f"{body.name.split('_')[1]}-{expression}"
    file = output / f"DIAGNOSTIC-{name}.webp"
    Image.fromarray(patch).save(file, "WEBP", lossless=True, quality=80, method=6, exact=True)
    boxes = {key: tuple(value - body.offset[index % 2] for index, value in enumerate(box)) for key, box in zip(overlays.FEATURES, body.boxes)}
    columns = [x for x, _ in body.outline]
    middle = (min(columns) + max(columns)) // 2
    nose = (middle - 25, boxes["eye_l"][3] + 4, middle + 10, boxes["mouth"][1] - 3)
    skin = allowed & (base[..., 3] >= study.ALPHA_CEILING)
    tone = np.median((delivery[..., :3].astype(np.float32) - base[..., :3])[skin], axis=0)
    trial = study.compose(base, np.clip(delivery[..., :3].astype(np.float32) - tone, 0, 255), study.blend_mask(allowed))
    trial_item, composite_item = (checks.Item(name, body.name, expression) for _ in range(2))
    checks.check_expression(trial_item, trial, prepared)
    check = overlays.check_expression(prepared.canvas, full, area, prepared.face, body.boxes)
    values = {"displacement": {key: displacement(base, delivery, box) for key, box in {**boxes, "nose": nose}.items()}, "skin_tone": [float(value) for value in tone],
              "ghost": {"new": result["measured"]["ghost"], "old": study.ghost_of(base, pixels, old, allowed)}, "patch_webp_kib": round(file.stat().st_size / 1024, 1),
              "recomposition": checks.recompose(prepared, full, patch), "composite_problems": [problem.message for problem in check.problems], "face_only_trial": describe(trial_item)}
    return values, {"base": grey(base), "delivery": grey(delivery), "corrected": study.eight_bit(result["images"]["corrected"]), "old": grey(old), "composite": grey(result["composite"]), "trial": grey(trial),
                    "allowed": allowed, "outline": np.array(body.outline), "boxes": np.array(list(boxes.values()))}


def tile(pixels: np.ndarray, sharp: bool = False) -> Image.Image:
    image = Image.fromarray(pixels)
    scale = TILE / max(image.size)
    small = image.resize((round(image.width * scale), round(image.height * scale)), Image.Resampling.NEAREST if sharp else Image.Resampling.LANCZOS)
    result = Image.new("RGB", (TILE, TILE), (16, 22, 42))
    result.paste(small, ((TILE - small.width) // 2, (TILE - small.height) // 2))
    return result


def draw(pictures: dict[tuple[str, str], dict[str, np.ndarray]], names: dict[str, str], output: pathlib.Path, simulated: bool) -> None:
    first = "SIMULATED 核准立繪" if simulated else "核准立繪"
    whole, head, zoom, trial = [], [], [], []
    for (character, expression), shown in pictures.items():
        label = f"{names[character]}\n{LABELS[expression]}"
        base, delivery, corrected = shown["base"], shown["delivery"], shown["corrected"]
        whole.append((f"{label}\n\n全身", [tile(pixels) for pixels in (base, delivery, heat(base, delivery), heat(base, corrected))]))
        (left, top), (right, bottom) = shown["outline"].min(axis=0), shown["outline"].max(axis=0)
        x, y = (left + right) // 2, (top + bottom) // 2
        near = np.s_[max(0, y - 130):y + 130, x - 130:x + 130]
        allowed = Image.fromarray(shown["allowed"]).convert("L")
        line = np.asarray(allowed) > np.asarray(allowed.filter(study.ImageFilter.MinFilter(3)))
        maps = [heat(base, pixels).copy() for pixels in (delivery, corrected)]
        for pixels in maps:
            pixels[line] = (0, 255, 120)
        head.append((f"{label}\n\n頭部\n綠線以內\n可以改變", [tile(pixels[near]) for pixels in (base, delivery, corrected, shown["composite"], *maps)]))
        boxes = shown["boxes"]
        # 左右眉眼各取一塊，嘴與下巴一塊，都是正方形。
        for title, chosen in (("左側眉眼", boxes[[0, 2]]), ("右側眉眼", boxes[[1, 3]]), ("嘴與下巴", np.vstack([boxes[4], [boxes[4][0], bottom, boxes[4][2], bottom + 4]]))):
            (x0, y0), (x1, y1) = chosen[:, :2].min(axis=0), chosen[:, 2:].max(axis=0)
            side = max(x1 - x0, y1 - y0) + 20
            spot = np.s_[(y0 + y1 - side) // 2:(y0 + y1 + side) // 2, (x0 + x1 - side) // 2:(x0 + x1 + side) // 2]
            zoom.append((f"{label}\n\n{title}\n放大 {TILE / side:.1f} 倍", [tile(shown[name][spot], True) for name in ("base", "delivery", "corrected", "old", "composite")]))
            trial.append((f"{label}\n\n{title}\n\n可行性試算\n非正式素材", [tile(shown[name][spot], True) for name in ("base", "delivery", "trial")] + [tile(shown["trial"][near])]))
    sheet(whole, [first, "交付圖", f"差異 {HEAT_GAIN} 倍，交付原樣", f"差異 {HEAT_GAIN} 倍，對齊並修正色偏後"], output / "full.jpg")
    sheet(head, [first, "交付圖", "對齊並修正色偏", "診斷用合成", f"差異 {HEAT_GAIN} 倍，交付原樣", f"差異 {HEAT_GAIN} 倍，對齊後"], output / "head.jpg")
    sheet(zoom, [first, "交付圖", "對齊並修正色偏", "診斷用合成，舊工具", "診斷用合成，新工具"], output / "zoom.jpg")
    sheet(trial, [first, "交付圖", "只換臉部", "只換臉部，頭部"], output / "face-only-trial.jpg")


def main(arguments: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="診斷交付圖被退件的原因，不是驗收")
    parser.add_argument("batch", type=pathlib.Path)
    parser.add_argument("--archive", type=pathlib.Path, required=True)
    parser.add_argument("--output", type=pathlib.Path, required=True)
    options = parser.parse_args(arguments)
    output, information = accept_delivery.safe_output(options.output, options.batch), accept_delivery.read_information(options.batch)
    output.mkdir(parents=True, exist_ok=True)
    (output / accept_delivery.MARKER).touch()
    roster = checks.load_roster()
    items, problems = checks.collect(options.batch, roster)
    items = [item for item in items if item.name != checks.REFERENCE]
    bodies, values, skipped, pictures = bodies_of(options.archive, {item.body for item in items}), {}, {}, {}
    for item in items:
        body = bodies.get(checks.body_id(item.body))
        delivery = checks.read_png(options.batch / item.path, item) if body else None
        if delivery is None:
            skipped[item.path] = describe(item)["notes"] if body else ["這套服裝沒有登記，無法診斷"]
            continue
        found, shown = diagnose(body, item.name, delivery, output)
        values[item.path] = {"sha256": item.sha256, "delivery_notes": describe(item)["notes"]} | found
        pictures[item.body.split("/")[0], item.name] = shown
    report = {"note": "DIAGNOSTIC：退件原因的診斷，不是驗收，合成與試算都不是正式素材。正式判定見 accept_delivery.py 的 report.json。",
              "simulated": information["simulated"], "evidence": "SIMULATED" if information["simulated"] else "REAL",
              "batch_notes": [note.message for note in problems], "skipped": skipped, "pictures": values}
    text = json.dumps(study.finite(report), ensure_ascii=False, indent=1)
    (output / "diagnosis.json").write_text(text + "\n", encoding="utf-8")
    print(text)
    if not pictures:
        print("沒有任何一張可以診斷", file=sys.stderr)
        return 3
    draw(pictures, {record["id"]: record["label"] for record in roster["characters"]}, output, information["simulated"])
    return 0


if __name__ == "__main__":
    sys.exit(main())
