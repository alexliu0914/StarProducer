#!/usr/bin/env python3
"""展示原型的記憶體：五張背景全部載入後的用量，以及反覆切換會不會持續增加。ART-OPT-008A。

數值是**桌面模擬**。軟體繪圖把貼圖也放在一般記憶體，因此常駐記憶體比手機的組成不同，只用來看有沒有增加。手機 PENDING DEVICE VALIDATION。
先執行 tools/art/build_expression_demo.py 並匯入。需要 Xvfb 與專案的 Godot。
用法：python3 tools/art/experiments/demo_memory.py [--rounds 輪數] [--only 1280x720]，結果在 build/expression_demo/memory/
"""
from __future__ import annotations

import concurrent.futures
import json
import os
import pathlib
import re
import subprocess
import sys

sys.path[:0] = [str(pathlib.Path(__file__).resolve().parent), str(pathlib.Path(__file__).resolve().parents[1])]
import build_expression_demo as demo  # noqa: E402
from compression import GODOT, ROOT  # noqa: E402

PROJECT = ROOT / "build/expression_demo/project"
WORK = ROOT / "build/expression_demo/memory"
SCREENS = ("1280x720", "3088x1440")
# 四位各有立繪、普通與表情，加上五張背景。
TEXTURES = 4 * 3 + 5
# 前兩輪讓著色器、字型與引擎的緩衝就緒，之後不可再增加。
SETTLED = 2
# 引擎的統計陣列與字串會小幅來回，因此只容許固定的總量，不隨輪數放寬。
STATIC_ALLOWANCE = 4 * 1024
EXACT = {"texture": "貼圖記憶體", "resources": "資源數", "nodes": "節點數", "objects": "物件數", "textures": "已載入的圖片"}


def rounds_of(rows: list[dict]) -> list[dict]:
    return [row for row in rows if row["label"].endswith("輪")]


def verdict(rows: list[dict]) -> list[str]:
    """穩定之後的每一輪都不可比穩定時多。貼圖、資源、節點與物件必須完全相同。"""
    later = rounds_of(rows)[SETTLED - 1:]
    if len(later) < 5:
        return ["輪數太少，看不出是否持續增加"]
    first = later[0]
    failures = [f"{label}由 {first[name]} 變成 {max(row[name] for row in later)}" for name, label in EXACT.items() if any(row[name] != first[name] for row in later)]
    failures += [f"程式記憶體增加 {max(row['static'] for row in later) - first['static']} 位元組"] if max(row["static"] for row in later) - first["static"] > STATIC_ALLOWANCE else []
    failures += ["有沒有釋放的節點"] if any(row["orphans"] for row in rows) else []
    return failures + ([] if first["textures"] == TEXTURES else [f"應載入 {TEXTURES} 張圖，實際 {first['textures']} 張"])


def run(screen: str, rounds: int, project: pathlib.Path = PROJECT) -> tuple[str, list[dict]]:
    folder = WORK / screen
    folder.mkdir(parents=True, exist_ok=True)
    output = folder / "samples.json"
    output.unlink(missing_ok=True)
    result = subprocess.run(["xvfb-run", "-a", "-s", f"-screen 0 {screen}x24", str(GODOT), "--path", str(project), "--audio-driver", "Dummy", "--rendering-driver", "opengl3", "--resolution", screen, "--script", str(demo.TEMPLATE / "memory.gd"), "--",
                             str(output), str(rounds)], capture_output=True, text=True, timeout=900, env={**os.environ, "XDG_DATA_HOME": str(folder / "home")}, check=False)
    if "完成" not in result.stdout or re.search(r"^(SCRIPT |USER )?ERROR:", result.stdout + result.stderr, re.M):
        raise SystemExit(result.stdout[-2000:] + result.stderr[-2000:])
    return screen, [json.loads(line) for line in output.read_text(encoding="utf-8").splitlines()]


def main() -> int:
    rounds = int(sys.argv[sys.argv.index("--rounds") + 1]) if "--rounds" in sys.argv else 12
    screens = [screen for screen in SCREENS if "--only" not in sys.argv or screen == sys.argv[sys.argv.index("--only") + 1]]
    with concurrent.futures.ThreadPoolExecutor(2) as pool:
        results = dict(pool.map(lambda screen: run(screen, rounds), screens))
    failures = [f"{screen} {failure}" for screen, rows in results.items() for failure in verdict(rows)]
    (WORK / "results.json").write_text(json.dumps({"note": "桌面模擬。手機 PENDING DEVICE VALIDATION。", "samples": results, "failures": failures}, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    for screen, rows in results.items():
        print(screen)
        for row in rows:
            print(f"  {row['label']:<10} 貼圖 {row['texture'] / 1048576:7.2f} 顯示 {row['video'] / 1048576:7.2f} 程式 {row['static']:>10} 位元組 常駐 {row['resident'] / 1048576:7.1f} MiB　物件 {row['objects']} 資源 {row['resources']} 節點 {row['nodes']}")
    print("\n".join(failures) if failures else "穩定之後沒有增加（桌面模擬）")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
