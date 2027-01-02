#!/usr/bin/env python3
"""展示原型的實際畫面驗收：以真實素材與電腦的 Godot 繪製，檢查切換有沒有閃動、殘影與臉部以外的變化。ART-OPT-008A。

素材是真實的（REAL），但畫面是**桌面模擬**，不是手機。手機一律 PENDING DEVICE VALIDATION。
壓縮、重組與接縫的數值由 real_acceptance.py 以既有門檻量測，這裡只看展示原型實際畫出來的畫面。
先執行 tools/art/build_expression_demo.py 並匯入。需要 Pillow、numpy、Xvfb 與專案的 Godot。
用法：python3 tools/art/experiments/demo_acceptance.py [--only 1280x720]，結果在 build/expression_demo/acceptance/
"""
from __future__ import annotations

import concurrent.futures
import json
import os
import pathlib
import re
import shutil
import subprocess
import sys

import numpy as np
from PIL import Image, ImageFilter

sys.path[:0] = [str(pathlib.Path(__file__).resolve().parent), str(pathlib.Path(__file__).resolve().parents[1])]
import build_expression_demo as demo  # noqa: E402
import overlays  # noqa: E402
from compression import GODOT, ROOT  # noqa: E402
from overlay_acceptance import DISPLAY_LIMITS  # noqa: E402

PROJECT = ROOT / "build/expression_demo/project"
WORK = ROOT / "build/expression_demo/acceptance"
CAPTURE = demo.TEMPLATE / "capture.gd"
# S23 Ultra 為 3088×1440。其餘是使用者指定的尺寸與常見比例。
SCREENS = ((1280, 720), (1600, 720), (1920, 1080), (2400, 1080), (3088, 1440))
# 與 figure_pane.gd 的 VIEWS 相同，由測試核對。
VIEWS = {"full": ((0.615, 0.825), 470 / 720), "bust": ((0.6137, 0.4391), 1620.6 / 720 * 0.0833), "face": ((0.62, 0.5), 0.6)}
# 自動交替時擷取的影格數與每格的時間。間隔 0.5 秒，因此會切換三次。
FRAMES, STEP = 16, 0.125


def figure_rect(view: str, screen: tuple[int, int], person: dict, pivot: list[float]) -> tuple[float, float, float]:
    """人物在螢幕上的左上角，以及立繪一個像素等於幾個螢幕像素。"""
    (x, y), zoom = VIEWS[view]
    height, reference, face = screen[1] * zoom, pivot, person["face"]
    if view != "full":
        height, reference = height / face[3], [face[0] + face[2] / 2, face[1] + face[3] / 2]
    if view == "face":
        height = min(height, screen[0] * 0.9 / face[2] * overlays.CANVAS[1] / overlays.CANVAS[0])
    ratio = height / overlays.CANVAS[1]
    return screen[0] * x - reference[0] * overlays.CANVAS[0] * ratio, screen[1] * y - reference[1] * height, ratio


def crop_of(view: str, screen: tuple[int, int], person: dict, pivot: list[float]) -> list[int]:
    """覆蓋範圍與周圍 40 個立繪像素。"""
    left, top, ratio = figure_rect(view, screen, person, pivot)
    x, y, width, height = person["patch"]
    x0, y0 = max(0, int(left + (x - 40) * ratio)), max(0, int(top + (y - 40) * ratio))
    x1, y1 = min(screen[0], int(left + (x + width + 40) * ratio) + 1), min(screen[1], int(top + (y + height + 40) * ratio) + 1)
    return [x0, y0, x1 - x0, y1 - y0]


