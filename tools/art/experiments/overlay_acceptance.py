#!/usr/bin/env python3
"""ART-OPT-003 舊遮罩的驗收實驗，只用來重現當時的結果與反例。正式的覆蓋圖由 edge_acceptance.py 驗收。

把壓縮、重組與邊界三種誤差分開量測，並以反例確認門檻抓得到問題。

A 壓縮：品質 95 的立繪與無損立繪的差異。與覆蓋圖無關，由 ART-OPT-002 的條件把關。
B 重組：以著色器即時疊圖，與「先合成再匯入的單張圖」的差異。兩邊用同一份立繪，因此壓縮誤差互相抵銷。
C 邊界：有表情與普通立繪之間，在沒有改變的皮膚上多出來的落差。分成邊界的跳動、整體偏移與切換時的閃動。

表情由核准的立繪以位移產生，**只是模擬圖，不是美術**。需要 Pillow、numpy、Xvfb 與專案的 Godot。
用法：python3 tools/art/experiments/overlay_acceptance.py [--score]
"""
from __future__ import annotations

import concurrent.futures
import io
import json
import pathlib
import pickle
import re
import shutil
import subprocess
import sys
import time

import numpy as np
from PIL import Image, ImageFilter

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
from compression import GODOT, LOSSLESS, LOSSY, PROJECT, ROOT, current_parameters, godot  # noqa: E402
from asset_formats import ctex_payloads  # noqa: E402
from compare_image_quality import compare_pixels, finite, over  # noqa: E402
from compression_sheets import HEAT_GAIN, OUT as IMAGES_ROOT, TILE, heat, sheet  # noqa: E402
import legacy_overlay  # noqa: E402
from layering import CHARACTERS, warp  # noqa: E402
import overlays  # noqa: E402

WORK = ROOT / "build/art/overlay"
# 核准當時的結果。重跑只寫到建置目錄，不覆寫。
EVIDENCE = IMAGES_ROOT.parent / "art-opt-003"
OUT = WORK / "evidence"
# 眉毛上移、眼睛高度倍率、嘴角上揚、嘴部高度倍率。
FACES = {"smile": (0.5, 0.95, 2, 1), "happy": (1.5, 0.8, 3, 1.25), "confident": (-1, 0.9, 1.5, 1), "determined": (-2, 0.9, 0, 0.95),
         "tired": (-1.5, 0.6, -1, 0.95), "disappointed": (1, 0.75, -3, 0.95), "troubled": (2, 0.95, -2, 0.9), "surprised": (4, 1.25, 0, 1.5)}
VIEWS = ("full720", "bust720", "bust1440")
BACKGROUNDS = ("white", "black", "riverside", "theatre")
MARGIN = 16
# 場景變暗時的色調。只混合臉而沒有套用色調，臉會比身體亮。
DIM = [0.55, 0.6, 0.8]
STARTED = time.monotonic()
# 實驗貼圖只取頭部附近。位置與大小都是 128 的倍數，因此前七層 mipmap 與整張立繪完全相同，匯入卻快很多。
REGION = [384, 0, 512, 512]
# 顯示結果的門檻，單位為色階。括號內是合格組合的最大值，以及最接近的反例。
DISPLAY_LIMITS = {
    # A。臉部附近的 PSNR 下限與透明度差的上限，與 ART-OPT-002 的測試相同。反例是品質 0.90。
    "face_psnr": 40.0, "alpha": 0,
    # B。無損立繪（2，反例 12）與品質 95 的立繪（3，反例 12）。後者多出的 1 階來自無損的臉與有損的立繪在羽化帶混合。
    "recomposition_lossless": 2, "recomposition_q95": 4,
    # C 的邊界跳動（1.5，硬邊反例 6.7）與整體偏移（1.1，膚色差 3 階的反例 3.0）。
    "edge_jump": 2.0, "edge_offset": 1.8,
    # C 的切換閃動，看沒有改變的皮膚（使用普通覆蓋圖時 0，直接切回品質 95 的立繪時 27）。
    "switch": 2,
}
# 反例與應該抓到它的項目。只要有一種畫面超過門檻就算抓到，因為正式條件是每一種畫面都要通過。
CAUGHT_BY = {"shifted-1px": "B", "off-grid": "B", "alpha-border": "B", "ghost": "B", "hard-drift-6": "jump", "feather-drift-6": "offset", "feather-drift-3": "offset",
             "chroma-hard": "channel_jump", "chroma-feather": "channel_offset"}
