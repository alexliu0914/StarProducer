#!/usr/bin/env python3
"""檢查一整批美術交付，輸出 report.html、report.json、覆蓋圖與人工審核表。需要 Pillow 與 numpy。

只讀取交付檔案，結果一律寫到另外的目錄，不修改原圖，也不寫入 assets/。規格見 docs/CHARACTER_DELIVERY.md，用法見 docs/DELIVERY_ACCEPTANCE.md。
量測通過不代表核准。每一張都必須由人在 reviews.json 逐項確認五官完整並填寫 APPROVED，而且審核綁定檔案的校驗碼，換圖後要重新審核。
結束碼：0 全部核准，1 有待人工審核或暫時無法檢查的圖，2 有退件，3 無法執行。
核准試作的藝人不在遊戲的美術清單，立繪在美術分支，因此要以 --archive 指定解出的目錄。
每一批都必須附 delivery.json，寫明是不是模擬素材。
用法：python3 tools/art/accept_delivery.py 批次目錄 --output build/art/delivery/批次名稱 [--archive 美術分支的目錄] [--reviews 審核表.json]
"""
from __future__ import annotations

import argparse
import concurrent.futures
import hashlib
import html
import json
import os
import pathlib
import shutil
import sys
import traceback
import typing

import numpy as np
from PIL import Image, ImageDraw

import delivery_checks as checks
import head_template
import overlays
import shared_heads
import trial_artists
from delivery_checks import NEUTRAL, PASS, REFERENCE, REJECT, REVIEW, WAITING, InvalidBatch, Item, Note, Prepared
import fixed_features

STATUSES = ("PENDING", "APPROVED", "REJECTED")
LABELS = {PASS: "符合", REVIEW: "需人工確認", REJECT: "退件", WAITING: "無法檢查", "existing": "已登記", "trial": "試作", "missing": "缺圖",
          "accepted": "核准", "pending": "待審核", "rejected": "退件", "simulated": "模擬"}
SIMULATED = "SIMULATED 模擬素材，不是正式美術。只用來測試工具，任何結果都不能算核准。"
TRIAL = "TRIAL 試作：正式美術的驗收，但不在遊戲的美術清單，也不是可簽約的人物。"
SETS_MANIFEST = overlays.MANIFEST
# 逐項確認的結果。空的代表還沒有看。
ANSWERS = ("", "OK", "NG")


# 模擬素材的覆蓋圖放在名稱不同的目錄，離開輸出目錄後仍看得出不是正式美術。
OVERLAYS = {False: "overlays", True: "overlays-SIMULATED"}
TRIAL_OVERLAYS = "overlays-TRIAL"
MARKER = ".art-delivery-output"
OWNED = (MARKER, "images", *OVERLAYS.values(), TRIAL_OVERLAYS, "report.json", "report.html", "reviews.json")


def safe_output(output: pathlib.Path, batch: pathlib.Path) -> pathlib.Path:
    output, batch = output.resolve(), batch.resolve()
    if any(part.lower() in ("art_sources", "assets") for part in output.parts) or output == batch or batch in output.parents or output in batch.parents:
        raise InvalidBatch(f"不可輸出到 {output}，請指定交付、原圖與正式素材以外的目錄")
    for name in OWNED:
        if (output / name).is_symlink():
            raise InvalidBatch(f"{output / name} 是符號連結，可能寫到別的地方")
    # 重跑時會清除上一次的圖片，因此只接受空目錄，或這個工具自己產生的目錄。
    if output.exists() and (not output.is_dir() or any(output.iterdir()) and not _is_ours(output)):
        raise InvalidBatch(f"{output} 不是空目錄，也不是這個工具產生的，為避免刪除其他檔案不使用")
    return output


def overlay_folder(output: pathlib.Path, simulated: bool, trial: bool) -> pathlib.Path:
    """正式、試作與模擬的覆蓋圖分開存放，離開輸出目錄後仍看得出來源。"""
    return output / (TRIAL_OVERLAYS if trial and not simulated else OVERLAYS[simulated])


def _is_ours(output: pathlib.Path) -> bool:
    """標記在開始時就寫入，因此中斷過的目錄也能重跑。"""
    return (output / MARKER).is_file()


def read_information(batch: pathlib.Path) -> dict:
    """每一批都要寫明素材的來源。沒有寫明時無法執行，避免模擬素材被當成真實素材核准。simulated 只能是布林值，避免打錯字。"""
    path = batch / "delivery.json"
    if not path.is_file():
        raise InvalidBatch("批次必須附上 delivery.json，並寫明 simulated 是 true 或 false")
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, UnicodeDecodeError, json.JSONDecodeError) as error:
        raise InvalidBatch(f"delivery.json 無法讀取：{error}") from error
    if not isinstance(data, dict) or set(data) - {"simulated", "note"} or type(data.get("simulated")) is not bool:
        raise InvalidBatch("delivery.json 只能有 simulated（true 或 false）與 note")
    return data