def steps_of(screen: tuple[int, int], description: dict, chosen: str) -> list[dict]:
    steps = [{"name": "", "skip": True, "calls": [["show_interface", False], ["advance", 5.0]]}]
    for index, person in enumerate(description["figures"]):
        if person["id"] != chosen:
            continue
        for number, view in enumerate(VIEWS):
            crop = crop_of(view, screen, person, description["pivot"])
            for scene, background in enumerate(description["backgrounds"]):
                name = f"{person['id']}-{view}-{background['id']}"
                shot = lambda kind, *calls: steps.append({"name": f"{name}-{kind}", "crop": crop, "calls": list(calls)})
                shot("before", ["choose_background", scene], ["choose_framing", number], ["choose_person", index])
                # 切換之後的第一個影格，以及再下一個影格。兩者必須相同，否則就是閃動。
                shot("first", ["switch_expression"])
                shot("later")
                shot("back", ["switch_expression"])
            # 自動交替，逐影格擷取。
            steps.append({"name": "", "skip": True, "calls": [["choose_background", 6], ["choose_person", index], ["set_automatic", True], ["next_interval"], ["next_interval"]]})
            for frame in range(FRAMES):
                steps.append({"name": f"{person['id']}-{view}-auto-{frame:02d}", "crop": crop, "calls": [["advance", STEP]]})
            steps.append({"name": "", "skip": True, "calls": [["set_automatic", False], ["next_interval"]]})
    return steps


def allowed_area(view: str, screen: tuple[int, int], person: dict, pivot: list[float], outline: list[list[int]]) -> np.ndarray:
    """螢幕上可以改變的範圍：臉部輪廓，加上縮放濾鏡會影響到的寬度。"""
    left, top, ratio = figure_rect(view, screen, person, pivot)
    x, y, width, height = crop_of(view, screen, person, pivot)
    # 縮小時 mipmap 會混入周圍的像素，範圍依縮小的倍率放寬；放大時只有相鄰一個立繪像素。
    reach = 2 * max(1.0, 1 / ratio)
    mask = Image.fromarray(overlays.face_mask(outline, overlays.CANVAS[::-1])).convert("L").filter(ImageFilter.MaxFilter(2 * int(np.ceil(reach)) + 1))
    columns = ((np.arange(width) + 0.5 + x - left) / ratio).astype(int).clip(0, overlays.CANVAS[0] - 1)
    rows = ((np.arange(height) + 0.5 + y - top) / ratio).astype(int).clip(0, overlays.CANVAS[1] - 1)
    return np.asarray(mask)[rows][:, columns] > 0


def difference(first: np.ndarray, second: np.ndarray) -> np.ndarray:
    return np.abs(first.astype(int) - second).max(axis=-1)


def check_pair(before: np.ndarray, first: np.ndarray, later: np.ndarray, back: np.ndarray, allowed: np.ndarray) -> tuple[list[str], dict]:
    """一次切換。回傳不符的項目與數值。"""
    moved = difference(before, first)
    values = {"outside": int(moved[~allowed].max(initial=0)), "outside_pixels": int((~allowed).sum()), "face_mean": round(float(moved[allowed].mean()), 2), "changed": int((moved > overlays.CHANGED).sum())}
    wrong = [] if np.array_equal(first, later) else ["切換後的第一個影格與下一個不同（閃動）"]
    wrong += [] if np.array_equal(before, back) else ["切回普通後與切換前不同（殘影）"]
    wrong += [f"臉部以外改變 {values['outside']} 階，上限 {DISPLAY_LIMITS['switch']}"] if values["outside"] > DISPLAY_LIMITS["switch"] else []
    wrong += [] if values["changed"] else ["切換後畫面沒有改變"]
    # 範圍算錯時，每一項都會是 0 而看似通過。
    wrong += [] if values["outside_pixels"] > 0.3 * allowed.size and allowed.sum() > 100 else ["臉部以外的量測範圍不合理"]
    return wrong, values


