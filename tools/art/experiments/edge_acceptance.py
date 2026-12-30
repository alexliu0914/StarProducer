#!/usr/bin/env python3
"""正式覆蓋圖的畫面驗收：以 Godot 實際繪製，並與 ART-OPT-003 的舊遮罩比較。ART-OPT-006。

無損立繪的正確答案直接由完整的表情圖匯入；有損立繪的由新遮罩合成，只能確認重組，不能評斷舊遮罩。
立繪是核准的真實素材；表情由立繪以位移產生，**只是模擬圖，不是美術**。neutral 的結果屬於真實素材，其餘是模擬。
門檻全部沿用 overlay_acceptance.py 的 DISPLAY_LIMITS 與 overlays.py 的 LIMITS。每位藝人使用 art_budget.json 核准的匯入品質。
有損立繪的既有異常逐藝人、尺寸、色版、位置與品質記錄在 noise_baseline.json。沒有記錄或超過記錄就失敗，驗收不會修改這個檔案。
唐心妍 V4 與周以辰 V1 不在 main，要先由美術分支解出，檔案必須與 base_proposals.json 的校驗碼相同：
    git archive origin/art/source-archive art/source/characters | tar -x -C 目錄
用法：python3 tools/art/experiments/edge_acceptance.py 目錄 [--score] [--propose 檔案]，需要 Pillow、numpy、Xvfb 與專案的 Godot，約六分鐘
--propose 把這次量到的異常寫到指定的檔案供人審查，不能指定正式的基準檔。
"""
from __future__ import annotations

import concurrent.futures
import hashlib
import json
import pathlib
import pickle
import re
import shutil
import subprocess
import sys

import numpy as np
from PIL import Image, ImageFilter

sys.path[:0] = [str(pathlib.Path(__file__).resolve().parent), str(pathlib.Path(__file__).resolve().parents[1])]
import legacy_overlay  # noqa: E402
import overlay_acceptance as study  # noqa: E402
import overlays  # noqa: E402
from check_art_budget import QUALITY, expected_import, load_budget  # noqa: E402
from compare_image_quality import finite  # noqa: E402
from compression import GODOT, LOSSLESS, LOSSY, ROOT, godot  # noqa: E402
from compression_sheets import HEAT_GAIN, INK, TILE, heat, sheet  # noqa: E402
from layering import CHARACTERS, warp  # noqa: E402
from overlay_acceptance import BACKGROUNDS, DIM, DISPLAY_LIMITS, FACES, REGION  # noqa: E402

WORK = ROOT / "build/art/edge"
OUT = ROOT / "docs/images/art-opt-006"
# 比較圖只供檢視。內容與 docs/images/art-opt-005 相同，不重複提交。
PICTURES = WORK / "pictures"
# ART-OPT-005 的原型產生的覆蓋圖。正式工具必須產生相同的像素，這個檔案不會更新。
PROTOTYPE = OUT / "prototype-patches.json"
# 核准的既有異常。只由人修改，驗收只讀取。
BASELINE = ROOT / "tools/art/noise_baseline.json"
LABELS = {"neutral": "普通", "smile": "微笑", "happy": "開心", "confident": "自信", "determined": "堅定", "tired": "疲憊", "disappointed": "失落", "troubled": "為難", "surprised": "驚訝"}
PROPOSALS = ROOT / "tools/art/base_proposals.json"
NAMES = {"tang": "唐心妍", "mu": "江沐禾", "yuan": "許知遠", "zhou": "周以辰"}
VIEWS = ("small", "full720", "full1440", "bust720", "bust1440")
FADES = (25, 50, 75)
# 反例與必須抓到它的項目。side 表示只有臉部輪廓碰到人物輪廓時才成立，也就是側臉。
CAUGHT_BY = {"shifted-1px": "B", "off-grid": "B", "transparent-black": "B", "silhouette-cut": "B", "own-alpha": "B", "hard-drift-6": "inner_jump", "feather-drift-3": "inner_offset",
             "chroma-hard": "inner_channel_jump", "chroma-feather": "inner_channel_offset", "face-drift-3": "switch", "fringe-white": "edge", "fringe-black": "edge", "fringe-magenta": "edge", "old-mask": "edge"}
SIDE = ("fringe-white", "fringe-black", "fringe-magenta", "old-mask")
# 邊界的跳動與偏移：平均與逐色版。沒有 inner 的是 ART-OPT-003 核准的量法，原封不動；inner 是跟著新的羽化帶內移 6 像素再量一次。
EDGES = {"jump": "edge_jump", "offset": "edge_offset", "channel_jump": "edge_jump", "channel_offset": "edge_offset"}
# 內側的量測與現行遮罩相同時，視為立繪的壓縮雜訊。兩張畫面各自四捨五入，平均後最多差這麼多。
SAME = 0.05
LIMIT_OF = {f"inner_{name}": limit for name, limit in EDGES.items()} | {"switch": "switch"}


# 邊界量測的四個方向，依 edge_segments 旋轉的次序，以及色版。
SIDES, CHANNELS = ("左", "上", "右", "下"), {"平均": slice(None), "紅": slice(0, 1), "綠": slice(1, 2), "藍": slice(2, 3)}


def quality_of(character: str) -> int:
    """核准的匯入品質，單位為 0.01。"""
    budget = load_budget()
    kind = next(kind for kind in budget["kinds"] if kind["id"] == "character_body")
    return round(expected_import(f"assets/art/characters/{character}/default/body.webp", kind, budget)[QUALITY] * 100)


def default_quality() -> int:
    return round(next(kind for kind in load_budget()["kinds"] if kind["id"] == "character_body")["import"][QUALITY] * 100)


def check_quality_source(character: str, sha256: str) -> None:
    """個別品質只屬於量測時的那一張立繪。換了立繪就要重新量測與核准。"""
    name = f"assets/art/characters/{character}/default/body"
    record = next((record for record in load_budget()["body_quality"] if record["path"] == name), None)
    if record and record["sha256"] != sha256:
        raise SystemExit(f"{character} 的立繪與 body_quality 記錄的不同，必須以 body_quality.py 重新量測")


def qualities(character: str) -> tuple[str, str]:
    return "lossless", f"q{quality_of(character)}"


