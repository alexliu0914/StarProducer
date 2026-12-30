#!/usr/bin/env python3
"""找出一張立繪需要的匯入品質：由預設值開始量，臉部達到 40 dB 就停止。需要 Pillow、numpy 與專案的 Godot。

預設品質已經達標時一律使用預設值，不會往下找。只量測並列出 art_budget.json 要填的內容，不會自行修改設定，採用前要先核准。
臉部以覆蓋範圍計算，與 overlay_acceptance.py 的 A 項相同。
用法：python3 tools/art/body_quality.py zhou/default --archive 美術分支解出的目錄
結束碼：0 預設品質已達標，1 需要個別品質，2 匯入後超過容量目標，3 無法執行。
"""
from __future__ import annotations

import argparse
import json
import pathlib
import shutil
import sys

import numpy as np
from PIL import Image

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent / "experiments"))
import overlay_acceptance as study  # noqa: E402
import overlays  # noqa: E402
import trial_artists  # noqa: E402
from check_art_budget import FACE_DB, QUALITY, load_budget  # noqa: E402
from compression import LOSSY, ROOT, godot  # noqa: E402

WORK = ROOT / "build/art/quality"


class Project(study.Project):
    def __init__(self, folder: pathlib.Path) -> None:
        shutil.rmtree(folder, ignore_errors=True)
        folder.mkdir(parents=True)
        self.folder = folder
        self.encoder(6, 100.0)


def record_of(name: str, archive: pathlib.Path | None) -> dict:
    found = next((record for record in overlays.load_sets()["sets"] if trial_artists.body_id(name) in record["bodies"]), None)
    if found:
        return found
    trials = trial_artists.load()
    if name not in trials or archive is None:
        raise overlays.InvalidSets(f"{name} 沒有登記。核准試作的藝人要以 --archive 指定立繪的目錄")
    return trial_artists.as_set(name, trials[name], archive)


def search(measure, default: int) -> dict[str, dict]:
    """由預設品質往上，每次 0.01，達標就停止。measure 回傳 psnr、alpha 與 kib。"""
    found = {}
    for step in range(default, 101):
        found[f"{step / 100:.2f}"] = value = measure(step / 100)
        if value["psnr"] >= FACE_DB and value["alpha"] == 0:
            return found
    raise overlays.InvalidSets(f"最高品質的臉部仍未達 {FACE_DB:g} dB，必須重畫或重新評估")


def main(arguments: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="找出立繪需要的匯入品質")
    parser.add_argument("body")
    parser.add_argument("--archive", type=pathlib.Path)
    options = parser.parse_args(arguments)
    kind = next(kind for kind in load_budget()["kinds"] if kind["id"] == "character_body")
    try:
        record = record_of(options.body, options.archive)
        entry = record["bodies"][trial_artists.body_id(options.body)]
        with Image.open(ROOT / entry["reference"]) as image:
            base = overlays.to_canvas(image, entry["foot"])
        project = Project(WORK / options.body.replace("/", "-"))
        (ROOT / "build/.gdignore").touch()

        def measure(quality: float) -> dict:
            name = f"q{round(quality * 100)}"
            project.save(name, base, LOSSY, quality=quality)
            godot(project.folder, "--import")
            error = study.compression_error({"base": base, "area": record["patch"], name: project.imported(name)}, name)
            print(f"品質 {quality:.2f}：臉部 {error['psnr']:.2f} dB，匯入後 {project.size(name) / 1024:.0f} KiB", flush=True)
            return error | {"kib": round(project.size(name) / 1024, 1)}

        found = search(measure, round(kind["import"][QUALITY] * 100))
    except (overlays.InvalidSets, OSError) as error:
        print(f"無法量測：{error}", file=sys.stderr)
        return 3
    quality, last = list(found.items())[-1]
    if len(found) == 1:
        print(f"預設品質 {quality} 已達標，不需要也不可以另外指定")
    else:
        print("需要個別品質。核准後填入 art_budget.json 的 body_quality：")
        print(json.dumps({"quality": float(quality), "face_db": {key: round(float(np.floor(value["psnr"] * 1000) / 1000), 3) for key, value in found.items()}}, ensure_ascii=False))
    if last["kib"] > kind["max_kib"]:
        print(f"匯入後 {last['kib']} KiB，超過 {kind['max_kib']} KiB 的目標，由專案擁有者決定")
        return 2
    return 0 if len(found) == 1 else 1


if __name__ == "__main__":
    sys.exit(main())
