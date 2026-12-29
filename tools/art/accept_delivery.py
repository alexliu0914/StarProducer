#!/usr/bin/env python3
"""檢查一整批美術交付，輸出 report.html、report.json、覆蓋圖與人工審核表。需要 Pillow 與 numpy。

只讀取交付檔案，結果一律寫到另外的目錄，不修改原圖，也不寫入 assets/。規格見 docs/CHARACTER_DELIVERY.md，用法見 docs/DELIVERY_ACCEPTANCE.md。
量測通過不代表核准。每一張都必須由人在 reviews.json 填寫 APPROVED，而且審核綁定檔案的校驗碼，換圖後要重新審核。
結束碼：0 全部核准，1 有待人工審核或暫時無法檢查的圖，2 有退件，3 無法執行。
用法：python3 tools/art/accept_delivery.py 批次目錄 --output build/art/delivery/批次名稱 [--reviews 審核表.json]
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
import overlays
from delivery_checks import NEUTRAL, PASS, REFERENCE, REJECT, REVIEW, WAITING, InvalidBatch, Item, Note, Prepared

STATUSES = ("PENDING", "APPROVED", "REJECTED")
LABELS = {PASS: "符合", REVIEW: "需人工確認", REJECT: "退件", WAITING: "無法檢查", "existing": "已登記", "missing": "缺圖",
          "accepted": "核准", "pending": "待審核", "rejected": "退件", "simulated": "模擬"}
SIMULATED = "SIMULATED 模擬素材，不是正式美術。只用來測試工具，任何結果都不能算核准。"
SETS_MANIFEST = overlays.MANIFEST


# 模擬素材的覆蓋圖放在名稱不同的目錄，離開輸出目錄後仍看得出不是正式美術。
OVERLAYS = {False: "overlays", True: "overlays-SIMULATED"}
MARKER = ".art-delivery-output"
OWNED = (MARKER, "images", *OVERLAYS.values(), "report.json", "report.html", "reviews.json")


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


def _is_ours(output: pathlib.Path) -> bool:
    """標記在開始時就寫入，因此中斷過的目錄也能重跑。"""
    return (output / MARKER).is_file()


def read_information(batch: pathlib.Path) -> dict:
    """delivery.json 可以省略。simulated 只能是布林值，避免打錯字讓模擬素材被當成正式美術。"""
    path = batch / "delivery.json"
    if not path.exists():
        return {"simulated": False}
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
    except (OSError, UnicodeDecodeError, json.JSONDecodeError) as error:
        raise InvalidBatch(f"delivery.json 無法讀取：{error}") from error
    if not isinstance(data, dict) or set(data) - {"simulated", "note"} or type(data.get("simulated")) is not bool:
        raise InvalidBatch("delivery.json 只能有 simulated（true 或 false）與 note")
    return data


# ---- 人工審核 ----

def load_reviews(path: pathlib.Path) -> dict[str, dict]:
    try:
        data = json.loads(path.read_text(encoding="utf-8"))
        records = data["items"]
        if data["schema"] != 1 or not isinstance(records, dict):
            raise KeyError("schema")
    except (OSError, UnicodeDecodeError, json.JSONDecodeError, KeyError, TypeError) as error:
        raise InvalidBatch(f"審核表無法讀取：{error}") from error
    for name, record in records.items():
        if not isinstance(record, dict) or record.get("status") not in STATUSES:
            raise InvalidBatch(f"{name} 的 status 必須是 {'、'.join(STATUSES)}")
        if not all(isinstance(record.setdefault(key, ""), str) for key in ("sha256", "context", "reviewer", "date", "note")) or not isinstance(record.setdefault("history", []), list):
            raise InvalidBatch(f"{name} 的欄位必須是文字，history 必須是清單")
        if record["status"] != "PENDING" and not (record.get("reviewer") and record.get("date")):
            raise InvalidBatch(f"{name} 已審核，必須填寫 reviewer 與 date")
    return records


def merge_reviews(items: list[Item], previous: dict[str, dict]) -> dict[str, dict]:
    """審核綁定圖片與依據的立繪。任何一個改變就回到待審核。

    人填寫過的紀錄都留在 history，不會遺失。換回先前審核過的同一張圖時恢復當時的結果。沒有交付的紀錄原樣保留。
    """
    merged = {name: record for name, record in previous.items() if name not in {item.path for item in items}}
    for item in items:
        old = previous.get(item.path)
        history = list(old["history"]) if old else []
        if old and (old["sha256"], old["context"]) == (item.sha256, item.context):
            merged[item.path] = old
            continue
        if old and _touched(old):
            history.append({name: value for name, value in old.items() if name != "history"})
        same = next((record for record in reversed(history) if (record["sha256"], record["context"]) == (item.sha256, item.context)), None)
        merged[item.path] = {**(same or {"sha256": item.sha256, "context": item.context, "status": "PENDING", "reviewer": "", "date": "", "note": ""}), "history": history}
    return dict(sorted(merged.items()))


def _touched(record: dict) -> bool:
    """有人填寫過，包含還沒決定但已留下意見的紀錄。"""
    return record["status"] != "PENDING" or any(record[key] for key in ("reviewer", "date", "note"))


def _written(record: dict | None) -> list[dict]:
    """一筆紀錄中由人填寫的全部內容，包含歷史。"""
    return [] if record is None else [{key: value for key, value in one.items() if key != "history"} for one in [record, *record["history"]] if _touched(one)]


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
    """量測退件的圖不能靠人工核准通過，必須重畫或修正規格。"""
    if item.decision == REJECT or review["status"] == "REJECTED":
        return "rejected"
    if simulated:
        return "simulated"
    return "accepted" if review["status"] == "APPROVED" and item.decision in (PASS, REVIEW) else "pending"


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


def save(image: Image.Image, path: pathlib.Path, simulated: bool) -> None:
    if simulated:
        draw = ImageDraw.Draw(image)
        draw.rectangle((0, 0, 86, 15), fill=(200, 30, 30))
        draw.text((4, 2), "SIMULATED", fill=(255, 255, 255))
    path.parent.mkdir(parents=True, exist_ok=True)
    image.save(path, quality=90)


def process_body(name: str, items: list[Item], batch: pathlib.Path, output: pathlib.Path, body: checks.Body | None, exceptions: dict[str, str], simulated: bool) -> tuple[list[Item], dict]:
    """檢查一套服裝的全部圖片，並產生覆蓋圖。每一套互不影響，因此可以平行執行。"""
    summary = {"registered": body is not None, "patches": [], "problems": []}
    pictures = output / "images" / name
    prepared, faces, delivered = None, {}, {}
    context = body.context() if body else ""
    registered = hashlib.sha256(body.reference.read_bytes()).hexdigest() if body else ""
    replaced = next((item for item in items if body and item.name == REFERENCE and item.sha256 != registered), None)
    for item in items:
        pixels = checks.read_png(batch / item.path, item)
        if pixels is not None and item.sha256 != registered:
            item.values["picture"] = checks.picture_digest(pixels)
        if item.name == REFERENCE:
            # 登記的就是這一張時，核准維持有效。登記了另一張，核准就要重新確認。
            item.context = context if item is replaced else ""
            if pixels is not None:
                picture = item.values
                checks.check_base(item, pixels, exceptions)
                item.values |= picture
                picture_base(pixels, pictures / "reference.jpg", simulated)
            if item is replaced:
                item.add(REVIEW, "base-replaced", "這套服裝已登記另一張基礎立繪。更換後全部表情都要重做")
            continue
        item.context = context
        if body is None:
            item.add(WAITING, "not-registered", "這套服裝還沒有登記定位與臉部輪廓，無法檢查表情")
        elif replaced:
            item.add(WAITING, "base-replaced", "同一批交付了另一張基礎立繪。新的立繪登記之後才能檢查表情")
        elif pixels is not None and item.decision != REJECT:
            prepared = prepared or Prepared.load(body)
            full = checks.check_expression(item, pixels, prepared)
            if full is not None:
                faces[item.name], delivered[item.name] = full, item
                picture_face(prepared, full, pictures / f"{item.name}.jpg", simulated)
    if faces:
        checks.check_different_faces(delivered, faces, prepared)
        area, folder, patches = list(body.patch), output / OVERLAYS[simulated] / name, {}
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
                if error["outside"] or error["alpha"] or max(error[factor] for factor in ("1", "2", "4")) > checks.RECOMPOSITION:
                    delivered[expression].add(REJECT, "recomposition", f"重組後與完整的表情圖不同：{error}")
        summary["problems"] = [problem.message for problem in overlays.check_delivered(prepared.canvas, patches, area, prepared.face)]
    return items, summary


def run(batch: pathlib.Path, output: pathlib.Path, *, roster: dict | None = None, sets: dict | None = None, reviews: pathlib.Path | None = None, workers: int | None = None) -> dict:
    batch, output = batch.absolute(), safe_output(output, batch)
    roster, sets, information = roster or checks.load_roster(), sets or overlays.load_sets(), read_information(batch)
    items, notes = checks.collect(batch, roster)
    previous, stored = read_reviews(output, reviews)
    bodies, simulated = checks.registered_bodies(sets), information["simulated"]
    output.mkdir(parents=True, exist_ok=True)
    (output / MARKER).touch()
    for name in ("images", *OVERLAYS.values()):
        if (output / name).exists():
            shutil.rmtree(output / name)
    groups: dict[str, list[Item]] = {}
    for item in items:
        groups.setdefault(item.body, []).append(item)
    exceptions = {name: {entry["code"]: entry["reason"] for entry in roster["exceptions"] if entry["body"] == name} for name in groups}
    tasks = [(name, group, batch, output, bodies.get(checks.body_id(name)), exceptions[name], simulated) for name, group in groups.items()]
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
    checks.check_same_pictures(checked, checks.approved_pictures())
    merged = merge_reviews(checked, previous)
    states = {item.path: final_state(item, merged[item.path], simulated) for item in checked}
    remove_rejected(output / OVERLAYS[simulated], checked, states, summaries)
    report = {"schema": 1, "report": "delivery", "batch": batch.name, "simulated": simulated, "note": information.get("note", ""),
              "notes": [vars(note) for note in notes], "items": [item.report() | {"state": states[item.path], "review": merged[item.path]} for item in checked],
              "bodies": summaries, "coverage": checks.coverage(roster, sets, checked, states), "exceptions": roster["exceptions"],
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


def remove_rejected(folder: pathlib.Path, items: list[Item], states: dict[str, str], summaries: dict[str, dict]) -> None:
    """量測或人工退件的表情都不留下覆蓋圖。整套沒有任何表情時，neutral 也不留。"""
    for item in items:
        if states[item.path] == "rejected":
            (folder / item.body / f"patch_{item.name}.webp").unlink(missing_ok=True)
    for body, summary in summaries.items():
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
              "<p>「符合」只代表量測，神情、長相與五官位置都必須由人確認。人工審核寫在 <code>reviews.json</code>。</p>"]
    if report["note"]:
        lines.append(f"<p>{text(str(report['note']))}</p>")
    if report["notes"]:
        lines += ["<h2>整批的問題</h2><ul>", *[f"<li class=\"{text(note['level'])}\">{text(note['message'])}</li>" for note in report["notes"]], "</ul>"]
    if report["exceptions"]:
        lines += ["<h2>已登記的定位例外</h2><ul>", *[f"<li>{text(item['body'])}：{text(item['code'])}，{text(item['reason'])}</li>" for item in report["exceptions"]], "</ul>"]
    table = report["coverage"]
    lines += [f"<h2>缺圖</h2><p>{table['total']} 格中缺 {table['missing']} 格。</p>", '<div class="wide"><table><tr><th>服裝</th>', *[f"<th>{text(name)}</th>" for name in overlays.EXPRESSIONS], "</tr>"]
    for body, row in table["table"].items():
        character, outfit = body.split("/")
        lines.append(f"<tr><td>{text(names[character])}　{text(outfits[outfit])}</td>" + "".join(f"<td>{tag(state)}</td>" for state in row.values()) + "</tr>")
    lines.append("</table></div>")
    for body, summary in report["bodies"].items():
        character, outfit = body.split("/")
        lines.append(f"<section><h2>{text(names[character])}　{text(outfits[outfit])}（{text(body)}）</h2>")
        lines.append(f"<p>已產生的覆蓋圖：{text('、'.join(summary['patches']) or '沒有')}</p>")
        for item in (item for item in report["items"] if item["body"] == body):
            lines.append(f"<h3>{text(item['name'])}：量測 {tag(item['decision'])}，人工 {text(item['review']['status'])}，結果 {tag(item['state'])}</h3>")
            picture = f"images/{body}/{item['name']}.jpg"
            if picture in pictures:
                caption = "全身，綠色為頭頂與鞋底的規定範圍" if item["name"] == REFERENCE else "普通、這個表情、深色背景、與普通的差異"
                lines.append(f'<figure><img loading="lazy" src="{text(picture)}" alt="{text(item["name"])}"><figcaption>{caption}</figcaption></figure>')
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
    parser.add_argument("--sets", type=pathlib.Path, default=overlays.SETS)
    parser.add_argument("--manifest", type=pathlib.Path, default=SETS_MANIFEST)
    parser.add_argument("--roster", type=pathlib.Path, default=checks.ROSTER)
    options = parser.parse_args(arguments)
    # 主控台印不出中文時也不可中斷，否則結束碼會變成 1，看起來像待審核。
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            stream.reconfigure(errors="backslashreplace")
    try:
        report = run(options.batch, options.output, roster=checks.load_roster(options.roster), sets=overlays.load_sets(options.sets, options.manifest), reviews=options.reviews)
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