# 紅升綠降。三個色版平均後互相抵銷，必須逐色版量才看得到。
CHROMA = (6, -6, 0)


def expression_of(body: np.ndarray, character: str, name: str, face: np.ndarray) -> np.ndarray:
    """模擬的完整表情圖。交付規格只允許臉部輪廓以內改變，位移若帶到旁邊的髮絲就還原。"""
    return np.where(face[..., None], warp(body, CHARACTERS[character], FACES[name]), body)


def drifted(full: np.ndarray, levels: int | tuple[int, int, int]) -> np.ndarray:
    """整張臉的色調偏移，模擬重新繪製後膚色不同。"""
    result = full.copy()
    result[..., :3] = np.clip(full[..., :3].astype(int) + levels, 0, 255)
    return result


def hard_patch(base: np.ndarray, full: np.ndarray, area: list[int]) -> np.ndarray:
    crop = overlays.region(area)
    return np.dstack([full[crop][..., :3], overlays.silhouette_masks(base[crop][..., 3])[0]])


def ghost_patch(base: np.ndarray, full: np.ndarray, area: list[int]) -> np.ndarray:
    """只有五官、周圍透明的錯誤做法，遮罩的不透明度跟著差異大小。"""
    crop = overlays.region(area)
    strength = np.clip(overlays.difference(base, full)[crop] * 3, 0, 255).astype(np.uint8)
    return np.dstack([full[crop][..., :3], np.minimum(strength, overlays.silhouette_masks(base[crop][..., 3])[1])])


def log(step: str) -> None:
    print(f"[{time.monotonic() - STARTED:5.0f} 秒] {step}", flush=True)


class Project:
    """獨立的 Godot 專案。圖片一律無損存檔，壓縮只發生在匯入。"""

    def __init__(self) -> None:
        self.folder = WORK / "project"
        self.folder.mkdir(parents=True)
        # 無損的強度 100 會讓每張覆蓋圖多花約 5 秒，99 的像素相同，只大 4%。
        self.encoder(6, 99.0)
        for script in ("expression_figure.gd", "render.gd"):
            shutil.copy(ROOT / "tools/art/prototype" / script, self.folder)

    def encoder(self, method: int, factor: float) -> None:
        (self.folder / "project.godot").write_text(PROJECT.format(name="overlay", method=method, factor=factor), encoding="utf-8")

    def save(self, name: str, pixels: np.ndarray, mode: int, fix_border: bool = True, quality: float = 0.95) -> str:
        path = self.folder / f"{name}.webp"
        Image.fromarray(pixels).save(path, "WEBP", lossless=True, quality=40, method=1, exact=True)
        parameters = {**current_parameters("mu"), "compress/mode": mode, "compress/lossy_quality": quality, "process/fix_alpha_border": str(fix_border).lower()}
        path.with_name(path.name + ".import").write_text(
            '[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\n\n' + "".join(f"{key}={value}\n" for key, value in parameters.items()), encoding="utf-8")
        return f"res://{name}.webp"

    def imported(self, name: str) -> np.ndarray:
        target = re.search(r'^path="res://([^"]+)"', (self.folder / f"{name}.webp.import").read_text(encoding="utf-8"), re.M)[1]
        return np.asarray(Image.open(io.BytesIO(ctex_payloads((self.folder / target).read_bytes())[0])).convert("RGBA"))

    def size(self, name: str) -> int:
        target = re.search(r'^path="res://([^"]+)"', (self.folder / f"{name}.webp.import").read_text(encoding="utf-8"), re.M)[1]
        return (self.folder / target).stat().st_size