# ---- 人工審核 ----

def _unique(pairs: list[tuple[str, typing.Any]]) -> dict:
    """重複的鍵在 JSON 中只會留下最後一個，先寫的 NG 或退件會消失，因此直接拒絕。"""
    result = dict(pairs)
    if len(result) != len(pairs):
        names = [name for name, _ in pairs]
        raise InvalidBatch(f"審核表有重複的鍵：{'、'.join(sorted({name for name in names if names.count(name) > 1}))}")
    return result


def load_reviews(path: pathlib.Path) -> dict[str, dict]:
    try:
        data = json.loads(path.read_text(encoding="utf-8"), object_pairs_hook=_unique)
        records = data["items"]
        if data["schema"] != 1 or not isinstance(records, dict):
            raise KeyError("schema")
    except (OSError, UnicodeDecodeError, json.JSONDecodeError, KeyError, TypeError) as error:
        raise InvalidBatch(f"審核表無法讀取：{error}") from error
    for name, record in records.items():
        check_record(name, record)
        if not isinstance(record.setdefault("history", []), list):
            raise InvalidBatch(f"{name} 的 history 必須是清單")
        for number, old in enumerate(record["history"], 1):
            check_record(f"{name} 的第 {number} 筆歷史", old)
    return records


def check_record(name: str, record: typing.Any) -> None:
    """一筆審核紀錄，歷史也用同一套規則。可以省略的欄位補上空白。"""
    if not isinstance(record, dict) or record.get("status") not in STATUSES:
        raise InvalidBatch(f"{name} 的 status 必須是 {'、'.join(STATUSES)}")
    if not all(isinstance(record.setdefault(key, ""), str) for key in ("sha256", "context", "reviewer", "date", "note")):
        raise InvalidBatch(f"{name} 的欄位必須是文字")
    if record["status"] != "PENDING" and not (record["reviewer"].strip() and record["date"].strip()):
        raise InvalidBatch(f"{name} 已審核，必須填寫 reviewer 與 date")
    answers = record.get("checks", {})
    if not isinstance(answers, dict) or not all(key in checks.FEATURE_CHECKS or key in checks.SIDE_CHECKS or key.startswith(checks.LOCKED) for key in answers) or not all(isinstance(value, str) and value in ANSWERS for value in answers.values()):
        raise InvalidBatch(f"{name} 的 checks 只能有 {'、'.join([*checks.FEATURE_CHECKS, *checks.SIDE_CHECKS])} 與 {checks.LOCKED}編號，內容為 OK、NG 或空白")


def merge_reviews(items: list[Item], previous: dict[str, dict]) -> dict[str, dict]:
    """審核綁定圖片與依據的立繪。任何一個改變就回到待審核。

    人填寫過的紀錄都留在 history，不會遺失。換回先前退件的同一張圖時恢復退件。**核准永遠不從歷史恢復**，換過圖或依據就要重新確認，否則較早的核准可能蓋過後來的退件。沒有交付的紀錄原樣保留。
    """
    merged = {name: record for name, record in previous.items() if name not in {item.path for item in items}}
    for item in items:
        old = previous.get(item.path)
        history = list(old["history"]) if old else []
        if old and (old["sha256"], old["context"]) == (item.sha256, item.context):
            merged[item.path] = with_questions(item, old)
            continue
        if old and _touched(old):
            history.append({name: value for name, value in old.items() if name != "history"})
        same = next((record for record in reversed(history) if (record["sha256"], record["context"]) == (item.sha256, item.context) and record["status"] == "REJECTED"), None)
        new = {"sha256": item.sha256, "context": item.context, "status": "PENDING", "reviewer": "", "date": "", "note": ""}
        merged[item.path] = with_questions(item, same or new) | {"history": history}
    for item in items:
        require_answers(item, merged[item.path])
    return dict(sorted(merged.items()))


def with_questions(item: Item, record: dict) -> dict:
    """補上還沒有的逐項確認欄位，一律空白。已經填寫的不變，工具不代填。"""
    return record | ({"checks": dict.fromkeys(item.confirm, "") | record.get("checks", {})} if item.confirm else {})


def require_answers(item: Item, review: dict) -> None:
    """五官、側臉的輪廓與不可改變的物件都要逐項看過。只填 APPROVED，或有項目不合格時，都不接受。"""
    missing = unanswered(item, review)
    if review["status"] == "APPROVED" and item.confirm and missing:
        raise InvalidBatch(f"{item.path} 標示為 APPROVED，但這些項目還沒有確認為 OK：{'、'.join(f'{name}（{label}）' for name, label in missing.items())}")


