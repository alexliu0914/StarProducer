#!/usr/bin/env python3
"""以 Godot 繪製四種方案，並以現行的畫面門檻量方案 D。ART-OPT-009，只供研究。

立繪是模擬的 growth3，畫面是桌面軟體繪圖，不是手機，也不代表正式素材合格。先執行 outfit_measure.py、outfit_study.py 與 outfit_transfer.py。
用法：python3 tools/art/experiments/outfit_render.py 美術分支解出的目錄 [--pictures | --measure]，各約一分半鐘，需要 Xvfb 與專案的 Godot
"""
from __future__ import annotations

import concurrent.futures
import dataclasses
import json
import pathlib
import re
import subprocess
import sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont

sys.path[:0] = [str(pathlib.Path(__file__).resolve().parent), str(pathlib.Path(__file__).resolve().parents[1])]
import delivery_checks as checks  # noqa: E402
import edge_acceptance as edge  # noqa: E402
import outfit_study as study  # noqa: E402
import outfit_transfer as transfer  # noqa: E402
import overlays  # noqa: E402
from compression import GODOT, LOSSLESS, LOSSY, godot  # noqa: E402

ROOT, WORK = study.ROOT, study.WORK
OUT = ROOT / "docs/images/art-opt-009"
FONT = ROOT / "assets/fonts/NotoSansTC-Regular.otf"
SCREENS = {"720": (1280, 720), "1080": (1920, 1080)}
APPROVED_VIEWS = edge.VIEWS
# default 的頭相對於 growth3 的距離，畫布比例。
DEFAULT = (134 / 1136, 3 / 1704)


def views(centre: tuple[float, float]) -> dict[str, tuple]:
    """畫面大小、立繪高度、定位點與對應到立繪的位置。半身以臉為準，頭移動之後定位點跟著移動，與遊戲的 CharacterView 相同。"""
    result = {}
    for name, screen in SCREENS.items():
        result[f"full{name}"] = (screen, screen[1] * 470 / 720, (0.615, 0.825), overlays.FOOT)
        result[f"bust{name}"] = (screen, screen[1] * 1620.6 / 720, (0.6137, 0.4391), (centre[0], centre[1] - 0.0065))
        result[f"face{name}"] = (screen, screen[1] * 0.6 / 0.0833, (0.5, 0.5), centre)
        # default 的頭在不同的位置，定位點跟著不同，臉才會在畫面的同一個地方。
        for view in ("bust", "face"):
            size, height, anchor, pivot = result[f"{view}{name}"]
            result[f"{view}{name}-default"] = (size, height, anchor, (pivot[0] + DEFAULT[0], pivot[1] + DEFAULT[1]))
    return result


def script(found: dict[str, tuple], folder: pathlib.Path) -> None:
    path = folder / "render.gd"
    text, start = path.read_text(encoding="utf-8"), "const VIEWS: Dictionary[String, Array] = {\n"
    kept = "\n".join(line for line in text.split("\n") if not any(line.startswith(f'\t"{name}":') for name in found))
    if kept.count(start) != 1:
        raise SystemExit("render.gd 的 VIEWS 改變了")
    lines = "".join(f'\t"{name}": [Vector2({screen[0]}, {screen[1]}), {height}, Vector2({anchor[0]}, {anchor[1]}), Vector2({pivot[0]}, {pivot[1]})],\n' for name, (screen, height, anchor, pivot) in found.items())
    path.write_text(kept.replace(start, start + lines), encoding="utf-8")


def draw(folder: pathlib.Path, jobs: list[dict], output: pathlib.Path) -> None:
    (folder / "jobs.json").write_text(json.dumps(jobs), encoding="utf-8")
    godot(folder, "--import")
    output.mkdir(exist_ok=True)
    run = subprocess.run(["xvfb-run", "-a", "-s", "-screen 0 640x480x24", str(GODOT), "--path", str(folder), "--audio-driver", "Dummy", "--rendering-driver", "opengl3", "--script", "res://render.gd", "--", str(output)],
                         capture_output=True, text=True, timeout=600, check=False)
    if not (output / "layout.json").exists() or re.search(r"^(SCRIPT |USER )?ERROR:", run.stdout + run.stderr, re.M):
        raise SystemExit(run.stdout[-2000:] + run.stderr[-2000:])


def simulated(archive: pathlib.Path) -> tuple[checks.Prepared, np.ndarray, checks.Prepared]:
    old, approved = study.pictures("yuan", archive)
    return old, approved, checks.Prepared.load(dataclasses.replace(study.json_body(old), reference=WORK / "growth3-simulated.png"))


# ---- 給人看的畫面 ----