def build() -> tuple[Project, list[dict], dict]:
    """建立全部圖片與繪製工作。回傳專案、工作清單與每位角色的資料。"""
    project, jobs, people = Project(), [], {}
    records = {next(iter(record["bodies"])).split("_")[1]: record for record in overlays.load_sets()["sets"]}
    for character in CHARACTERS:
        body = np.asarray(Image.open(ROOT / f"assets/art/characters/{character}/default/body.webp").convert("RGBA"))
        project.save(f"{character}_q95", body, LOSSY)
        project.save(f"{character}_q90", body, LOSSY, quality=0.90)
        area = records[character]["patch"]
        face = overlays.face_mask(records[character]["face"], body.shape[:2])
        full = {name: expression_of(body, character, name, face) for name in FACES} | {"neutral": body}
        patches = {name: legacy_overlay.build_patch(body, image, area, face) for name, image in full.items()}
        for name, patch in patches.items():
            project.save(f"{character}_patch_{name}", patch, LOSSLESS, fix_border=False)
        people[character] = {"base": body, "area": area, "face": face, "full": full, "patches": patches}
    log("產生立繪與覆蓋圖")
    # 立繪與覆蓋圖使用正式的編碼設定。之後的對照圖都是無損，強度不影響像素，改用最快的設定。
    # Godot 不會因為這項設定改變而重新匯入，因此前面的結果會保留。
    godot(project.folder, "--import")
    project.encoder(0, 0.0)
    log("匯入立繪與覆蓋圖")
    for scene in ("riverside", "theatre"):
        project.save(scene, np.asarray(Image.open(ROOT / f"assets/art/backgrounds/{scene}.webp").convert("RGB")), LOSSLESS)
    for character, person in people.items():
        base, area, head = person["base"], person["area"], overlays.region(REGION)
        person["q95"], person["q90"] = (project.imported(f"{character}_{quality}") for quality in ("q95", "q90"))
        shown = {"lossless": base, "q95": person["q95"]}
        project.save(f"{character}_lossless", base, LOSSLESS)
        for name, patch in person["patches"].items():
            for quality, pixels in shown.items():
                project.save(f"{character}_{quality}_baked_{name}", overlays.compose(pixels, patch, area)[head], LOSSLESS)
        for quality, pixels in shown.items():
            project.save(f"{character}_{quality}_head", pixels[head], LOSSLESS)
        surprised = person["full"]["surprised"]
        loose = [area[0] + 3, area[1] + 3, area[2] - 9, area[3] - 13]
        # 反例的名稱、覆蓋圖、範圍與匯入時是否修補透明邊緣。
        person["broken"] = {
            "shifted-1px": (person["patches"]["surprised"], [area[0] + 1, *area[1:]], False),
            "off-grid": (legacy_overlay.build_patch(base, surprised, loose), loose, False),
            "alpha-border": (person["patches"]["surprised"], area, True),
            "ghost": (ghost_patch(base, surprised, area), area, False),
            "hard-drift-6": (hard_patch(base, drifted(surprised, 6), area), area, False),
            "feather-drift-6": (legacy_overlay.build_patch(base, drifted(surprised, 6), area), area, False),
            "feather-drift-2": (legacy_overlay.build_patch(base, drifted(surprised, 2), area), area, False),
            "chroma-hard": (hard_patch(base, drifted(surprised, CHROMA), area), area, False),
            "chroma-feather": (legacy_overlay.build_patch(base, drifted(surprised, CHROMA), area), area, False),
            "feather-drift-3": (legacy_overlay.build_patch(base, drifted(surprised, 3), area), area, False),
        }
        for name, (patch, _, border) in person["broken"].items():
            project.save(f"{character}_broken_{name}", patch, LOSSLESS, fix_border=border)

        def job(kind: str, quality: str, view: str, background: str, figure: str, patch: str = "", where=area, opacity: float = 1.0, draw: str = "once", tint=(1, 1, 1),
                region=tuple(REGION)) -> None:
            jobs.append({"name": f"{character}-{quality}-{view}-{background}-{kind}", "figure": f"res://{character}_{figure}.webp",
                         "patch": f"res://{character}_{patch}.webp" if patch else "", "area": where, "window": area, "region": region, "view": view, "background": background, "opacity": opacity, "draw": draw, "tint": tint})

        for quality in shown:
            for view in VIEWS:
                for background in BACKGROUNDS:
                    job("plain", quality, view, background, f"{quality}_head")
                    for name in person["patches"]:
                        job(f"overlay_{name}", quality, view, background, f"{quality}_head", f"patch_{name}")
                        job(f"baked_{name}", quality, view, background, f"{quality}_baked_{name}")
                for name, (_, where, _) in person["broken"].items():
                    job(f"broken_{name}", quality, view, "theatre", f"{quality}_head", f"broken_{name}", where)
                # 對照：直接使用遊戲會用的整張匯入檔。
                whole = (0, 0, *overlays.CANVAS)
                job("real_plain", quality, view, "theatre", quality, region=whole)
                for name in person["patches"]:
                    job(f"real_{name}", quality, view, "theatre", quality, f"patch_{name}", region=whole)
        for view in VIEWS:
            for percent in (25, 50, 75):
                faded = {"opacity": percent / 100}
                job(f"overlay_fade{percent}", "q95", view, "riverside", "q95_head", "patch_surprised", **faded)
                job(f"twice_fade{percent}", "q95", view, "riverside", "q95_head", "patch_surprised", draw="twice", **faded)
                job(f"baked_fade{percent}", "q95", view, "riverside", "q95_baked_surprised", **faded)
            job("overlay_dim", "q95", view, "riverside", "q95_head", "patch_surprised", tint=DIM)
            job("baked_dim", "q95", view, "riverside", "q95_baked_surprised", tint=DIM)
    (project.folder / "jobs.json").write_text(json.dumps(jobs), encoding="utf-8")
    log("產生對照圖")
    godot(project.folder, "--import")
    log("匯入對照圖")
    return project, jobs, people