def unanswered(item: Item, review: dict) -> dict[str, str]:
    """還沒有確認為 OK 的項目。五官一律列入，不看這張圖走過哪些檢查。"""
    return {name: label for name, label in (checks.FEATURE_CHECKS | item.confirm).items() if review.get("checks", {}).get(name) != "OK"}


def _touched(record: dict) -> bool:
    """有人填寫過，包含還沒決定但已留下意見的紀錄。"""
    return record["status"] != "PENDING" or any(record[key] for key in ("reviewer", "date", "note")) or any(record.get("checks", {}).values())


def _written(record: dict | None) -> list[dict]:
    """一筆紀錄中由人填寫的全部內容，包含歷史。"""
    if record is None:
        return []
    # 工具補上的空白欄位不算人填寫的內容。
    return [{key: value for key, value in one.items() if key not in ("history", "checks")} | {"checks": {name: answer for name, answer in one.get("checks", {}).items() if answer}}
            for one in [record, *record["history"]] if _touched(one)]


def read_reviews(output: pathlib.Path, given: pathlib.Path | None) -> tuple[dict[str, dict], bytes | None]:
    """回傳審核紀錄，以及輸出目錄內審核表目前的內容。寫回之前要再核對一次，避免蓋掉執行期間有人填寫的結果。"""
    own = output / "reviews.json"
    stored = own.read_bytes() if own.is_file() else None
    if given is None or given.resolve() == own.resolve():
        return (load_reviews(own) if stored is not None else {}), stored
    if not given.is_file():
        raise InvalidBatch(f"審核表不存在：{given}")
    records = load_reviews(given)
    if stored is not None:
        for name, record in load_reviews(own).items():
            if any(one not in _written(records.get(name)) for one in _written(record)):
                raise InvalidBatch(f"輸出目錄的 reviews.json 有 {name} 的審核紀錄，與指定的審核表不同。請先合併成一份")
    return records, stored


def final_state(item: Item, review: dict, simulated: bool) -> str:
    """量測退件的圖不能靠人工核准通過，必須重畫或修正規格。沒有逐項確認的圖不會是核准。"""
    if item.decision == REJECT or review["status"] == "REJECTED":
        return "rejected"
    if simulated:
        return "simulated"
    return "accepted" if review["status"] == "APPROVED" and item.decision in (PASS, REVIEW) and not unanswered(item, review) else "pending"


# ---- 逐套服裝 ----

def on(pixels: np.ndarray, colour: tuple[int, int, int]) -> Image.Image:
    backdrop = Image.new("RGBA", (pixels.shape[1], pixels.shape[0]), (*colour, 255))
    backdrop.alpha_composite(Image.fromarray(pixels))
    return backdrop.convert("RGB")


def picture_base(pixels: np.ndarray, path: pathlib.Path, simulated: bool) -> None:
    """全身縮圖，標出頭頂與鞋底的規定範圍。"""
    image = on(pixels, (120, 124, 134))
    draw = ImageDraw.Draw(image, "RGBA")
    for low, high in (checks.HEAD_TOP, checks.FOOT_BOTTOM):
        draw.rectangle((0, low, image.width, high), fill=(0, 220, 120, 130))
    save(image.resize((400, 600), Image.Resampling.LANCZOS), path, simulated)


def head_area(pixels: np.ndarray) -> tuple[slice, slice] | None:
    """頭頂往下 320 像素。新的立繪還沒有登記五官的位置，而馬尾與肩膀會讓臉偏離中央，因此左右取人物的全寬。"""
    solid = pixels[..., 3] > 128
    rows = np.flatnonzero(solid.any(axis=1))
    if not rows.size:
        return None
    down = slice(int(rows[0]), int(rows[0]) + 320)
    columns = np.flatnonzero(solid[down].any(axis=0))
    return down, slice(int(columns[0]), int(columns[-1]) + 1)


def picture_head(pixels: np.ndarray, path: pathlib.Path, simulated: bool) -> None:
    """基礎立繪的頭部放大 3 倍，用來確認五官。"""
    area = head_area(pixels)
    if area is None:
        return
    head = on(pixels[area], (222, 218, 208))
    save(head.resize((head.width * 3, head.height * 3), Image.Resampling.LANCZOS), path, simulated)