def check_sequence(frames: list[np.ndarray], neutral: np.ndarray, other: np.ndarray) -> list[str]:
    """自動交替的每一個影格都必須完全等於普通或表情，而且依照時間切換。"""
    kinds = ["普通" if np.array_equal(frame, neutral) else "表情" if np.array_equal(frame, other) else "其他" for frame in frames]
    wrong = [f"第 {index} 個影格不是普通也不是表情（閃動）" for index, kind in enumerate(kinds) if kind == "其他"]
    every = round(0.5 / STEP)
    expected = ["表情" if (index + 1) // every % 2 else "普通" for index in range(len(frames))]
    return wrong + ([] if kinds == expected or wrong else [f"切換的時間不對：{kinds}"])


def picture(folder: pathlib.Path, name: str) -> np.ndarray:
    return np.asarray(Image.open(folder / f"{name}.png").convert("RGB"))


def outlines() -> dict[str, list[list[int]]]:
    from edge_acceptance import PROPOSALS

    found = {record["id"].removesuffix("_default"): record["face"] for record in overlays.load_sets()["sets"]}
    for name, record in json.loads(PROPOSALS.read_text(encoding="utf-8"))["bodies"].items():
        x, y = (round(size * ratio) - at for size, ratio, at in zip(overlays.CANVAS, overlays.FOOT, record["foot"]))
        found[name.split("/")[0]] = [[px + x, py + y] for px, py in record["face"]]
    return found


def run(task: tuple[tuple[int, int], str]) -> tuple[str, dict]:
    """擷取並檢查一種螢幕、一位藝人。"""
    screen, character = task
    label = f"{screen[0]}x{screen[1]}"
    folder = WORK / label / character
    shutil.rmtree(folder, ignore_errors=True)
    folder.mkdir(parents=True)
    description = json.loads((PROJECT / "demo.json").read_text(encoding="utf-8"))
    (folder / "steps.json").write_text(json.dumps(steps_of(screen, description, character)), encoding="utf-8")
    result = subprocess.run(["xvfb-run", "-a", "-s", f"-screen 0 {label}x24", str(GODOT), "--path", str(PROJECT), "--audio-driver", "Dummy", "--rendering-driver", "opengl3", "--resolution", label, "--script", str(CAPTURE), "--",
                             str(folder / "steps.json"), str(folder)], capture_output=True, text=True, timeout=900, env={**os.environ, "XDG_DATA_HOME": str(folder / "home")}, check=False)
    if "完成" not in result.stdout or re.search(r"^(SCRIPT |USER )?ERROR:", result.stdout + result.stderr, re.M):
        raise SystemExit(result.stdout[-2000:] + result.stderr[-2000:])
    person, failures, rows = next(figure for figure in description["figures"] if figure["id"] == character), [], {}
    for view in VIEWS:
        allowed = allowed_area(view, screen, person, description["pivot"], outlines()[character])
        for background in description["backgrounds"]:
            name = f"{character}-{view}-{background['id']}"
            wrong, values = check_pair(*(picture(folder, f"{name}-{kind}") for kind in ("before", "first", "later", "back")), allowed)
            failures += [f"{label} {name} {item}" for item in wrong]
            rows[name] = values
        frames = [picture(folder, f"{character}-{view}-auto-{frame:02d}") for frame in range(FRAMES)]
        failures += [f"{label} {character}-{view} {item}" for item in check_sequence(frames, picture(folder, f"{character}-{view}-theatre-before"), picture(folder, f"{character}-{view}-theatre-first"))]
    return label, {"pictures": rows, "sequences": len(VIEWS), "failures": failures}


def main() -> int:
    wanted = [screen for screen in SCREENS if "--only" not in sys.argv or f"{screen[0]}x{screen[1]}" == sys.argv[sys.argv.index("--only") + 1]]
    results = {}
    # 大的畫面先執行。每一個程序自己開一個 Godot，數量不超過處理器核心數。
    tasks = [(screen, figure["character"]) for screen in reversed(wanted) for figure in demo.materials()["figures"]]
    with concurrent.futures.ProcessPoolExecutor(min(4, os.cpu_count() or 1)) as pool:
        for label, found in pool.map(run, tasks):
            whole = results.setdefault(label, {"pictures": {}, "sequences": 0, "failures": []})
            whole["pictures"] |= found["pictures"]
            whole["sequences"] += found["sequences"]
            whole["failures"] += found["failures"]
    failures = [item for result in results.values() for item in result["failures"]]
    report = {"note": "素材是真實的（REAL），畫面是桌面模擬，不是手機。手機 PENDING DEVICE VALIDATION。", "limits": {"outside": DISPLAY_LIMITS["switch"]}, "figures": {figure["character"]: figure["sha256"] for figure in demo.materials()["figures"]},
              "screens": results, "failures": failures}
    WORK.mkdir(parents=True, exist_ok=True)
    (WORK / "results.json").write_text(json.dumps(report, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    for label, result in results.items():
        worst = max(values["outside"] for values in result["pictures"].values())
        print(f"{label} 切換 {len(result['pictures'])} 組、自動交替 {result['sequences']} 組，臉部以外最多改變 {worst} 階，不符 {len(result['failures'])} 項")
    print("\n".join(failures[:40]) if failures else "全部符合（桌面模擬）")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