def shot(name: str) -> np.ndarray:
    return np.asarray(Image.open(WORK / "renders" / f"{name}.png").convert("RGB")).astype(np.int16)


def calm_mask(base: np.ndarray, full: np.ndarray) -> np.ndarray:
    """立繪上表情沒有改變、而且完全不透明的像素。"""
    return (overlays.difference(base, full) == 0) & (base[..., 3] == 255)


def quiet_skin(calm: np.ndarray, layout: list[float], shape: tuple[int, int]) -> np.ndarray:
    """把立繪上的遮罩換算到畫面。周圍也必須沒有改變，避免縮放時混入鄰近的五官。"""
    x, y, ratio = layout
    columns = ((np.arange(shape[1]) + 0.5 - x) / ratio).astype(int).clip(0, overlays.CANVAS[0] - 1)
    rows = ((np.arange(shape[0]) + 0.5 - y) / ratio).astype(int).clip(0, overlays.CANVAS[1] - 1)
    # 縮小顯示時，一個畫面像素會混入 mipmap 中多個立繪像素。
    reach = max(2, round(3.5 / ratio))
    shrunk = np.asarray(Image.fromarray(np.where(calm, 255, 0).astype(np.uint8)).filter(ImageFilter.MinFilter(2 * reach + 1)))
    return shrunk[rows][:, columns] == 255