def picture_face(prepared: Prepared, full: np.ndarray, path: pathlib.Path, simulated: bool) -> None:
    """由左至右為普通、這個表情、深色背景，以及與普通的差異。"""
    left, top, width, height = prepared.body.patch
    area = overlays.region([max(0, left - 40), max(0, top - 60), width + 80, height + 80])
    base, face = prepared.canvas[area], full[area]
    heat = checks.align_expression.heat(np.asarray(on(base, (128, 128, 128))), np.asarray(on(face, (128, 128, 128))))
    tiles = [on(base, (222, 218, 208)), on(face, (222, 218, 208)), on(face, (24, 28, 44)), Image.fromarray(heat)]
    sheet = Image.new("RGB", (sum(tile.width for tile in tiles), tiles[0].height))
    for index, tile in enumerate(tiles):
        sheet.paste(tile, (index * tile.width, 0))
    save(sheet, path, simulated)


def picture_features(prepared: Prepared, full: np.ndarray, path: pathlib.Path, simulated: bool) -> None:
    """五官放大 5 倍，用來逐項確認是否完整。由上至下與 FEATURE_CHECKS 的順序相同，由左至右為普通、這個表情。放大用最近鄰，不掩蓋瑕疵。"""
    boxes = [(max(0, left - 14), max(0, top - 14), right + 14, bottom + 14) for left, top, right, bottom in prepared.body.boxes]
    width, height = max(right - left for left, _, right, _ in boxes), sum(bottom - top + 4 for _, top, _, bottom in boxes)
    sheet, at = Image.new("RGB", (width * 2 + 4, height)), 0
    for left, top, right, bottom in boxes:
        for column, pixels in enumerate((prepared.canvas, full)):
            sheet.paste(on(pixels[top:bottom, left:right], (222, 218, 208)), (column * (width + 4), at))
        at += bottom - top + 4
    save(sheet.resize((sheet.width * 5, sheet.height * 5), Image.Resampling.NEAREST), path, simulated)


def picture_side(prepared: Prepared, full: np.ndarray, path: pathlib.Path, simulated: bool) -> None:
    """碰到輪廓的五官放大 6 倍。每列一個五官，由左至右為普通、這個表情、差異，先淺色再深色背景。放大用最近鄰，不掩蓋瑕疵。"""
    rows = []
    for box in prepared.body.boxes:
        if not overlays.side_zones(prepared.canvas, list(prepared.body.patch), prepared.face, [box]):
            continue
        near = np.s_[box[1] - 14:box[3] + 14, box[0] - 14:box[0] + 46]
        tiles = []
        for colour in ((236, 232, 224), (18, 20, 34)):
            base, face = (np.asarray(on(pixels[near], colour)) for pixels in (prepared.canvas, full))
            tiles += [base, face, checks.align_expression.heat(base, face)]
        rows.append(np.concatenate(tiles, axis=1))
    height = max(row.shape[0] for row in rows)
    sheet = np.concatenate([np.pad(row, ((0, height - row.shape[0]), (0, 0), (0, 0))) for row in rows])
    image = Image.fromarray(sheet)
    save(image.resize((image.width * 6, image.height * 6), Image.Resampling.NEAREST), path, simulated)


def save(image: Image.Image, path: pathlib.Path, simulated: bool) -> None:
    if simulated:
        draw = ImageDraw.Draw(image)
        draw.rectangle((0, 0, 86, 15), fill=(200, 30, 30))
        draw.text((4, 2), "SIMULATED", fill=(255, 255, 255))
    path.parent.mkdir(parents=True, exist_ok=True)
    image.save(path, quality=90)