def variants(archive: pathlib.Path) -> tuple[dict[str, tuple[str, str, np.ndarray, list[int]]], dict[str, np.ndarray], tuple[float, float]]:
    """名稱: (說明, 立繪, 覆蓋圖, 覆蓋範圍)。"""
    old, approved, new = simulated(archive)
    good, area = study.expected(old, approved, new), list(new.body.patch)
    cases = study.faults(old, approved, new)
    shift = study.offset_between(old, new)
    def patch(full: np.ndarray) -> np.ndarray:
        return overlays.build_patch(new.canvas, full, area, new.face)
    shared = overlays.build_patch(old.canvas, approved, list(old.body.patch), old.face)
    sheet = overlays.to_canvas(Image.open(WORK / "growth3-sheet.png"), list(new.body.foot))
    # 方案 C：造型稿上重畫過的頭，換上轉移過去的五官。
    made = np.asarray(Image.open(WORK / "transfer-sheet.png").convert("RGB"))
    made = made[:, made.shape[1] // 2:]
    moved = sheet.copy()
    dx, dy = new.body.offset
    left, top = transfer.NEAR[0] + study.SHIFT[0] + dx, dy
    region = np.zeros(sheet.shape[:2], bool)
    region[top:top + made.shape[0], left:left + made.shape[1]] = True
    placed = np.zeros_like(sheet)
    placed[top:top + made.shape[0], left:left + made.shape[1], :3] = made
    inside = region & new.face
    moved[inside, :3] = placed[inside, :3]
    figures = {"growth3": new.canvas, "sheet": sheet, "default": old.canvas}
    found = {"default-neutral": ("default 普通", "default", overlays.build_patch(old.canvas, old.canvas, list(old.body.patch), old.face), list(old.body.patch)), "default-determined": ("default 堅定（核准）", "default", shared, list(old.body.patch)),
             "neutral": ("D 普通", "growth3", patch(new.canvas), area), "D": ("D 固定頭部", "growth3", patch(good), area),
             "B": ("B 直接共用檔案", "growth3", shared, [old.body.patch[0] + shift[0], old.body.patch[1] + shift[1], 192, 192]),
             "C-neutral": ("C 造型稿的頭，普通", "sheet", overlays.build_patch(sheet, sheet, area, new.face), area), "C": ("C 局部轉移", "sheet", overlays.build_patch(sheet, moved, area, new.face), area)}
    for name, label in (("右 1", "D 水平偏 1"), ("下 1", "D 垂直偏 1")):
        found[f"D-{name[0]}"] = (label, "growth3", patch(cases[f"整張臉偏移：{name}"][1]), area)
    for name, label in (("眉毛截斷：右眉外側三分之一", "眉毛截斷"), ("眼睛錯位：右眼右移 2", "眼睛錯位 2"), ("雙重嘴角：保留普通的右嘴角", "雙重嘴角"), ("膚色不一致：額頭亮 10 階，往下漸弱", "額頭亮 10 階"), ("瀏海遮擋：新造型多一束瀏海", "瀏海被切斷"), ("邊緣殘影：與普通混合 30%", "殘影")):
        base, delivered, _ = cases[name]
        if "瀏海" in name:
            figures["strand"] = base.canvas
        found[label] = (label, "strand" if "瀏海" in name else "growth3", overlays.build_patch(base.canvas, delivered, area, new.face), area)
    columns, rows = [x for x, _ in new.body.face], [y for _, y in new.body.face]
    return found, figures, ((min(columns) + max(columns)) / 2 / overlays.CANVAS[0], (min(rows) + max(rows)) / 2 / overlays.CANVAS[1])


def pictures(archive: pathlib.Path) -> None:
    edge.WORK = WORK
    found, figures, centre = variants(archive)
    import shutil
    shutil.rmtree(WORK / "pictures", ignore_errors=True)
    project = edge.Project("pictures")
    shown = views(centre)
    script(shown, project.folder)
    for name, pixels in figures.items():
        project.save(name, pixels, LOSSY)
    names = {key: f"patch_{index}" for index, key in enumerate(found)}
    for key, (_, _, patch, _) in found.items():
        project.save(names[key], patch, LOSSLESS, fix_border=False)
    for scene in ("riverside", "theatre"):
        project.save(scene, np.asarray(Image.open(ROOT / f"assets/art/backgrounds/{scene}.webp").convert("RGB")), LOSSLESS)
    project.encoder(4, 50.0)
    jobs, whole = [], [0, 0, *overlays.CANVAS]

    def job(key: str, view: str, background: str) -> None:
        name = f"{view}-{background}-{key}"
        if found[key][1] == "default" and not view.startswith("full"):
            view += "-default"
        screen, height, anchor, pivot = shown[view]
        ratio = height / overlays.CANVAS[1]
        # 整個畫面換算成立繪座標。
        window = [(pivot[0] * overlays.CANVAS[0] - anchor[0] * screen[0] / ratio), (pivot[1] * overlays.CANVAS[1] - anchor[1] * screen[1] / ratio), screen[0] / ratio, screen[1] / ratio]
        jobs.append({"name": name, "figure": f"res://{found[key][1]}.webp", "patch": f"res://{names[key]}.webp", "area": found[key][3], "window": window, "region": whole, "view": view, "background": background, "opacity": 1.0, "draw": "once", "tint": (1, 1, 1)})

    for key in found:
        job(key, "face720", "theatre")
        job(key, "bust720", "theatre")
    for view in ("full720", "full1080", "bust720", "bust1080", "face1080"):
        for background in ("white", "black", "riverside", "theatre"):
            for key in ("neutral", "D", "D-右", "D-下", "default-determined"):
                if not (view == "bust720" and background == "theatre"):
                    job(key, view, background)
    draw(project.folder, jobs, WORK / "pictures/renders")
    sheets(found)


def screenshot(name: str) -> Image.Image:
    image = Image.open(WORK / "pictures/renders" / f"{name}.png").convert("RGB")
    return image.crop((16, 16, image.width - 16, image.height - 16))


def label(image: Image.Image, text: str, size: int = 22) -> Image.Image:
    ImageDraw.Draw(image).text((8, 4), text, fill="white", font=ImageFont.truetype(str(FONT), size), stroke_width=3, stroke_fill="black")
    return image


def board(cells: list[Image.Image], columns: int, path: str, quality: int = 88) -> None:
    width, height = cells[0].size
    sheet = Image.new("RGB", (columns * (width + 6) - 6, -(-len(cells) // columns) * (height + 6) - 6 + 30), "#10131f")
    for index, cell in enumerate(cells):
        sheet.paste(cell, (index % columns * (width + 6), index // columns * (height + 6)))
    ImageDraw.Draw(sheet).text((8, sheet.height - 27), "SIMULATED 研究用：身體是放大的造型稿，不是正式立繪。桌面模擬，不是手機畫面", fill="#ffcc66", font=ImageFont.truetype(str(FONT), 18))
    sheet.save(OUT / path, quality=quality, method=6)


def around_face(name: str, view: str, size: int) -> Image.Image:
    """以臉為中心裁切，實際像素。全身畫面的頭在定位點左上方，由立繪的位置換算。"""
    image = screenshot(name)
    screen, height, anchor, pivot = CENTRES[view]
    x, y = anchor[0] * screen[0] + (FACE[0] - pivot[0]) * height * overlays.CANVAS[0] / overlays.CANVAS[1], anchor[1] * screen[1] + (FACE[1] - pivot[1]) * height
    return image.crop((round(x - size / 2), round(y - size / 2), round(x + size / 2), round(y + size / 2)))


CENTRES: dict[str, tuple] = {}
FACE: list[float] = [0.0, 0.0]


def sheets(found: dict) -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    record = json.loads((WORK / "growth3-body.json").read_text(encoding="utf-8"))
    columns, rows = [x for x, _ in record["face"]], [y for _, y in record["face"]]
    FACE[:] = (min(columns) + max(columns)) / 2 / overlays.CANVAS[0], (min(rows) + max(rows)) / 2 / overlays.CANVAS[1]
    CENTRES.update(views(tuple(FACE)))
    small = lambda image, size=(480, 270): image.resize(size, Image.LANCZOS)
    # 四種方案：臉部放大與半身。
    plans = ["default-determined", "B", "C", "D"]
    board([label(screenshot(f"face720-theatre-{key}").crop((370, 0, 910, 720)).resize((405, 540), Image.LANCZOS), found[key][0]) for key in plans]
          + [label(screenshot(f"bust720-theatre-{key}").crop((516, 0, 1056, 720)).resize((405, 540), Image.LANCZOS), "半身 1280×720") for key in plans], 4, "schemes.webp")
    # 全身與半身，兩種解析度、四種背景。
    board([label(small(screenshot(f"{view}-{background}-{key}")), f"{title} {name}") for view, title in (("full720", "全身 1280×720"), ("full1080", "全身 1920×1080"), ("bust720", "半身 1280×720"), ("bust1080", "半身 1920×1080"))
           for background, key, name in (("white", "neutral", "普通"), ("white", "D", "堅定"), ("riverside", "neutral", "普通"), ("riverside", "D", "堅定"))], 4, "screens.webp")
    # 正常與偏移 1 像素。上排放大，下排為差異。
    cells = []
    for view, title, size in (("face720", "臉部放大 720p", 430), ("bust720", "對話 720p", 200), ("bust1080", "對話 1080p", 300), ("full720", "全身 720p", 58), ("full1080", "全身 1080p", 86)):
        pieces = [around_face(f"{view}-theatre-{key}", view, size) for key in ("D", "D-右", "D-下")]
        cells += [label(piece.resize((360, 360), Image.NEAREST if size < 360 else Image.LANCZOS), f"{title} {name}", 20) for piece, name in zip(pieces, ("正常", "水平偏 1", "垂直偏 1"))]
        for piece in pieces[1:]:
            gap = np.abs(np.asarray(piece).astype(int) - np.asarray(pieces[0])).max(axis=-1)
            cells.append(label(Image.fromarray((gap * 3).clip(0, 255).astype(np.uint8)).convert("RGB").resize((360, 360), Image.NEAREST), f"差異 ×3，最多 {gap.max()} 階", 20))
    board(cells, 5, "shift.webp")
    # 各種背景的對話尺寸。
    board([label(around_face(f"bust720-{background}-{key}", "bust720", 260).resize((390, 390), Image.LANCZOS), f"{name} {title}", 20) for background, name in (("white", "白"), ("black", "黑"), ("riverside", "河岸"), ("theatre", "劇場")) for key, title in (("neutral", "普通"), ("D", "正常"), ("D-右", "水平偏 1"), ("D-下", "垂直偏 1"))], 4, "backgrounds.webp")
    faults = ["D", "眉毛截斷", "眼睛錯位 2", "雙重嘴角", "額頭亮 10 階", "瀏海被切斷", "殘影", "D-右"]
    board([label(screenshot(f"face720-theatre-{key}").crop((370, 90, 910, 630)).resize((430, 430), Image.LANCZOS), found[key][0] if key != "D" else "正確", 24) for key in faults], 4, "faults.webp")


# ---- 以現行的畫面門檻量方案 D ----

def configure(archive: pathlib.Path) -> None:
    edge.WORK = WORK / "edge"
    edge.FACES = dict.fromkeys(("determined", "surprised", "happy"))
    old, approved, new = simulated(archive)
    shift = study.offset_between(old, new)
    original, load = edge.Project, edge.load

    class Project(original):
        def __init__(self, character: str) -> None:
            super().__init__(character)
            path = self.folder / "render.gd"
            text = path.read_text(encoding="utf-8")
            if text.count("Vector2(0.5478, 0.1462)") != 2:
                raise SystemExit("render.gd 的半身定位改變了")
            path.write_text(text.replace("Vector2(0.5478, 0.1462)", f"Vector2({0.5478 + shift[0] / 1136}, {0.1462 + shift[1] / 1704})"), encoding="utf-8")

    def person(character: str, _: pathlib.Path) -> dict:
        found = load.__wrapped__(character, archive) if hasattr(load, "__wrapped__") else load(character, archive)
        move = lambda box: (box[0] + shift[0], box[1] + shift[1], box[2], box[3])
        return found | {"base": new.canvas, "area": list(new.body.patch), "points": [list(point) for point in new.body.face], "features": {key: move(value) for key, value in found["features"].items()},
                        "boxes": {key: (a + shift[0], b + shift[1], c + shift[0], d + shift[1]) for key, (a, b, c, d) in found["boxes"].items()}}

    edge.Project, edge.load = Project, person
    edge.simulate = lambda _, name: study.expected(old, approved, new)


def score(task: tuple[str, str, str, pathlib.Path]) -> tuple[str, dict]:
    configure(task[3])
    return edge.score(task[:3])


def measured(archive: pathlib.Path) -> dict:
    configure(archive)
    edge.WORK.mkdir(parents=True, exist_ok=True)
    edge.render("yuan", archive)
    with concurrent.futures.ProcessPoolExecutor(4) as pool:
        display = dict(pool.map(score, [("yuan", quality, view, archive) for quality in edge.qualities("yuan") for view in APPROVED_VIEWS]))
    result = {}
    for key, value in display.items():
        keep = lambda rows: [row for name, row in rows.items() if name in ("neutral", "determined")]
        places = {where: found for where, found in edge.expand(value["anomalies"]).items() if where.split("|")[4] in ("neutral", "determined")}
        result[key] = {"recomposition": max(row["B"] for row in keep(value["new"])), "switch": max(row[name] for rows in ("new", "imported_new") for row in keep(value[rows]) for name in ("switch", "switch_edge")),
                       "jump": max(row["jump"] for rows in ("new", "imported_new") for row in keep(value[rows])), "offset": max(row["offset"] for rows in ("new", "imported_new") for row in keep(value[rows])),
                       "over_limit": len(places), "added_by_overlay": len([where for where in edge.expand(value["grown"]) if where in places]), "largest": max(places.values(), key=abs, default=0.0)}
    (WORK / "display.json").write_text(json.dumps(result, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    for key, row in result.items():
        print(key, row)
    return result


def main() -> int:
    archive = pathlib.Path(sys.argv[1]).resolve()
    if "--measure" not in sys.argv:
        pictures(archive)
    if "--pictures" not in sys.argv:
        measured(archive)
    return 0


if __name__ == "__main__":
    sys.exit(main())