def edge_segments(change: np.ndarray, calm: np.ndarray, ratio: float, inset: int = 0) -> list[tuple[int, int, np.ndarray, float]]:
    """邊界的每一段：第幾次旋轉、第幾段、跳動（相鄰兩行，保留正負號，不能量的位置為 0）與偏移（保留正負號）。

    change 是有表情減去普通的畫面。沿著邊界每 16 個立繪像素取一段平均，壓縮雜訊會互相抵銷，只留下成片的落差。
    跳動是平均後相鄰兩行的差，偏移是羽化帶內側的平均差。段的位置只由畫面大小決定，因此兩張畫面可以逐一位置比較。inset 是羽化由矩形邊緣往內移的距離，單位為立繪像素，量測範圍跟著移動而不加寬。
    """
    signal = change.astype(np.float64).mean(axis=-1)
    segment, feather, start_at = max(6, round(16 * ratio)), max(2, round(overlays.FEATHER * ratio)), round(inset * ratio)
    segments = []
    for turn in range(4):
        plane, valid = np.rot90(signal, turn), np.rot90(calm, turn)
        # 由畫面外緣往內看，涵蓋邊界外 4 像素到羽化帶內側。
        band = slice(MARGIN - 4, MARGIN + start_at + feather + max(3, feather // 2))
        for index, start in enumerate(range(MARGIN, plane.shape[0] - MARGIN - segment + 1, segment)):
            part, usable = plane[start:start + segment, band], valid[start:start + segment, band]
            enough = usable.sum(axis=0) >= max(4, segment * 0.6)
            if not enough.any():
                continue
            profile = np.where(usable, part, 0).sum(axis=0) / np.maximum(usable.sum(axis=0), 1)
            steps = np.where(enough[1:] & enough[:-1], np.diff(profile), 0.0)
            inner = enough.copy()
            inner[:4 + start_at + feather] = False
            segments.append((turn, index, steps, float(profile[inner].mean()) if inner.any() else 0.0))
    return segments


def edge_scores(change: np.ndarray, calm: np.ndarray, ratio: float, inset: int = 0) -> tuple[float, float]:
    """邊界的跳動與偏移，四個邊的每一段取最大值。"""
    segments = edge_segments(change, calm, ratio, inset)
    return max((float(np.abs(steps).max()) for *_, steps, _ in segments), default=0.0), max((abs(offset) for *_, offset in segments), default=0.0)


def all_edge_scores(change: np.ndarray, calm: np.ndarray, ratio: float, inset: int = 0) -> tuple[float, float, float, float]:
    """跳動與偏移，先以三個色版的平均量，再逐色版量並取最大值。"""
    channels = [edge_scores(np.repeat(change[..., [index]], 3, axis=-1), calm, ratio, inset) for index in range(3)]
    return (*edge_scores(change, calm, ratio, inset), max(jump for jump, _ in channels), max(offset for _, offset in channels))


def score(task: tuple) -> dict:
    character, quality, view, calm, broken, layout = task
    prefix, result = f"{character}-{quality}-{view}", {"B": {}, "C": {}, "broken": {}, "fade": {}, "switch": {}}
    ratio = layout[2]
    names, skin = list(calm), {}
    for background in BACKGROUNDS:
        plain = shot(f"{prefix}-{background}-plain")
        for name in names:
            if name not in skin:
                skin[name] = quiet_skin(calm[name], layout, plain.shape[:2])
            overlay = shot(f"{prefix}-{background}-overlay_{name}")
            error = np.abs(overlay - shot(f"{prefix}-{background}-baked_{name}"))
            result["B"][f"{name}-{background}"] = [int(error.max()), float(error.mean())]
            result["C"][f"{name}-{background}"] = all_edge_scores(overlay - plain, skin[name], ratio)
    plain, baked = shot(f"{prefix}-theatre-plain"), shot(f"{prefix}-theatre-baked_surprised")
    for name in broken:
        overlay = shot(f"{prefix}-theatre-broken_{name}")
        jump, offset, channel_jump, channel_offset = all_edge_scores(overlay - plain, skin["surprised"], ratio)
        result["broken"][name] = {"B": int(np.abs(overlay - baked).max()), "jump": jump, "offset": offset, "channel_jump": channel_jump, "channel_offset": channel_offset}
    # 實際的匯入檔每一層 mipmap 各自壓縮，縮小顯示時與實驗貼圖不同，因此邊界另外以它量一次。
    real = shot(f"{prefix}-theatre-real_plain")
    result["real"] = {name: all_edge_scores(shot(f"{prefix}-theatre-real_{name}") - real, skin[name], ratio) for name in names}
    result["real_difference"] = int(np.abs(real - plain).max())
    if quality == "q95":
        for percent in (25, 50, 75):
            baked_fade = shot(f"{prefix}-riverside-baked_fade{percent}")
            result["fade"][percent] = {kind: int(np.abs(shot(f"{prefix}-riverside-{kind}_fade{percent}") - baked_fade).max()) for kind in ("overlay", "twice")}
        result["dim"] = int(np.abs(shot(f"{prefix}-riverside-overlay_dim") - shot(f"{prefix}-riverside-baked_dim")).max())
    # 切換表情時，沒有改變的皮膚閃動多少。普通表情直接用立繪，或也用一張無損的普通覆蓋圖。
    for name in names:
        if name != "neutral":
            face = shot(f"{prefix}-theatre-overlay_{name}")
            for kind, other in (("body", plain), ("patch", shot(f"{prefix}-theatre-overlay_neutral"))):
                moved = np.abs(face - other).max(axis=-1)[skin[name]]
                result["switch"][f"{name}-{kind}"] = [float(moved.mean()), float(np.percentile(moved, 99)), int(moved.max())]
    return result


def compression_error(person: dict, imported: str = "q95") -> dict:
    """A：只比較立繪本身，不含任何覆蓋圖。"""
    crop = overlays.region(person["area"])
    backdrop = Image.new("RGB", overlays.CANVAS[:2], (128, 128, 128))
    first, second = (over(Image.fromarray(person[name]), backdrop)[crop] for name in ("base", imported))
    values = compare_pixels(first, second)
    return {key: values[key] for key in ("psnr", "ssim", "max_difference")} | {"alpha": int(np.abs(person["base"][..., 3].astype(int) - person[imported][..., 3].astype(int)).max())}


def checked(character: str, person: dict, name: str) -> dict:
    """reverted_pixels 是模擬工具原本會動到、而被還原的輪廓以外像素。真正的交付圖若有這些改變會退件。"""
    check = legacy_overlay.check_expression(person["base"], person["full"][name], person["area"], person["face"])
    raw = warp(person["base"], CHARACTERS[character], FACES[name]) if name in FACES else person["base"]
    reverted = int((overlays.changed_pixels(person["base"], raw) & ~person["face"]).sum())
    return check.values | {"problems": [problem.code for problem in check.problems], "reverted_pixels": reverted}


def render() -> None:
    shutil.rmtree(WORK, ignore_errors=True)
    WORK.mkdir(parents=True)
    (ROOT / "build/.gdignore").touch()
    project, jobs, people = build()
    renders = WORK / "renders"
    renders.mkdir()
    run = subprocess.run(["xvfb-run", "-a", "-s", "-screen 0 640x480x24", str(GODOT), "--path", str(project.folder), "--audio-driver", "Dummy", "--rendering-driver",
                          "opengl3", "--script", "res://render.gd", "--", str(renders)], capture_output=True, text=True, timeout=600, check=False)
    if not (renders / "layout.json").exists() or re.search(r"^(SCRIPT |USER )?ERROR:", run.stdout + run.stderr, re.M):
        raise SystemExit(run.stdout[-3000:] + run.stderr[-3000:])
    log("繪製")
    sizes = {f"{character}-{name}": project.size(f"{character}_patch_{name}") for character, person in people.items() for name in person["patches"]}
    (WORK / "people.pickle").write_bytes(pickle.dumps((people, sizes, len(jobs))))


def main() -> None:
    """--score 只重新計分，沿用上一次的畫面。"""
    if "--score" not in sys.argv:
        render()
    renders = WORK / "renders"
    people, sizes, count = pickle.loads((WORK / "people.pickle").read_bytes())
    layout = json.loads((renders / "layout.json").read_text(encoding="utf-8"))
    calm = {character: {name: calm_mask(person["base"], full) for name, full in person["full"].items()} for character, person in people.items()}
    tasks = [(character, quality, view, calm[character], list(person["broken"]), layout[view]) for character, person in people.items() for quality in ("lossless", "q95") for view in VIEWS]
    with concurrent.futures.ProcessPoolExecutor(4) as pool:
        scores = {"-".join(task[:3]): result for task, result in zip(tasks, pool.map(score, tasks))}
    report = {
        "renders": count, "A": {character: compression_error(person) for character, person in people.items()},
        "A_broken": {character: compression_error(person, "q90") for character, person in people.items()}, "display": scores,
        "patch_bytes": sizes,
        "checks": {f"{character}-{name}": checked(character, person, name) for character, person in people.items() for name in person["patches"]}}
    log("計分")
    (WORK / "results.json").write_text(json.dumps(finite(report), ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    summarize(finite(report))
    pictures()
    if verdict(finite(report)):
        raise SystemExit(1)


def compression_passes(value: dict) -> bool:
    return float(value["psnr"]) >= DISPLAY_LIMITS["face_psnr"] and value["alpha"] <= DISPLAY_LIMITS["alpha"]


def verdict(report: dict) -> list[str]:
    """合格的組合必須全部符合，反例必須被指定的項目抓到。"""
    failures, caught = [], {name: 0.0 for name in CAUGHT_BY}
    limits = {"B": DISPLAY_LIMITS["recomposition_q95"], "jump": DISPLAY_LIMITS["edge_jump"], "offset": DISPLAY_LIMITS["edge_offset"],
              "channel_jump": DISPLAY_LIMITS["edge_jump"], "channel_offset": DISPLAY_LIMITS["edge_offset"]}
    for key, value in report["display"].items():
        quality = key.split("-")[1]
        rows = {f"recomposition_{quality}": [item[0] for item in value["B"].values()] + [item["overlay"] for item in value["fade"].values()] + [value.get("dim", 0)],
                "edge_jump": [item[0] for item in [*value["C"].values(), *value["real"].values()]], "edge_offset": [item[1] for item in [*value["C"].values(), *value["real"].values()]],
                "switch": [item[2] for name, item in value["switch"].items() if name.endswith("-patch")]}
        if quality == "lossless":
            # 逐色版只用無損立繪判斷。品質 95 的立繪有壓縮造成的色度誤差，會與覆蓋圖的色差混在一起，因此只列出數值。
            for name, index in (("edge_jump", 2), ("edge_offset", 3)):
                worst = max(item[index] for item in [*value["C"].values(), *value["real"].values()])
                failures += [f"{key} 逐色版 {name} {worst} 超過 {DISPLAY_LIMITS[name]}"] if worst > DISPLAY_LIMITS[name] else []
        failures += [f"{key} {name} {max(items)} 超過 {DISPLAY_LIMITS[name]}" for name, items in rows.items() if max(items) > DISPLAY_LIMITS[name]]
        for name, measure in CAUGHT_BY.items():
            if measure.startswith("channel") and quality != "lossless":
                continue
            caught[name] = max(caught[name], value["broken"][name][measure] / limits[measure])
        failures += [f"{key} 分兩次繪製沒有被抓到" for item in value["fade"].values() if item["twice"] <= DISPLAY_LIMITS["recomposition_q95"]]
        # 普通表情沒有覆蓋圖時，每一種畫面都應該看得出閃動。無損立繪沒有壓縮誤差，因此不適用。
        flicker = max(item[2] for name, item in value["switch"].items() if name.endswith("-body"))
        failures += [f"{key} 普通表情沒有覆蓋圖時沒有被抓到"] if quality == "q95" and flicker <= DISPLAY_LIMITS["switch"] else []
    failures += [f"{character} 的立繪壓縮超過門檻" for character, value in report["A"].items() if not compression_passes(value)]
    failures += [] if any(not compression_passes(value) for value in report["A_broken"].values()) else ["反例 品質 0.90 沒有被抓到"]
    failures += [f"{key} 的檢查 {value['problems']}" for key, value in report["checks"].items() if value["problems"]]
    return failures + [f"反例 {name} 沒有被抓到" for name, ratio in caught.items() if ratio <= 1]


def pictures() -> None:
    """證據圖。標題註明是模擬圖，避免被當成正式美術。"""
    def tile(name: str, heat_against: str = "") -> Image.Image:
        pixels = shot(name)
        if heat_against:
            pixels = heat(shot(heat_against).astype(np.uint8), pixels.astype(np.uint8))
        height, width = pixels.shape[:2]
        scale = min(TILE / width, TILE / height)
        canvas = Image.new("RGB", (TILE, TILE), (16, 22, 42))
        canvas.paste(Image.fromarray(pixels.astype(np.uint8)).resize((round(width * scale), round(height * scale)), Image.LANCZOS), (0, 0))
        return canvas

    rows = []
    for character, name in (("mu", "江沐禾"), ("yuan", "許知遠")):
        prefix = f"{character}-q95-bust720-theatre"
        baked = f"{prefix}-baked_surprised"
        good, broken = f"{prefix}-overlay_surprised", [f"{prefix}-broken_{kind}" for kind in ("ghost", "shifted-1px", "hard-drift-6")]
        rows.append((f"{name}　驚訝\n品質 95 立繪\n模擬圖\n非正式美術", [tile(baked), tile(good), *map(tile, broken)]))
        rows.append((f"與正確合成\n的差異\n（{HEAT_GAIN} 倍）", [tile(baked, baked), tile(good, baked), *[tile(item, baked) for item in broken]]))
    sheet(rows, ["正確合成", "著色器原型", "反例：五官穿透", "反例：偏移 1 像素", "反例：硬邊加色差"], OUT / "overlay-simulated.jpg")
    rows = [(f"{label}\n模擬圖\n非正式美術", [tile(f"{character}-q95-{view}-{background}-overlay_{expression}") for background in BACKGROUNDS])
            for label, character, view, expression in (("江沐禾　開心\n720p 全身", "mu", "full720", "happy"), ("江沐禾　開心\n720p 半身", "mu", "bust720", "happy"),
                                                       ("許知遠　為難\nS23 Ultra 半身", "yuan", "bust1440", "troubled"))]
    sheet(rows, ["白色", "黑色", "河岸", "劇場"], OUT / "scales-simulated.jpg")
    (OUT / "acceptance-results.json").write_text(json.dumps(json.loads((WORK / "results.json").read_text(encoding="utf-8")), ensure_ascii=False, separators=(",", ":")) + "\n", encoding="utf-8")


def summarize(report: dict) -> None:
    print("繪製", report["renders"], "張。A 壓縮", report["A"], "反例", report["A_broken"], "變暗", {key: value["dim"] for key, value in report["display"].items() if "dim" in value})
    for quality in ("lossless", "q95"):
        parts = {key: value for key, value in report["display"].items() if f"-{quality}-" in key}
        for view in VIEWS:
            rows = [value for key, value in parts.items() if key.endswith(view)]
            print(f"{quality:<9}{view:<9} B 最大 {max(item[0] for row in rows for item in row['B'].values())}"
                  f"　C 跳動 {max(item[0] for row in rows for item in row['C'].values()):.2f}　偏移 {max(item[1] for row in rows for item in row['C'].values()):.2f}"
                  + "　切換(立繪/覆蓋圖) " + " / ".join(f"平均 {max(value[0] for row in rows for name, value in row['switch'].items() if name.endswith(kind)):.2f}、最大 "
                                                   f"{max(value[2] for row in rows for name, value in row['switch'].items() if name.endswith(kind))}" for kind in ("body", "patch")))
    for name in next(iter(report["display"].values()))["broken"]:
        print(f"反例 {name:<16}" + "　".join(
            f"{quality}/{view} B {min(value['broken'][name]['B'] for key, value in report['display'].items() if key.endswith(f'{quality}-{view}'))}"
            f" 跳動 {min(value['broken'][name]['jump'] for key, value in report['display'].items() if key.endswith(f'{quality}-{view}')):.2f}"
            f" 偏移 {min(value['broken'][name]['offset'] for key, value in report['display'].items() if key.endswith(f'{quality}-{view}')):.2f}" for quality in ("lossless", "q95") for view in VIEWS))
    for key, value in report["display"].items():
        print(f"正式匯入檔 {key:<22} 與實驗貼圖最大差 {value['real_difference']}　跳動 {max(item[0] for item in value['real'].values()):.2f}　偏移 {max(item[1] for item in value['real'].values()):.2f}")
    for quality in ("lossless", "q95"):
        rows = [item for key, value in report["display"].items() if f"-{quality}-" in key for item in [*value["C"].values(), *value["real"].values()]]
        print(f"逐色版 {quality} 跳動 {max(item[2] for item in rows):.2f}　偏移 {max(item[3] for item in rows):.2f}")
    print("間距", {key: value["clearance"] for key, value in report["checks"].items()})
    print("B 超過 2 的組合", sorted({(key, name.split("-")[0], item[0]) for key, value in report["display"].items() for name, item in value["B"].items() if item[0] > 2}))
    print("淡化", {key: value["fade"] for key, value in report["display"].items() if value["fade"]})
    print("容量 KiB", {key: round(value / 1024, 1) for key, value in report["patch_bytes"].items()})
    failures = verdict(report)
    print("驗收", "全部符合，反例全部抓到" if not failures else failures)
    print("檢查", {key: value["problems"] for key, value in report["checks"].items() if value["problems"]} or "模擬表情全部通過")


if __name__ == "__main__":
    main()