def process_body(name: str, items: list[Item], batch: pathlib.Path, output: pathlib.Path, body: checks.Body | None, simulated: bool, approved: str = "",
                 shared: dict | None = None, archive: pathlib.Path | None = None) -> tuple[list[Item], dict]:
    """檢查一套服裝的全部圖片，並產生覆蓋圖。每一套互不影響，因此可以平行執行。approved 是試作藝人核准的立繪的校驗碼，shared 是固定頭部的登記。"""
    trial = body is not None and body.trial is not None
    summary = {"registered": body is not None and not trial, "trial": bool(approved), "patches": [], "problems": [], "confirm": []}
    pictures = output / "images" / name
    prepared, faces, delivered = None, {}, {}
    head = head_template.load(name.split("/")[0]) if shared else None
    # 沒有指定 --archive 時，仍綁定核准試作的立繪。核准的立繪改變後，先前的審核要重新確認。
    context = body.context() if body else checks.fingerprint(approved)
    registered = hashlib.sha256(body.reference.read_bytes()).hexdigest() if body else approved
    replaced = next((item for item in items if registered and item.name == REFERENCE and item.sha256 != registered), None)
    for item in items:
        pixels = checks.read_png(batch / item.path, item)
        if pixels is not None and item.sha256 != registered:
            item.picture = checks.thumbnail(pixels)
        if item.name == REFERENCE:
            # 登記的就是這一張時，核准維持有效。登記了另一張，核准就要重新確認。
            item.context = context if item is replaced else checks.fingerprint(REFERENCE)
            if shared:
                item.context = checks.fingerprint(item.context, shared_heads.context(name, shared, REFERENCE))
            if pixels is not None:
                item.confirm |= checks.FEATURE_CHECKS
                checks.check_base(item, pixels)
                if shared:
                    shared_heads.check_head(item, pixels, head, shared["shift"])
                picture_base(pixels, pictures / "reference.jpg", simulated)
                picture_head(pixels, pictures / "reference-features.jpg", simulated)
            if item is replaced:
                item.add(REVIEW, "base-replaced", "這套服裝已登記另一張基礎立繪。更換後全部表情都要重做")
            continue
        item.context = checks.fingerprint(context, shared_heads.context(name, shared, item.name)) if shared else context
        if trial and item.name not in body.trial:
            item.add(REJECT, "trial-expression", f"目前只核准試作 {'、'.join(body.trial)}，通過驗收後才能交付其他表情")
        elif body is None and approved:
            item.add(WAITING, "trial-archive", "核准試作的立繪在美術分支，請以 --archive 指定解出的目錄")
        elif body is None:
            item.add(WAITING, "not-registered", "這套服裝還沒有登記定位與臉部輪廓，無法檢查表情")
        elif replaced:
            item.add(WAITING, "base-replaced", "同一批交付了另一張基礎立繪。新的立繪登記之後才能檢查表情")
        elif pixels is not None and item.decision != REJECT:
            prepared = prepared or Prepared.load(body)
            full = checks.check_expression(item, pixels, prepared)
            if shared:
                shared_heads.check_source(item, pixels, prepared.source, head, shared, archive)
            if full is not None and item.decision != REJECT:
                faces[item.name], delivered[item.name] = full, item
                picture_face(prepared, full, pictures / f"{item.name}.jpg", simulated)
                picture_features(prepared, full, pictures / f"{item.name}-features.jpg", simulated)
                if prepared.side:
                    picture_side(prepared, full, pictures / f"{item.name}-side.jpg", simulated)
    fixed = fixed_features.load().get(name) if body else None
    for item in items if fixed and fixed.sha256 == registered else ():
        # 規則之前已個別核准的圖，審核的依據不變。
        if item.name != REFERENCE and fixed.accepted.get(item.name) != item.sha256:
            item.context = checks.fingerprint(item.context, fixed.context())
        if item.name in faces:
            fixed_features.check(item, faces[item.name], prepared.canvas, fixed)
            if item.decision == REJECT:
                del faces[item.name], delivered[item.name]
    if faces:
        checks.check_different_faces(delivered, faces, prepared)
        area, folder, patches = list(body.patch), overlay_folder(output, simulated, trial) / name, {}
        folder.mkdir(parents=True, exist_ok=True)
        for expression, full in {NEUTRAL: prepared.canvas, **faces}.items():
            patch = overlays.build_patch(prepared.canvas, full, area, prepared.face)
            path = folder / f"patch_{expression}.webp"
            Image.fromarray(patch).save(path, "WEBP", lossless=True, quality=80, method=6, exact=True)
            with Image.open(path) as image:
                patches[expression] = np.asarray(image.convert("RGBA"))
            if expression in delivered:
                error = checks.recompose(prepared, full, patches[expression])
                delivered[expression].values["recomposition"] = error
                if not checks.recomposed(error):
                    delivered[expression].add(REJECT, "recomposition", f"重組後與完整的表情圖不同：{error}")
        problems, summary["confirm"] = overlays.check_delivered(prepared.canvas, patches, area, prepared.face, body.boxes)
        summary["problems"] = [problem.message for problem in problems]
    return items, summary


def run(batch: pathlib.Path, output: pathlib.Path, *, roster: dict | None = None, sets: dict | None = None, reviews: pathlib.Path | None = None, workers: int | None = None,
        archive: pathlib.Path | None = None, trials: dict[str, dict] | None = None, shared: dict[str, dict] | None = None) -> dict:
    """archive 是美術分支解出的目錄。trials 是核准試作的服裝，預設讀取 trial_artists.json。shared 是固定頭部的造型，預設讀取 head_templates.json。"""
    batch, output = batch.absolute(), safe_output(output, batch)
    roster, sets, information = roster or checks.load_roster(), sets or overlays.load_sets(), read_information(batch)
    items, notes = checks.collect(batch, roster)
    previous, stored = read_reviews(output, reviews)
    trials = {name: record for name, record in (trial_artists.load() if trials is None else trials).items() if checks.body_id(name) not in checks.registered_bodies(sets)}
    if archive:
        delivered = {item.body for item in items}
        sets = sets | {"sets": sets["sets"] + [trial_artists.as_set(name, record, archive) for name, record in trials.items() if name in delivered]}
    output.mkdir(parents=True, exist_ok=True)
    (output / MARKER).touch()
    # 先刪除上一次的報告。中途拒絕執行或中斷時，舊的「核准」不可留在已經換過的圖旁邊。審核表不刪。
    for name in ("report.json", "report.html"):
        (output / name).unlink(missing_ok=True)
    remove(output, "images")
    remove(output, *OVERLAYS.values(), TRIAL_OVERLAYS)
    try:
        return _run(batch, output, roster, sets, information, items, notes, previous, stored, trials, workers, shared_heads.load() if shared is None else shared, archive.absolute() if archive else None)
    except BaseException:
        # 沒有完成審核核對的覆蓋圖不可留下。對照圖保留，填寫審核表時還要看。
        remove(output, *OVERLAYS.values(), TRIAL_OVERLAYS)
        raise