def load_baseline(path: pathlib.Path = BASELINE) -> dict[str, dict[str, float]]:
    """展開成每一張畫面、每一個位置各自的數值，不同表情也不共用。

    noise 是立繪壓縮原有的雜訊，舊遮罩在同一個位置同樣大。added 是新方案增加的，附有舊遮罩的數值。兩者分開核准，不可混在一起。
    """
    data = json.loads(path.read_text(encoding="utf-8"))
    if data["schema"] != 1 or set(data["noise"]) & set(data["added"]):
        raise ValueError(f"{path} 的版本不符，或同一個位置同時列在 noise 與 added")
    return {name: expand(data[name]) for name in ("noise", "added")}


def expand(places: dict[str, dict]) -> dict[str, float]:
    result = {}
    for place, values in places.items():
        for value, names in values.items():
            for name in overlays.EXPRESSIONS if names == "*" else names:
                where = with_expression(place, name)
                if where in result:
                    raise ValueError(f"{where} 重複登記")
                result[where] = float(value)
    return result


def with_expression(place: str, name: str) -> str:
    fields = place.split("|")
    return "|".join((*fields[:4], name, *fields[4:]))


def compact(found: dict[str, float]) -> dict[str, dict]:
    """依位置整理。九種表情的數值都相同時記為 *，內容與展開後完全相同。"""
    places = {}
    for where, value in sorted(found.items()):
        fields = where.split("|")
        places.setdefault("|".join((*fields[:4], *fields[5:])), {}).setdefault(str(value), []).append(fields[4])
    return {place: {value: "*" if set(names) == set(overlays.EXPRESSIONS) else names for value, names in values.items()} for place, values in places.items()}


class Project(study.Project):
    def __init__(self, character: str) -> None:
        self.folder = WORK / character / "project"
        self.folder.mkdir(parents=True)
        self.encoder(6, 99.0)
        for script in ("expression_figure.gd", "render.gd"):
            shutil.copy(ROOT / "tools/art/prototype" / script, self.folder)


def load(character: str, archive: pathlib.Path) -> dict:
    """真實的基礎立繪與座標。兩位已登記，另外兩位使用建議座標。"""
    if character in CHARACTERS:
        record = next(item for item in overlays.load_sets()["sets"] if item["id"] == f"{character}_default")
        path = ROOT / f"assets/art/characters/{character}/default/body.webp"
        return {"source": path.relative_to(ROOT).as_posix(), "base": np.asarray(Image.open(path).convert("RGBA")), "area": record["patch"], "points": record["face"], "features": CHARACTERS[character],
                "boxes": {key: (cx - rx, cy - ry, cx + rx, cy + ry) for key, (cx, cy, rx, ry) in CHARACTERS[character].items()}}
    record = json.loads(PROPOSALS.read_text(encoding="utf-8"))["bodies"][f"{character}/default"]
    path = archive / record["source"]
    if hashlib.sha256(path.read_bytes()).hexdigest() != record["sha256"]:
        raise SystemExit(f"{path} 不是建議座標所依據的檔案")
    check_quality_source(character, record["sha256"])
    x, y = (round(size * ratio) - at for size, ratio, at in zip(overlays.CANVAS, overlays.FOOT, record["foot"]))
    return {"source": record["source"], "base": overlays.to_canvas(Image.open(path), record["foot"]), "area": record["patch"], "points": [[px + x, py + y] for px, py in record["face"]],
            "features": {key: (cx + x, cy + y, rx, ry) for key, (cx, cy, rx, ry) in ((key, value["warp"]) for key, value in record["features"].items())},
            "boxes": {key: (left + x, top + y, right + x, bottom + y) for key, (left, top, right, bottom) in ((key, value["box"]) for key, value in record["features"].items())}}


def simulate(person: dict, name: str) -> np.ndarray:
    """SIMULATED：只在覆蓋範圍附近位移五官，還沒有依臉部輪廓還原。Alpha 不變。"""
    left, top, width, height = person["area"]
    near = np.s_[top - 24:top + height + 24, left - 24:left + width + 24]
    result = person["base"].copy()
    result[near] = warp(person["base"][near], {key: (cx - left + 24, cy - top + 24, rx, ry) for key, (cx, cy, rx, ry) in person["features"].items()}, FACES[name])
    result[..., 3] = person["base"][..., 3]
    return result


def soft_patch(pixels: np.ndarray, area: list[int], hard: bool = False) -> np.ndarray:
    """不限制在臉部輪廓以內的覆蓋圖，只用來製造反例。"""
    crop = overlays.region(area)
    return np.dstack([overlays.fix_border(pixels)[crop][..., :3], overlays.patch_masks(pixels[crop][..., 3])[0 if hard else 1]])


def spoiled(base: np.ndarray, full: np.ndarray, face: np.ndarray, colour: tuple[int, int, int], strength: float = 0.3, depth: int = 1) -> np.ndarray:
    """輪廓往內 depth 個像素混入去背的底色。"""
    solid = Image.fromarray(np.where(base[..., 3] == 255, 255, 0).astype(np.uint8)).filter(ImageFilter.MinFilter(2 * depth + 1))
    band = face & (base[..., 3] > 0) & (np.asarray(solid) == 0)
    result = full.copy()
    result[band, :3] = (full[band, :3] * (1 - strength) + np.array(colour) * strength).round()
    return result


def glow(base: np.ndarray, full: np.ndarray, where: np.ndarray, width: int, peak: int) -> np.ndarray:
    """由輪廓往內 width 個像素逐漸消失的色暈。where 是允許出現的範圍。"""
    solid = Image.fromarray(np.where(base[..., 3] == 255, 255, 0).astype(np.uint8))
    result = full.astype(np.float64)
    # 離輪廓 reach 個像素以內逐圈加上一份，最外圈累積到 peak。
    for reach in range(width):
        ring = where & (base[..., 3] > 0) & (np.asarray(solid.filter(ImageFilter.MinFilter(2 * reach + 1))) == 0)
        result[ring, :3] += peak / width
    return result.clip(0, 255).round().astype(np.uint8)