def remove(output: pathlib.Path, *names: str) -> None:
    for name in names:
        if (output / name).exists():
            shutil.rmtree(output / name)


def _run(batch: pathlib.Path, output: pathlib.Path, roster: dict, sets: dict, information: dict, items: list[Item], notes: list[Note], previous: dict[str, dict], stored: bytes | None,
         trials: dict[str, dict], workers: int | None, shared: dict[str, dict], archive: pathlib.Path | None) -> dict:
    simulated, bodies = information["simulated"], checks.registered_bodies(sets)
    groups: dict[str, list[Item]] = {}
    for item in items:
        groups.setdefault(item.body, []).append(item)
    tasks = [(name, group, batch, output, bodies.get(checks.body_id(name)), simulated, trials[name]["base"]["sha256"] if name in trials else "", shared.get(name), archive) for name, group in groups.items()]
    summaries, checked = {}, []
    workers = workers or min(4, os.cpu_count() or 1)
    if workers == 1 or len(tasks) < 2:
        results = [process_body(*task) for task in tasks]
    else:
        with concurrent.futures.ProcessPoolExecutor(workers) as pool:
            results = [future.result() for future in [pool.submit(process_body, *task) for task in tasks]]
    for task, (group, summary) in zip(tasks, results):
        summaries[task[0]] = summary
        checked += group
        notes += [Note(REJECT, "overlay-set", f"{task[0]}：{problem}") for problem in summary["problems"]]
    checked.sort(key=lambda item: item.path)
    checks.check_same_pictures(checked, checks.known_pictures())
    merged = merge_reviews(checked, previous)
    states = {item.path: final_state(item, merged[item.path], simulated) for item in checked}
    for body, summary in summaries.items():
        remove_rejected(overlay_folder(output, simulated, summary["trial"]), body, checked, states, summary)
    report = {"schema": 1, "report": "delivery", "batch": batch.name, "simulated": simulated, "evidence": "SIMULATED" if simulated else "REAL", "note": information.get("note", ""),
              "notes": [vars(note) for note in notes], "items": [item.report() | {"state": states[item.path], "review": merged[item.path]} for item in checked],
              "bodies": summaries, "coverage": checks.coverage(roster, sets, checked, states),
              "summary": {name: sum(state == name for state in states.values()) for name in ("accepted", "pending", "rejected", "simulated")}}
    report["result"] = result_of(report)
    # 全部產生之後才開始寫入，中途失敗時不會留下互相矛盾的報告。
    files = {"report.json": json.dumps(overlays_finite(report), ensure_ascii=False, indent=1) + "\n", "report.html": render(report, roster, {path.relative_to(output).as_posix() for path in (output / "images").rglob("*.jpg")})}
    if not simulated:
        own = output / "reviews.json"
        if (own.read_bytes() if own.is_file() else None) != stored:
            raise InvalidBatch("執行期間 reviews.json 被修改，沒有覆寫。請重新執行")
        files["reviews.json"] = json.dumps({"schema": 1, "items": merged}, ensure_ascii=False, indent=1) + "\n"
    for name, text in files.items():
        write(output / name, text)
    return report


def remove_rejected(folder: pathlib.Path, body: str, items: list[Item], states: dict[str, str], summary: dict) -> None:
    """量測或人工退件的表情都不留下覆蓋圖。整套沒有任何表情時，neutral 也不留。"""
    for item in items:
        if item.body == body and states[item.path] == "rejected":
            (folder / body / f"patch_{item.name}.webp").unlink(missing_ok=True)
    left = sorted(path.stem.removeprefix("patch_") for path in (folder / body).glob("patch_*.webp"))
    if left == [NEUTRAL]:
        shutil.rmtree(folder / body)
        left = []
    summary["patches"] = left


def write(path: pathlib.Path, text: str) -> None:
    """先寫暫存檔再改名，中斷時不會留下寫到一半的審核表。"""
    temporary = path.with_name(path.name + ".tmp")
    temporary.write_text(text, encoding="utf-8")
    temporary.replace(path)


def overlays_finite(report: dict) -> dict:
    return checks.align_expression.finite(report)


def result_of(report: dict) -> str:
    if report["summary"]["rejected"] or any(note["level"] == REJECT for note in report["notes"]):
        return "rejected"
    if report["simulated"]:
        return "simulated"
    return "pending" if report["summary"]["pending"] else "accepted"


# ---- 報告 ----

STYLE = """:root{color-scheme:light dark;--ok:#2e8b57;--look:#b8860b;--no:#c0392b;--line:#8885}
body{font:16px/1.6 system-ui,sans-serif;max-width:1180px;margin:auto;padding:16px}table{border-collapse:collapse;width:100%}
td,th{border:1px solid var(--line);padding:4px 8px;text-align:left;vertical-align:top}.wide{overflow-x:auto}
.pass,.accepted,.existing{color:var(--ok)}.review,.pending,.waiting{color:var(--look)}.reject,.rejected{color:var(--no);font-weight:700}.missing{opacity:.5}
.simulated-banner{background:#c0392b;color:#fff;padding:12px;font-weight:700}img{max-width:100%;height:auto}section{margin-top:32px}code{overflow-wrap:anywhere}"""


def render(report: dict, roster: dict, pictures: set[str]) -> str:
    """pictures 是實際存在的對照圖，相對於報告的路徑。"""
    text = html.escape
    names = {record["id"]: record["label"] for record in roster["characters"]}
    outfits = {record["id"]: record["label"] for record in roster["outfits"]}

    def tag(state: str) -> str:
        return f'<span class="{text(state)}">{text(LABELS.get(state, state))}</span>'

    lines = ["<!doctype html>", '<html lang="zh-Hant"><meta charset="utf-8"><meta name="viewport" content="width=device-width">',
             f"<title>美術交付驗收 {text(report['batch'])}</title><style>{STYLE}</style>"]
    if report["simulated"]:
        lines.append(f'<p class="simulated-banner">{text(SIMULATED)}</p>')
    count = report["summary"]
    lines += [f"<h1>美術交付驗收 {text(report['batch'])}</h1>", f"<p>整批結果：{tag(report['result'])}。核准 {count['accepted']}、待審核 {count['pending']}、退件 {count['rejected']}、模擬 {count['simulated']}。</p>",
              "<p>「符合」只代表量測，神情、長相與五官位置都必須由人確認。每一張都要逐項確認五官完整，寫在 <code>reviews.json</code>，工具不會代填。</p>"]
    if report["note"]:
        lines.append(f"<p>{text(str(report['note']))}</p>")
    if report["notes"]:
        lines += ["<h2>整批的問題</h2><ul>", *[f"<li class=\"{text(note['level'])}\">{text(note['message'])}</li>" for note in report["notes"]], "</ul>"]
    table = report["coverage"]
    lines += [f"<h2>缺圖</h2><p>{table['total']} 格中缺 {table['missing']} 格。</p>", '<div class="wide"><table><tr><th>服裝</th>', *[f"<th>{text(name)}</th>" for name in overlays.EXPRESSIONS], "</tr>"]
    for body, row in table["table"].items():
        character, outfit = body.split("/")
        lines.append(f"<tr><td>{text(names[character])}　{text(outfits[outfit])}</td>" + "".join(f"<td>{tag(state)}</td>" for state in row.values()) + "</tr>")
    lines.append("</table></div>")
    for body, summary in report["bodies"].items():
        character, outfit = body.split("/")
        lines.append(f"<section><h2>{text(names[character])}　{text(outfits[outfit])}（{text(body)}）</h2>")
        if summary["trial"]:
            lines.append(f"<p class=\"review\">{text(TRIAL)}</p>")
        lines.append(f"<p>已產生的覆蓋圖：{text('、'.join(summary['patches']) or '沒有')}</p>")
        for item in (item for item in report["items"] if item["body"] == body):
            lines.append(f"<h3>{text(item['name'])}：量測 {tag(item['decision'])}，人工 {text(item['review']['status'])}，結果 {tag(item['state'])}</h3>")
            picture = f"images/{body}/{item['name']}.jpg"
            if picture in pictures:
                caption = "全身，綠色為頭頂與鞋底的規定範圍" if item["name"] == REFERENCE else "普通、這個表情、深色背景、與普通的差異"
                lines.append(f'<figure><img loading="lazy" src="{text(picture)}" alt="{text(item["name"])}"><figcaption>{caption}</figcaption></figure>')
            if f"images/{body}/{item['name']}-features.jpg" in pictures:
                caption = "頭部放大 3 倍" if item["name"] == REFERENCE else f"五官放大 5 倍，左為普通、右為這個表情。由上至下：{'、'.join(checks.FEATURE_CHECKS.values())}"
                lines.append(f'<figure><img loading="lazy" src="{text(picture.removesuffix(".jpg"))}-features.jpg" alt="{text(item["name"])} 五官"><figcaption>{caption}</figcaption></figure>')
            if f"images/{body}/{item['name']}-side.jpg" in pictures:
                lines.append(f'<figure><img loading="lazy" src="{text(picture.removesuffix(".jpg"))}-side.jpg" alt="{text(item["name"])} 遠側"><figcaption>碰到輪廓的五官放大 6 倍：普通、這個表情、差異，先淺色再深色背景</figcaption></figure>')
            if item["confirm"]:
                answers = item["review"].get("checks", {})
                lines += ["<p>人工逐項確認：</p><ul>", *[f"<li>{text(label)}（<code>{text(name)}</code>）：{text(answers.get(name) or '尚未確認')}</li>" for name, label in item["confirm"].items()], "</ul>"]
            earlier = next((old for old in reversed(item["review"]["history"]) if old["sha256"] == item["sha256"] and old["status"] != "PENDING"), None)
            if item["state"] == "pending" and earlier:
                refused = "、".join(name for name, answer in earlier.get("checks", {}).items() if answer == "NG")
                lines.append(f"<p class=\"review\">這張圖先前由 {text(earlier['reviewer'])} 於 {text(earlier['date'])} {'核准' if earlier['status'] == 'APPROVED' else '退件'}過，之後換過圖或審核的依據，需要重新判定。"
                             f"{'不合格：' + text(refused) + '。' if refused else ''}{'意見：' + text(earlier['note']) if earlier['note'] else ''}</p>")
            lines += ["<ul>", *[f"<li class=\"{text(note['level'])}\">{text(note['message'])}</li>" for note in item["notes"]], "</ul>"]
            if item["review"]["note"]:
                lines.append(f"<p>審核意見：{text(str(item['review']['note']))}</p>")
        lines.append("</section>")
    return "\n".join(lines) + "\n"