def delivery_faults(person: dict, full: np.ndarray) -> dict[str, np.ndarray]:
    """交付圖常見的瑕疵，全部只改臉部輪廓以內。每一種都必須退件，不可只靠人發現。"""
    base, face = person["base"], person["face"]
    rows, columns = np.mgrid[:base.shape[0], :base.shape[1]]
    inside = np.nonzero(face)
    middle, center = (int(values.min() + values.max()) // 2 for values in inside)
    result = {}
    for name, half in (("上半", rows < middle), ("下半", rows >= middle), ("靠輪廓的一半", columns < center)):
        for levels in (10, -10):
            tinted = full.astype(int)
            tinted[half & face, :3] += levels
            result[f"膚色 {name} {levels:+d}"] = tinted.clip(0, 255).astype(np.uint8)
    for width, peak in ((2, 60), (5, 30), (8, 40), (8, -40), (12, 40)):
        result[f"整圈色暈 {width} 像素 {peak:+d}"] = glow(base, full, face, width, peak)
    edge_pixels = face & (np.asarray(Image.fromarray(np.where(base[..., 3] == 255, 255, 0).astype(np.uint8)).filter(ImageFilter.MinFilter(7))) == 0)
    for name, levels in (("偏亮", 12), ("偏暗", -12), ("偏洋紅", (12, -12, 12))):
        faint = full.astype(int)
        faint[edge_pixels, :3] += levels
        result[f"整圈淡色暈 3 像素 {name} 12 階"] = faint.clip(0, 255).astype(np.uint8)
    for name, colour in (("白邊", (255, 255, 255)), ("黑邊", (0, 0, 0)), ("洋紅邊", (255, 0, 255))):
        result[f"整圈{name} 1 像素"] = spoiled(base, full, face, colour)
    return result


def broken_patches(person: dict) -> dict[str, tuple]:
    """名稱: (覆蓋圖, 範圍, 繪製方式)。"""
    base, area, face, full = person["base"], person["area"], person["face"], person["full"]["surprised"]
    crop, good = overlays.region(area), person["patches"]["new"]["surprised"]
    loose = [area[0] + 3, area[1] + 3, area[2] - 9, area[3] - 13]
    black, cut = good.copy(), good.copy()
    black[base[crop][..., 3] < overlays.BORDER_ALPHA, :3] = 0
    cut[base[crop][..., 3] < 255, 3] = 0
    drift = study.drifted
    result = {"shifted-1px": (good, [area[0] + 1, *area[1:]], "once"), "off-grid": (overlays.build_patch(base, full, loose, face), loose, "once"), "transparent-black": (black, area, "once"),
              "silhouette-cut": (cut, area, "once"), "own-alpha": (good, area, "twice"), "hard-drift-6": (soft_patch(drift(full, 6), area, True), area, "once"),
              "feather-drift-3": (soft_patch(drift(full, 3), area), area, "once"), "chroma-hard": (soft_patch(drift(full, study.CHROMA), area, True), area, "once"),
              "chroma-feather": (soft_patch(drift(full, study.CHROMA), area), area, "once"), "face-drift-3": (overlays.build_patch(base, drift(full, 3), area, face), area, "once")}
    if person["side"]:
        result |= {f"fringe-{name}": (overlays.build_patch(base, spoiled(base, full, face, colour), area, face), area, "once") for name, colour in (("white", (255, 255, 255)), ("black", (0, 0, 0)), ("magenta", (255, 0, 255)))}
        result["old-mask"] = (person["patches"]["old"]["surprised"], area, "once")
    return result


def build(character: str, archive: pathlib.Path) -> tuple[Project, dict]:
    project, person = Project(character), load(character, archive)
    base, area = person["base"], person["area"]
    face = person["face"] = overlays.face_mask(person["points"], base.shape[:2])
    person["side"] = bool(overlays.side_zones(base, area, face, person["boxes"].values()))
    person["raw"] = {name: simulate(person, name) for name in FACES}
    full = person["full"] = {name: overlays.target(base, image, face) for name, image in person["raw"].items()} | {"neutral": base}
    person["patches"] = {"old": {name: legacy_overlay.build_patch(base, image, area, face) for name, image in full.items()}, "new": {name: overlays.build_patch(base, image, area, face) for name, image in full.items()}}
    person["broken"] = broken_patches(person)
    lossy = person["lossy"] = qualities(character)[1]
    project.save(lossy, base, LOSSY, quality=quality_of(character) / 100)
    # 個別調高品質的，同時量預設品質，確認真的沒有達標。
    project.save("default", base, LOSSY, quality=default_quality() / 100)
    for scheme, patches in person["patches"].items():
        for name, patch in patches.items():
            project.save(f"{scheme}_{name}", patch, LOSSLESS, fix_border=False)
    # 覆蓋圖的大小要用正式的編碼設定量。對照圖只需要像素相同，改用最快的設定。
    godot(project.folder, "--import")
    person["bytes"] = {scheme: {name: project.size(f"{scheme}_{name}") for name in patches} for scheme, patches in person["patches"].items()}
    person[lossy], person["default"] = project.imported(lossy), project.imported("default")
    project.encoder(0, 0.0)
    head = overlays.region(REGION)
    for scene in ("riverside", "theatre"):
        project.save(scene, np.asarray(Image.open(ROOT / f"assets/art/backgrounds/{scene}.webp").convert("RGB")), LOSSLESS)
    project.save("lossless", base, LOSSLESS)
    for quality, pixels in (("lossless", base), (lossy, person[lossy])):
        project.save(f"{quality}_head", pixels[head], LOSSLESS)
        for name, patch in person["patches"]["new"].items():
            # 無損立繪直接與應該看到的完整立繪比較，不經過覆蓋圖的程式。品質 95 時只能比較合成的結果。
            project.save(f"{quality}_true_{name}", full[name][head] if quality == "lossless" else overlays.compose(pixels, patch, area)[head], LOSSLESS)
    for name, (patch, _, _) in person["broken"].items():
        project.save(f"broken_{name}", patch, LOSSLESS, fix_border=False)
    (project.folder / "jobs.json").write_text(json.dumps(jobs_of(person)), encoding="utf-8")
    godot(project.folder, "--import")
    return project, person


def jobs_of(person: dict) -> list[dict]:
    jobs, area, whole, lossy = [], person["area"], [0, 0, *overlays.CANVAS], person["lossy"]

    def job(name: str, view: str, background: str, figure: str, patch: str = "", where=area, region=REGION, window=area, opacity: float = 1.0, draw: str = "once", tint=(1, 1, 1), layout: str = "") -> None:
        jobs.append({"layout": layout or view, "name": f"{view}-{background}-{name}", "figure": f"res://{figure}.webp", "patch": f"res://{patch}.webp" if patch else "", "area": where, "window": window, "region": region,
                     "view": view, "background": background, "opacity": opacity, "draw": draw, "tint": tint})

    for view in VIEWS:
        for quality in ("lossless", lossy):
            for background in BACKGROUNDS:
                job(f"{quality}-plain", view, background, f"{quality}_head")
                for name in person["full"]:
                    job(f"{quality}-true_{name}", view, background, f"{quality}_true_{name}")
                    job(f"{quality}-new_{name}", view, background, f"{quality}_head", f"new_{name}")
                    job(f"{quality}-old_{name}", view, background, f"{quality}_head", f"old_{name}")
            for background in ("white", "black", "theatre"):
                for name, (_, where, draw) in person["broken"].items():
                    job(f"{quality}-broken_{name}", view, background, f"{quality}_head", f"broken_{name}", where, draw=draw)
            # 直接使用遊戲會用的整張匯入檔。它的每一層 mipmap 各自壓縮，與只取頭部的實驗貼圖不同。
            job(f"{quality}-real_plain", view, "theatre", quality, region=whole)
            for name in person["full"]:
                for scheme in ("old", "new"):
                    job(f"{quality}-real_{scheme}_{name}", view, "theatre", quality, f"{scheme}_{name}", region=whole)
        for percent in FADES:
            job(f"{lossy}-fade{percent}", view, "riverside", f"{lossy}_head", "new_surprised", opacity=percent / 100)
            job(f"{lossy}-true_fade{percent}", view, "riverside", f"{lossy}_true_surprised", opacity=percent / 100)
        job(f"{lossy}-dim", view, "riverside", f"{lossy}_head", "new_surprised", tint=DIM)
        job(f"{lossy}-true_dim", view, "riverside", f"{lossy}_true_surprised", tint=DIM)
    # 給人看的完整畫面，不計分。
    left, top, width, height = area
    for background in ("riverside", "theatre"):
        for scheme in ("old", "new"):
            job(f"scene-{scheme}", "full720", background, lossy, f"{scheme}_happy", region=whole, window=whole, layout="scene")
            job(f"scene-{scheme}", "bust720", background, lossy, f"{scheme}_happy", region=whole, window=[left - 176, max(0, top - 208), 544, 544], layout="scene")
    return jobs


def render(character: str, archive: pathlib.Path) -> None:
    shutil.rmtree(WORK / character, ignore_errors=True)
    project, person = build(character, archive)
    renders = WORK / character / "renders"
    renders.mkdir()
    run = subprocess.run(["xvfb-run", "-a", "-s", "-screen 0 640x480x24", str(GODOT), "--path", str(project.folder), "--audio-driver", "Dummy", "--rendering-driver", "opengl3", "--script",
                          "res://render.gd", "--", str(renders)], capture_output=True, text=True, timeout=900, check=False)
    if not (renders / "layout.json").exists() or re.search(r"^(SCRIPT |USER )?ERROR:", run.stdout + run.stderr, re.M):
        raise SystemExit(run.stdout[-3000:] + run.stderr[-3000:])
    person["renders"] = len(json.loads((project.folder / "jobs.json").read_text(encoding="utf-8")))
    del person["raw"], person["patches"]
    (WORK / character / "person.pickle").write_bytes(pickle.dumps(person))


# ---- 計分 ----

def shot(character: str, name: str) -> np.ndarray:
    return np.asarray(Image.open(WORK / character / "renders" / f"{name}.png").convert("RGB")).astype(np.int16)


def near_silhouette(alpha: np.ndarray, layout: list[float], shape: tuple[int, int]) -> np.ndarray:
    """畫面上靠近人物輪廓的像素。"""
    x, y, ratio = layout
    ring = Image.fromarray(np.where((alpha > 0) & (alpha < 255), 255, 0).astype(np.uint8)).filter(ImageFilter.MaxFilter(2 * max(2, round(2 / ratio)) + 1))
    columns = ((np.arange(shape[1]) + 0.5 - x) / ratio).astype(int).clip(0, overlays.CANVAS[0] - 1)
    rows = ((np.arange(shape[0]) + 0.5 - y) / ratio).astype(int).clip(0, overlays.CANVAS[1] - 1)
    return np.asarray(ring)[rows][:, columns] > 0


def worst(values) -> float:
    return max(values, default=0)


def score(task: tuple[str, str, str]) -> tuple[str, dict]:
    character, quality, view = task
    person = pickle.loads((WORK / character / "person.pickle").read_bytes())
    layout = json.loads((WORK / character / "renders/layout.json").read_text(encoding="utf-8"))[view]
    # 只取畫面會用到的範圍，座標跟著平移。最小的畫面外框約為 114 個立繪像素，再加上濾鏡的範圍。
    left, top, width, height = person["area"]
    x, y = max(0, left - 160), max(0, top - 160)
    near = np.s_[y:top + height + 160, x:left + width + 160]
    layout = [layout[0] + x * layout[2], layout[1] + y * layout[2], layout[2]]
    base, full, names = person["base"][near], {name: image[near] for name, image in person["full"].items()}, list(person["full"])
    shape = shot(character, f"{view}-white-{quality}-plain").shape[:2]
    same = {name: overlays.difference(base, image) == 0 for name, image in full.items()}
    skin = {name: study.quiet_skin(calm & (base[..., 3] == 255), layout, shape) for name, calm in same.items()}
    # 輪廓也要檢查閃動，因此另外包含半透明的像素。
    still = {name: study.quiet_skin(calm, layout, shape) for name, calm in same.items()}
    ring = near_silhouette(base[..., 3], layout, shape)
    # 量測範圍算錯時，每一項都會是 0 而看似通過，因此記錄大小並在判定時檢查。
    result = {"new": {}, "old": {}, "broken": {}, "fade": {}, "anomalies": {}, "grown": {}, "before": {}, "measured": [min(int(area.sum()) for area in skin.values()), min(int((area & ring).sum()) for area in still.values())]}

    def edges(change: np.ndarray, name: str) -> dict:
        return {f"{prefix}{key}": value for prefix, inset in (("", 0), ("inner_", overlays.INSET)) for key, value in zip(EDGES, study.all_edge_scores(change, skin[name], layout[2], inset))}

    def anomalies(change: np.ndarray, name: str, source: str, before: np.ndarray) -> None:
        """超過門檻的每一個位置：來源、表情、量測範圍、色版、哪一邊的第幾段。平均與逐色版都列。

        before 是舊遮罩的同一張畫面。比舊遮罩大或方向相反的另外列在 grown，那是新方案增加的，不是立繪原有的雜訊。
        """
        def places(change: np.ndarray, limited: bool) -> dict[str, float]:
            found = {}
            for label, inset in (("核准位置", 0), ("內側", overlays.INSET)):
                for channel, chosen in CHANNELS.items():
                    for turn, index, steps, offset in study.edge_segments(np.repeat(change[..., chosen].mean(axis=-1, keepdims=True), 3, axis=-1), skin[name], layout[2], inset):
                        where = f"{character}|{quality}|{view}|{source}|{name}|{label}|{channel}|{SIDES[turn]}{index}"
                        found |= {f"{where}|跳動{column}": round(float(steps[column]), 3) for column in np.flatnonzero(np.abs(steps) > (DISPLAY_LIMITS["edge_jump"] if limited else 0))}
                        found |= {f"{where}|偏移": round(offset, 3)} if abs(offset) > (DISPLAY_LIMITS["edge_offset"] if limited else 0) else {}
            return found

        found = places(change, True)
        result["anomalies"] |= found
        if found:
            old = places(before, False)
            result["grown"] |= {where: value for where, value in found.items() if abs(value) > abs(old.get(where, 0.0)) + SAME or value * old.get(where, 0.0) < 0}
            result["before"] |= {where: old.get(where, 0.0) for where in result["grown"] if where in found}

    def measure(prefix: str, name: str, picture: str, neutral: np.ndarray, plain: np.ndarray) -> dict:
        shown, truth = shot(character, f"{prefix}-{picture}"), shot(character, f"{prefix}-true_{name}")
        error, moved = np.abs(shown - truth).max(axis=-1), np.abs(shown - neutral).max(axis=-1)
        return {"B": int(error.max()), "wrong_pixels": int((error > overlays.CHANGED).sum()), "edge": int(error[ring].max(initial=0)), "halo": float(np.abs((shown - truth)[ring].mean(axis=0)).max()) if ring.any() else 0.0,
                "switch": int(moved[skin[name]].max(initial=0)), "switch_edge": int(moved[still[name] & ring].max(initial=0))} | edges(shown - plain, name)

    def keep(rows: dict, name: str, values: dict) -> None:
        """只留下各種背景中的最大值。"""
        rows[name] = {field: round(max(value, rows.get(name, {}).get(field, 0)), 3) for field, value in values.items()}

    for background in BACKGROUNDS:
        prefix = f"{view}-{background}-{quality}"
        plain, neutral = shot(character, f"{prefix}-plain"), {scheme: shot(character, f"{prefix}-{scheme}_neutral") for scheme in ("new", "old")}
        for scheme, still_face in neutral.items():
            for name in names:
                keep(result[scheme], name, measure(prefix, name, f"{scheme}_{name}", still_face, plain))
                if scheme == "new":
                    anomalies(shot(character, f"{prefix}-new_{name}") - plain, name, background, shot(character, f"{prefix}-old_{name}") - plain)
        if background != "riverside":
            for name in person["broken"]:
                keep(result["broken"], name, {CAUGHT_BY[name]: measure(prefix, "surprised", f"broken_{name}", neutral["new"], plain)[CAUGHT_BY[name]]})
    prefix = f"{view}-theatre-{quality}"
    real = shot(character, f"{prefix}-real_plain")
    for scheme in ("old", "new"):
        rows, neutral = result.setdefault(f"imported_{scheme}", {}), shot(character, f"{prefix}-real_{scheme}_neutral")
        for name in names:
            shown = shot(character, f"{prefix}-real_{scheme}_{name}")
            moved = np.abs(shown - neutral).max(axis=-1)
            keep(rows, name, {"switch": int(moved[skin[name]].max(initial=0)), "switch_edge": int(moved[still[name] & ring].max(initial=0))} | edges(shown - real, name))
            if scheme == "new":
                anomalies(shown - real, name, "匯入檔", shot(character, f"{prefix}-real_old_{name}") - real)
                rows[name]["inner_jump_own"] = own_jump(shown, shot(character, f"{prefix}-real_old_{name}"), real, skin[name], layout[2])
    if quality != "lossless":
        prefix = f"{view}-riverside-{quality}"
        result["fade"] = {kind: int(np.abs(shot(character, f"{prefix}-{kind}") - shot(character, f"{prefix}-true_{kind}")).max()) for kind in (*(f"fade{percent}" for percent in FADES), "dim")}
    for name in ("anomalies", "grown", "before"):
        result[name] = compact(result[name])
    return f"{character}-{quality}-{view}", result


def own_jump(shown: np.ndarray, old: np.ndarray, plain: np.ndarray, skin: np.ndarray, ratio: float) -> float:
    """新羽化帶內側的跳動，只看與現行遮罩在同一張畫面、同一個位置不同的地方。其餘是立繪原有的壓縮雜訊。"""
    pairs = zip(*(study.edge_segments(picture - plain, skin, ratio, overlays.INSET) for picture in (shown, old)))
    return round(max((float(np.abs(new[np.abs(new - before) > SAME]).max(initial=0)) for (*_, new, _), (*_, before, _) in pairs), default=0.0), 3)


def coverage_of(box: tuple[int, int, int, int], weight: np.ndarray, visible: np.ndarray) -> tuple[float, float]:
    """範圍內看得到的像素，完全蓋住與完全畫不到的比例。座標為畫布的左、上、右、下。"""
    left, top, right, bottom = box
    drawn = weight[top:bottom, left:right][visible[top:bottom, left:right]]
    return float((drawn == 255).mean()), float((drawn == 0).mean())


def different_from_prototype(character: str, patches: dict[str, np.ndarray]) -> list[str]:
    """與 ART-OPT-005 核准的原型像素不同的覆蓋圖。"""
    approved = json.loads(PROTOTYPE.read_text(encoding="utf-8"))["patches"][character]
    return [name for name in approved if name not in patches or hashlib.sha256(patches[name].tobytes()).hexdigest() != approved[name]]


def checks_of(character: str, archive: pathlib.Path) -> tuple[str, dict]:
    """不經過 Godot 的檢查：覆蓋率、交付檢查與容量。"""
    person = pickle.loads((WORK / character / "person.pickle").read_bytes())
    base, area, face, crop = person["base"], person["area"], person["face"], overlays.region(person["area"])
    source = load(character, archive)
    visible, coverage, boxes = base[..., 3] > 0, {}, source["boxes"]
    for scheme, masks in (("old", overlays.silhouette_masks), ("new", overlays.patch_masks)):
        weight = np.zeros(base.shape[:2], np.uint8)
        weight[crop] = masks(base[crop][..., 3])[1]
        allowed = face & visible
        coverage[scheme] = {key: dict(zip(("covered", "never_drawn"), (round(value, 4) for value in coverage_of(box, weight, visible)))) for key, box in boxes.items()} | {
            "face": {"covered": round(float((weight[allowed] == 255).mean()), 4), "never_drawn": round(float((weight[allowed] == 0).mean()), 4)}}
    delivery = {}
    for name in FACES:
        raw, full = simulate(source, name), person["full"][name]
        clipped = overlays.changed_pixels(base, raw) & ~face
        old, new = legacy_overlay.check_expression(base, full, area, face), overlays.check_expression(base, full, area, face, boxes.values())
        # 被臉部輪廓截斷的像素。正確的圖本身就經過截斷，重組比較看不出來，因此另外列出每個五官外側有多少，並由人看圖確認。
        delivery[name] = {"old": sorted({item.code for item in old.problems}), "new": sorted({item.code for item in new.problems}), "uncovered": [old.values["uncovered_pixels"], new.values["uncovered_pixels"]],
                          "side_pixels": new.values["side_pixels"], "human_review": new.values["human_review"], "skin_drift": new.values["skin_drift"], "side_drift": new.values["side_drift"], "exposed": [new.values["exposed_ring_mean"], new.values["exposed_ring_p99"]],
                          "clipped": int(clipped.sum()), "clipped_beside": {key: int(clipped[top:bottom, max(0, left - 12):right + 12].sum()) for key, (left, top, right, bottom) in boxes.items()}}
    faults = {}
    # 瑕疵要放在臉部附近的小圖上檢查，整張畫布會慢十倍。
    left, top, width, height = area
    near = np.s_[max(0, top - 24):top + height + 24, left - 24:left + width + 24]
    small = {"base": base[near], "face": face[near]}
    x, y = left - 24, max(0, top - 24)
    for name in overlays.EXPRESSIONS if person["side"] else ():
        for fault, image in delivery_faults(small, person["full"][name][near]).items():
            check = overlays.check_expression(small["base"], image, [left - x, top - y, width, height], small["face"], [(a - x, b - y, c - x, d - y) for a, b, c, d in boxes.values()])
            faults.setdefault(fault, {})[name] = sorted({item.code for item in check.problems})
    return character, {"faults": faults, "source": person["source"], "side": person["side"], "coverage": coverage, "delivery": delivery, "bytes": person["bytes"], "renders": person["renders"], "quality": person["lossy"], "compression": study.compression_error(person, person["lossy"]), "default_compression": study.compression_error(person, "default"), "prototype_mismatch": different_from_prototype(character, {name: overlays.build_patch(base, image, area, face) for name, image in person["full"].items()})}


def verdict(report: dict, baseline: dict[str, dict[str, float]]) -> list[str]:
    """每一種畫面都要符合，每一個反例都要被指定的項目抓到，而且沒有新增或變大的異常。"""
    failures, caught = [], {}
    for key, value in report["display"].items():
        character, quality, _ = key.split("-")
        limit = DISPLAY_LIMITS["recomposition_lossless" if quality == "lossless" else "recomposition_q95"]
        failures += [f"{key} 的量測範圍是空的 {value['measured']}"] if min(value["measured"]) < 20 else []
        def top(name: str, scheme: str = "new") -> float:
            return worst(item[name] for item in [*value[scheme].values(), *value[f"imported_{scheme}"].values()] if name in item)

        limits = {"B": limit, "edge": limit, "switch": DISPLAY_LIMITS["switch"], "switch_edge": DISPLAY_LIMITS["switch"], "jump": DISPLAY_LIMITS["edge_jump"], "offset": DISPLAY_LIMITS["edge_offset"]}
        if quality == "lossless":
            limits |= {f"{prefix}{name}": DISPLAY_LIMITS[source] for prefix in ("", "inner_") for name, source in EDGES.items()}
        else:
            # 內側只有一個例外：遊戲的匯入檔原有的跳動。必須是同一張畫面、同一個位置，而且與現行遮罩相同。偏移沒有例外。
            limits["inner_offset"] = DISPLAY_LIMITS["edge_offset"]
            failures += [f"{key} {row} inner_jump {item['inner_jump']} 超過 {DISPLAY_LIMITS['edge_jump']}" for row, item in value["new"].items() if item["inner_jump"] > DISPLAY_LIMITS["edge_jump"]]
            failures += [f"{key} 匯入檔 {row} inner_jump {item['inner_jump_own']} 超過 {DISPLAY_LIMITS['edge_jump']}，與現行遮罩在同一個位置不同" for row, item in value["imported_new"].items() if item["inner_jump_own"] > DISPLAY_LIMITS["edge_jump"]]
            grown = expand(value["grown"])
            for where, found in expand(value["anomalies"]).items():
                approved = baseline["added"].get(where, None if where in grown else baseline["noise"].get(where))
                if exceeds(found, approved):
                    reason = f"超過基準 {approved}" if approved is not None else "是新方案增加的，不可當成立繪原有的雜訊" if where in baseline["noise"] else "沒有核准的基準"
                    failures.append(f"{where} 為 {found}，{reason}")
        failures += [f"{key} {name} {top(name)} 超過 {allowed}" for name, allowed in limits.items() if top(name) > allowed]
        failures += [f"{key} {name} {found} 超過 {limit}" for name, found in value["fade"].items() if found > limit]
        for fault, item in value["broken"].items():
            measure = CAUGHT_BY[fault]
            if "channel" not in measure or quality == "lossless":
                ratio = item[measure] / (limit if measure in ("B", "edge") else DISPLAY_LIMITS[LIMIT_OF[measure]])
                caught[character, fault] = max(caught.get((character, fault), 0), ratio)
    for character, value in report["characters"].items():
        failures += [f"{character} 的覆蓋圖與核准的原型不同：{'、'.join(value['prototype_mismatch'])}"] if value["prototype_mismatch"] else []
        failures += [f"{character} {name} 的交付檢查 {item['new']}" for name, item in value["delivery"].items() if item["new"]]
        failures += [f"{character} {name} 覆蓋圖 {size} 位元組，超過 80 KiB" for name, size in value["bytes"]["new"].items() if size > 80 * 1024]
        failures += [f"{character} 的交付瑕疵 {fault} 在 {', '.join(names)} 沒有退件" for fault, found in value["faults"].items() if (names := [name for name, codes in found.items() if not codes])]
        expected = [name for name in CAUGHT_BY if value["side"] or name not in SIDE]
        failures += [f"{character} 的反例 {name} 沒有被抓到（{caught.get((character, name), 0):.2f}）" for name in expected if caught.get((character, name), 0) <= 1]
    return failures


def exceeds(value: float, approved: float | None) -> bool:
    """既有異常的容許值只屬於同一個位置。方向相反或更大都算新的異常，沒有共用的寬限。"""
    return approved is None or value * approved < 0 or abs(value) > abs(approved)


def base_failures(report: dict) -> list[str]:
    """立繪本身的壓縮，ART-OPT-003 的 A 項。不含任何覆蓋圖，新舊遮罩都改變不了，因此與遮罩的判定分開列出，但同樣算驗收失敗。"""
    return [f"{NAMES[character]} 的立繪以品質 {value['quality'].removeprefix('q')} 匯入，臉部 {value['compression']['psnr']:.2f} dB，門檻 {DISPLAY_LIMITS['face_psnr']:g}，Alpha 最大差 {value['compression']['alpha']}"
            for character, value in report["characters"].items() if not study.compression_passes(value["compression"])] + [
            f"{NAMES[character]} 以預設品質匯入時臉部已有 {value['default_compression']['psnr']:.2f} dB，不可另外調高品質"
            for character, value in report["characters"].items() if value["quality"] != f"q{default_quality()}" and study.compression_passes(value["default_compression"])]


def added_by_overlay(report: dict) -> list[str]:
    """新方案增加的異常，與舊遮罩的數值並列。要讓人看到，不可算成立繪原有的雜訊。"""
    lines = []
    for value in report["display"].values():
        before = expand(value["before"])
        for place, names in value["grown"].items():
            for found, expressions in names.items():
                old = [before[with_expression(place, name)] for name in (overlays.EXPRESSIONS if expressions == "*" else expressions)]
                lines.append(f"{place} 新 {found}、舊 {max(old, key=abs)}")
    return lines


# ---- 比較圖。標題都註明模擬表情，避免被當成正式美術 ----

def tile(pixels: np.ndarray, scale: float | None = None) -> Image.Image:
    """放進固定大小的格子。scale 為 None 時填滿，1 為原始像素。放大一律用最近鄰，不掩蓋瑕疵。"""
    height, width = pixels.shape[:2]
    ratio = scale or min(TILE / width, TILE / height)
    image = Image.fromarray(pixels.astype(np.uint8)).resize((round(width * ratio), round(height * ratio)), Image.NEAREST if ratio >= 1 else Image.LANCZOS)
    result = Image.new("RGB", (TILE, TILE), INK)
    result.paste(image, ((TILE - image.width) // 2, (TILE - image.height) // 2))
    return result


def hot(truth: np.ndarray, pixels: np.ndarray) -> np.ndarray:
    return heat(truth.astype(np.uint8), pixels.astype(np.uint8))


def pictures(archive: pathlib.Path) -> None:
    def compare(character: str, view: str, background: str, name: str) -> list[np.ndarray]:
        return [shot(character, f"{view}-{background}-lossless-{kind}_{name}") for kind in ("old", "new", "true")]

    # 有「正確」的比較圖一律用無損立繪。品質 95 的正確圖由新遮罩合成，拿來評斷舊遮罩並不公平。
    mock = "模擬表情\n非正式美術"
    names = list(FACES)
    for part, chosen in enumerate((names[:4], names[4:]), 1):
        rows = []
        for name in chosen:
            old, new, truth = compare("tang", "bust720", "theatre", name)
            rows.append((f"唐心妍\n{LABELS[name]}\n{mock}", [tile(item) for item in (shot("tang", "bust720-theatre-lossless-plain"), old, new, truth, hot(truth, old), hot(truth, new))]))
        sheet(rows, ["真實立繪（普通）", "舊方案", "新方案", "正確的完整立繪", f"舊方案的差異 {HEAT_GAIN} 倍", f"新方案的差異 {HEAT_GAIN} 倍"], PICTURES / f"compare-tang-{part}.jpg")
    # 遠側的眉眼與嘴，S23 Ultra 的顯示大小再放大。
    layout = json.loads((WORK / "tang/renders/layout.json").read_text(encoding="utf-8"))["bust1440"]

    def close(pixels: np.ndarray, spot: tuple[int, int, int]) -> Image.Image:
        x, y, side = spot
        left, top, size = round(layout[0] + x * layout[2]), round(layout[1] + y * layout[2]), round(side * layout[2])
        return tile(pixels[top:top + size, left:left + size])

    eyes, mouth, rows = (480, 230, 50), (484, 300, 50), []
    for name, spot, where in (("surprised", eyes, "眉眼"), ("tired", eyes, "眉眼"), ("determined", eyes, "眉眼"), ("surprised", mouth, "嘴"), ("disappointed", mouth, "嘴")):
        tiles = [close(item, spot) for background in ("white", "theatre") for item in compare("tang", "bust1440", background, name)]
        rows.append((f"遠側{where}\n{LABELS[name]}\n{mock}", tiles))
    sheet(rows, [f"{title}，{place}" for place in ("白色", "劇場") for title in ("舊方案", "新方案", "正確")], PICTURES / "closeup-tang.jpg")
    person = load("tang", archive)
    face, rows = overlays.face_mask(person["points"], person["base"].shape[:2]), []
    for name in ("surprised", "tired", "disappointed"):
        raw = simulate(person, name)
        whole = [image[..., :3] * (image[..., 3:] / 255) + 235 * (1 - image[..., 3:] / 255) for image in (overlays.target(person["base"], raw, face), raw)]
        rows.append((f"{LABELS[name]}\n原圖像素\n{mock}", [tile(image[top:top + 50, left:left + 50]) for left, top, _ in (eyes, mouth) for image in whole]))
    sheet(rows, ["眉眼，採用的圖", "眉眼，截斷以前", "嘴，採用的圖", "嘴，截斷以前"], PICTURES / "outline-tang.jpg")
    rows = []
    for view, label in (("small", "極小（遊戲未使用）"), ("full720", "720p 全身"), ("full1440", "S23 Ultra 全身"), ("bust720", "720p 半身"), ("bust1440", "S23 Ultra 半身")):
        shown = [shot("tang", f"{view}-{background}-q95-new_happy") for background in BACKGROUNDS] + [shot("tang", f"{view}-{background}-q95-old_happy") for background in ("white", "theatre")]
        # S23 Ultra 半身比格子大，改為縮小顯示。
        scale = 1.0 if shown[0].shape[0] <= TILE else None
        rows.append((f"{label}\n{'原始像素' if scale else '縮小顯示'}\n{mock}", [tile(item, scale) for item in shown]))
    sheet(rows, ["新，白色", "新，黑色", "新，河岸", "新，劇場", "舊，白色", "舊，劇場"], PICTURES / "scales-tang.jpg")
    rows = [(f"{label}\n{mock}", [tile(shot("tang", f"{view}-{background}-scene-{scheme}")) for background in ("riverside", "theatre") for scheme in ("old", "new")]) for view, label in (("full720", "地點畫面\n全身"), ("bust720", "對話畫面\n半身"))]
    sheet(rows, ["舊，河岸", "新，河岸", "舊，劇場", "新，劇場"], PICTURES / "scenes-tang.jpg")
    faults = {"新方案": "new_surprised", "白邊": "broken_fringe-white", "黑邊": "broken_fringe-black", "透明處為黑色": "broken_transparent-black", "遮罩切齊輪廓": "broken_silhouette-cut", "沒有沿用立繪 Alpha": "broken_own-alpha"}
    rows = [(f"{label}\n反例\n{mock}", [close(shot("tang", f"bust1440-{background}-q95-{name}"), (470, 224, 72)) for name in faults.values()]) for background, label in (("white", "白色"), ("black", "黑色"), ("theatre", "劇場"))]
    sheet(rows, list(faults), PICTURES / "faults-tang.jpg")
    rows = []
    for character in ("mu", "yuan", "zhou"):
        for name in ("surprised", "tired"):
            old, new, truth = compare(character, "bust720", "theatre", name)
            rows.append((f"{NAMES[character]}\n{LABELS[name]}\n{mock}", [tile(item) for item in (old, new, truth, hot(truth, new), hot(old, new))]))
    sheet(rows, ["舊方案", "新方案", "正確的完整立繪", f"新與正確的差異 {HEAT_GAIN} 倍", f"新與舊的差異 {HEAT_GAIN} 倍"], PICTURES / "regression.jpg")


def propose(report: dict) -> dict[str, dict]:
    """供人審查的基準內容，依來源分開。"""
    noise, added = {}, {}
    for value in report["display"].values():
        grown = expand(value["grown"])
        noise |= {where: found for where, found in expand(value["anomalies"]).items() if where not in grown}
        added |= grown
    # 同一個位置只要有一種表情是新方案增加的，全部表情都列在 added，不會被當成雜訊。
    places = compact(added)
    mixed = {where: found for where, found in noise.items() if _place(where) in places}
    return {"noise": compact({where: found for where, found in noise.items() if where not in mixed}), "added": compact(added | mixed)}


def _place(where: str) -> str:
    fields = where.split("|")
    return "|".join((*fields[:4], *fields[5:]))


def compression_noise(report: dict) -> list[str]:
    """有損立繪的匯入檔在內側超過門檻的畫面，新舊遮罩並列。要讓人看到，不可只說全部符合。"""
    return [f"{key} imported_{name} jump 新 {item['inner_jump']}、舊 {value['imported_old'][name]['inner_jump']}" for key, value in report["display"].items() if "-lossless-" not in key
            for name, item in value["imported_new"].items() if item["inner_jump"] > DISPLAY_LIMITS["edge_jump"]]


def main() -> int:
    archive = pathlib.Path(sys.argv[1]).resolve()
    if "--only" in sys.argv:
        render(sys.argv[sys.argv.index("--only") + 1], archive)
        return 0
    proposal = pathlib.Path(sys.argv[sys.argv.index("--propose") + 1]).resolve() if "--propose" in sys.argv else None
    if proposal == BASELINE.resolve():
        raise SystemExit("基準檔只能由人審查後修改，不能由驗收寫入")
    WORK.mkdir(parents=True, exist_ok=True)
    (ROOT / "build/.gdignore").touch()
    if "--score" not in sys.argv:
        with concurrent.futures.ThreadPoolExecutor(2) as pool:
            # 每次兩位，避免超過處理器的核心數。
            for done in pool.map(lambda name: subprocess.run([sys.executable, __file__, str(archive), "--only", name], check=False), NAMES):
                if done.returncode:
                    return 1
    tasks = [(character, quality, view) for character in NAMES for quality in qualities(character) for view in reversed(VIEWS)]
    with concurrent.futures.ProcessPoolExecutor(4) as pool:
        others = [pool.submit(checks_of, character, archive) for character in NAMES]
        display = dict(pool.map(score, tasks))
        report = finite({"note": "立繪是真實素材。neutral 的結果屬於真實素材，其餘八種表情與全部反例都是模擬。", "characters": dict(future.result() for future in others), "display": display})
    report["failures"], report["base_failures"], report["compression_noise"] = verdict(report, load_baseline()), base_failures(report), compression_noise(report)
    (WORK / "results.json").write_text(json.dumps(report, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    if proposal:
        proposal.write_text(json.dumps(propose(report), ensure_ascii=False, indent=0) + "\n", encoding="utf-8")
    PICTURES.mkdir(exist_ok=True)
    pictures(archive)
    (OUT / "acceptance-results.json").write_text(json.dumps(report, ensure_ascii=False, separators=(",", ":")) + "\n", encoding="utf-8")
    print("遮罩的驗收", "全部符合，反例全部抓到" if not report["failures"] else "\n".join(report["failures"]))
    print("立繪壓縮的驗收", *report["base_failures"] or ["全部符合"], sep="\n")
    print("有損立繪的壓縮雜訊超過門檻，與遮罩無關：", *report["compression_noise"] or ["沒有"], sep="\n")
    print("新方案增加的異常，已列入基準的 added：", *added_by_overlay(report) or ["沒有"], sep="\n")
    unused = [where for name, places in load_baseline().items() for where in places if where not in {key for value in report["display"].values() for key in expand(value["anomalies"])}]
    print(f"基準有登記、這次沒有量到的 {len(unused)} 筆，請由人決定是否移除")
    return 1 if report["failures"] or report["base_failures"] else 0


if __name__ == "__main__":
    sys.exit(main())