class Parser(argparse.ArgumentParser):
    """參數錯誤的預設結束碼是 2，與退件相同，因此改為 3。"""

    def error(self, message: str) -> typing.NoReturn:
        self.print_usage(sys.stderr)
        self.exit(3, f"參數錯誤：{message}\n")


def main(arguments: list[str] | None = None) -> int:
    parser = Parser(description="檢查一整批美術交付")
    parser.add_argument("batch", type=pathlib.Path)
    parser.add_argument("--output", type=pathlib.Path, required=True)
    parser.add_argument("--reviews", type=pathlib.Path, help="人工審核表，預設為輸出目錄的 reviews.json")
    parser.add_argument("--archive", type=pathlib.Path, help="美術分支解出的目錄，驗收核准試作的藝人時需要")
    parser.add_argument("--sets", type=pathlib.Path, default=overlays.SETS)
    parser.add_argument("--manifest", type=pathlib.Path, default=SETS_MANIFEST)
    parser.add_argument("--roster", type=pathlib.Path, default=checks.ROSTER)
    options = parser.parse_args(arguments)
    # 主控台印不出中文時也不可中斷，否則結束碼會變成 1，看起來像待審核。
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            stream.reconfigure(errors="backslashreplace")
    try:
        report = run(options.batch, options.output, roster=checks.load_roster(options.roster), sets=overlays.load_sets(options.sets, options.manifest), reviews=options.reviews, archive=options.archive)
    except (InvalidBatch, overlays.InvalidSets) as error:
        print(f"無法檢查：{error}", file=sys.stderr)
        return 3
    except Exception:  # 中斷不可變成 Python 預設的 1，那代表待審核。
        traceback.print_exc()
        return 3
    if report["simulated"]:
        print(SIMULATED)
    for note in report["notes"]:
        print(f"{note['level']} {note['code']} {note['message']}")
    for item in report["items"]:
        reasons = "；".join(note["message"] for note in item["notes"] if note["level"] != "info")
        print(f"{item['path']} {LABELS[item['decision']]}，{LABELS[item['state']]}{'：' + reasons if reasons else ''}")
    print(f"缺圖 {report['coverage']['missing']}／{report['coverage']['total']}。整批結果：{LABELS[report['result']]}。報告：{options.output / 'report.html'}")
    return {"accepted": 0, "pending": 1, "simulated": 1, "rejected": 2}[report["result"]]


if __name__ == "__main__":
    sys.exit(main())
