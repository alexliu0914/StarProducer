#!/usr/bin/env python3
"""組出表情展示原型的獨立 Godot 專案。只收 materials.json 列出、而且正式核准的表情。需要 Pillow 與 numpy。

每一張都會重新執行正式驗收，搭配 docs/images/<批次>/reviews.json 必須是核准，否則不產生專案。立繪、覆蓋圖與定位都由正式工具取得。
只讀取交付圖與遊戲素材。結果放在 build/，不提交到版本庫，也不進正式遊戲。
用法：python3 tools/art/build_expression_demo.py --archive 美術分支解出的目錄 [--output build/expression_demo/project]
結束碼：0 完成，3 有任何一項不符，沒有產生專案。
"""
from __future__ import annotations

import argparse
import concurrent.futures
import hashlib
import json
import os
import pathlib
import shutil
import subprocess
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parents[2]
sys.path.insert(0, str(pathlib.Path(__file__).resolve().parent))
TEMPLATE = ROOT / "tools/prototypes/expression_demo"
MATERIALS = TEMPLATE / "materials.json"
FIGURE = ROOT / "tools/art/prototype/expression_figure.gd"
FONT = ROOT / "assets/fonts/NotoSansTC-Regular.otf"
LICENSE = ROOT / "assets/fonts/OFL.txt"
# 展示用的背景。前三個是純色，其餘是遊戲的正式背景。
PLAIN = [["white", "淺色", "#f2efe8"], ["black", "深色", "#0c0e16"], ["grey", "中灰", "#808080"]]
SCENES = [["city_map", "城市"], ["office", "辦公室"], ["riverside", "河岸"], ["theatre", "劇場"], ["title", "標題"]]
SOURCES = ("project.godot", "export_presets.cfg", "icon.svg", "demo.tscn", "demo.gd", "figure_pane.gd")
# 引擎固定產生的檔案，不含任何素材。
ENGINE_FILES = {"project.binary", "assets.sparsepck", "_cl_", ".godot/uid_cache.bin", ".godot/global_script_class_cache.cfg", ".godot/extension_list.cfg"}
# 已登記立繪的臉部高度，兩位相同。唐心妍與周以辰沿用，四位的顯示比例才一致。
FACE_HEIGHT = 0.0833


class NotApproved(ValueError):
    """素材沒有核准，或與核准的不同。"""


def materials() -> dict:
    return json.loads(MATERIALS.read_text(encoding="utf-8"))


def check_records(data: dict, root: pathlib.Path = ROOT) -> None:
    """只看登記與審核表，不需要圖片。四位藝人各一張，全部核准，校驗碼相同，每一項都是 OK。"""
    if data["schema"] != 1 or sorted(figure["character"] for figure in data["figures"]) != ["mu", "tang", "yuan", "zhou"]:
        raise NotApproved("materials.json 必須剛好是四位藝人各一張")
    for figure in data["figures"]:
        path = f"characters/{figure['character']}/default/{figure['expression']}.png"
        reviews = json.loads((root / "docs/images" / figure["batch"] / "reviews.json").read_text(encoding="utf-8"))["items"]
        record = reviews.get(path)
        if record is None or record["sha256"] != figure["sha256"] or record["status"] != "APPROVED" or not record["checks"] or set(record["checks"].values()) != {"OK"}:
            raise NotApproved(f"{figure['batch']} 的 {path} 沒有核准，或校驗碼與審核表不同")


def accepted_patches(figure: dict, archive: pathlib.Path, work: pathlib.Path) -> dict[str, pathlib.Path]:
    """重新執行正式驗收，回傳普通與這個表情的覆蓋圖。"""
    import accept_delivery

    batch = archive / figure["batch"]
    path = f"characters/{figure['character']}/default/{figure['expression']}.png"
    output = work / figure["batch"]
    report = accept_delivery.run(batch, output, reviews=ROOT / "docs/images" / figure["batch"] / "reviews.json", archive=archive, workers=1)
    if report["result"] != "accepted" or report["evidence"] != "REAL" or [(item["path"], item["sha256"], item["state"]) for item in report["items"]] != [(path, figure["sha256"], "accepted")]:
        raise NotApproved(f"{figure['batch']} 的正式驗收不是核准")
    body = f"{figure['character']}/default"
    folder = accept_delivery.overlay_folder(output, False, report["bodies"][body]["trial"]) / body
    return {name: folder / f"patch_{name}.webp" for name in ("neutral", figure["expression"])}


def face_of(outline: list[list[int]]) -> list[float]:
    """顯示用的臉部範圍，畫布比例。底邊是下巴，左右以臉部輪廓置中，與已登記的兩位相同。"""
    import overlays

    columns, bottom = [x for x, _ in outline], max(y for _, y in outline) / overlays.CANVAS[1]
    width = 0.102
    middle = (min(columns) + max(columns)) / 2 / overlays.CANVAS[0]
    return [round(middle - width / 2, 4), round(bottom - FACE_HEIGHT, 4), width, FACE_HEIGHT]


def body_of(character: str, archive: pathlib.Path) -> dict:
    """立繪的像素、覆蓋範圍、臉部輪廓與匯入品質。已登記的兩位必須與遊戲使用的檔案相同。"""
    import numpy as np
    from PIL import Image

    import delivery_checks as checks
    import overlays
    import trial_artists
    from check_art_budget import QUALITY, expected_import, load_budget

    sets, name = overlays.load_sets(), f"char_{character}_default_body"
    trials = {key: record for key, record in trial_artists.load().items() if key == f"{character}/default"}
    sets = sets | {"sets": sets["sets"] + [trial_artists.as_set(key, record, archive) for key, record in trials.items()]}
    body = checks.registered_bodies(sets)[name]
    canvas = checks.Prepared.load(body).canvas
    asset = f"assets/art/characters/{character}/default/body.webp"
    if (ROOT / asset).exists():
        # 完全透明處的顏色看不見，匯入時也會重新修補，因此不比較。
        used = np.asarray(Image.open(ROOT / asset).convert("RGBA"))
        if not np.array_equal(used[..., 3], canvas[..., 3]) or (used != canvas)[used[..., 3] > 0].any():
            raise NotApproved(f"{asset} 與核准的立繪不同")
        canvas = used
    budget = load_budget()
    quality = expected_import(asset, next(kind for kind in budget["kinds"] if kind["id"] == "character_body"), budget)[QUALITY]
    # 已登記的兩位使用美術清單的臉部範圍，與遊戲的 CharacterView 相同。
    listed = {record["id"]: record.get("face") for record in json.loads((ROOT / "data/art_manifest.json").read_text(encoding="utf-8"))["assets"]}
    return {"canvas": canvas, "patch": list(body.patch), "face": listed.get(name) or face_of([list(point) for point in body.face]), "quality": quality}


def write_import(path: pathlib.Path, changes: dict[str, object]) -> None:
    """沿用遊戲立繪的匯入設定，只改列出的項目。"""
    from compression import current_parameters

    parameters = {**current_parameters("mu"), **changes}
    path.with_name(path.name + ".import").write_text(
        '[remap]\n\nimporter="texture"\ntype="CompressedTexture2D"\n\n[params]\n\n' + "".join(f"{key}={value}\n" for key, value in parameters.items()), encoding="utf-8")


def commit() -> str:
    """寫在畫面上，用來分辨是哪一版。有尚未提交的修改時註明。"""
    found = subprocess.run(["git", "describe", "--always", "--dirty=（有未提交的修改）", "--exclude=*"], cwd=ROOT, capture_output=True, text=True, encoding="utf-8", check=False)
    return os.environ.get("DEMO_COMMIT", "")[:7] or found.stdout.strip() or "未知"


def build(archive: pathlib.Path, output: pathlib.Path) -> dict:
    from PIL import Image

    import delivery_checks as checks

    sys.path.insert(0, str(ROOT / "tools/art/experiments"))
    data = materials()
    check_records(data)
    if ROOT / "build" not in output.resolve().parents:
        raise NotApproved("只能輸出到 build/ 之內")
    roster = {record["id"]: record["label"] for record in checks.load_roster()["characters"]}
    labels = {"neutral": "普通", "smile": "微笑", "surprised": "驚訝", "determined": "堅定", "troubled": "為難"}
    with tempfile.TemporaryDirectory(prefix="demo-") as temporary, concurrent.futures.ProcessPoolExecutor(min(4, os.cpu_count() or 1)) as pool:
        waiting = [(pool.submit(accepted_patches, figure, archive, pathlib.Path(temporary)), pool.submit(body_of, figure["character"], archive)) for figure in data["figures"]]
        ready = [(figure, patches.result(), body.result()) for figure, (patches, body) in zip(data["figures"], waiting)]
        # 全部核准之後才開始寫入。
        shutil.rmtree(output, ignore_errors=True)
        (output / "art").mkdir(parents=True)
        (ROOT / "build/.gdignore").touch()
        for name in SOURCES:
            shutil.copy(TEMPLATE / name, output / name)
        shutil.copy(FIGURE, output / FIGURE.name)
        shutil.copy(FONT, output / "font.otf")
        shutil.copy(LICENSE, output / LICENSE.name)
        figures = []
        for figure, patches, body in ready:
            character = figure["character"]
            path = output / f"art/{character}_body.webp"
            Image.fromarray(body["canvas"]).save(path, "WEBP", lossless=True, quality=40, method=1, exact=True)
            write_import(path, {"compress/lossy_quality": body["quality"]})
            for name, source in patches.items():
                target = output / f"art/{character}_{name}.webp"
                shutil.copy(source, target)
                # 覆蓋圖無損，而且不修補透明邊緣，與正式的畫面驗收相同。
                write_import(target, {"compress/mode": 0, "process/fix_alpha_border": "false"})
            figures.append({"id": character, "name": roster[character], "expression": figure["expression"], "label": labels[figure["expression"]], "version": figure["version"], "batch": figure["batch"],
                            "sha256": figure["sha256"], "patch": body["patch"], "face": body["face"], "quality": body["quality"]})
    for name, _ in SCENES:
        shutil.copy(ROOT / f"assets/art/backgrounds/{name}.webp", output / f"art/{name}.webp")
        write_import(output / f"art/{name}.webp", {})
    import overlays

    description = {"schema": 1, "commit": commit(), "archive_commit": data["archive_commit"], "canvas": list(overlays.CANVAS), "pivot": list(overlays.FOOT), "figures": figures,
                   "backgrounds": [{"id": name, "label": label, "colour": colour} for name, label, colour in PLAIN] + [{"id": name, "label": label} for name, label in SCENES]}
    (output / "demo.json").write_text(json.dumps(description, ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    check_contents(output)
    return description


def expected_files() -> set[str]:
    """專案允許的全部檔案。多出任何一個都視為混入其他素材。"""
    art = [f"{figure['character']}_{kind}" for figure in materials()["figures"] for kind in ("body", "neutral", figure["expression"])] + [name for name, _ in SCENES]
    return {*SOURCES, FIGURE.name, "font.otf", LICENSE.name, "demo.json", *(f"art/{name}.webp" for name in art)}


def check_contents(project: pathlib.Path) -> None:
    generated = (".import", ".uid")
    found = {path.relative_to(project).as_posix() for path in project.rglob("*") if path.is_file() and ".godot" not in path.relative_to(project).parts and path.suffix not in generated}
    if found != expected_files():
        raise NotApproved(f"專案的檔案不符：{sorted(found ^ expected_files())}")


def check_package(package: pathlib.Path) -> list[str]:
    """匯出的 APK 或 PCK 內每一個遊戲檔案都必須來自允許的檔案，或是引擎固定產生的。回傳圖片與字型的來源。"""
    from packages import read_package

    contents, allowed = read_package(package.read_bytes()), expected_files()
    wrong, sources = [], set()
    for entry in contents.entries:
        if not entry.game or entry.path in ENGINE_FILES:
            continue
        # 腳本編譯後為 .gdc，並附 .remap；圖片與字型附 .import。
        source = entry.source.removesuffix(".remap").removesuffix(".import")
        wrong += [] if source in allowed else [entry.path]
        if entry.path.endswith((".ctex", ".fontdata")):
            sources.add(source)
    missing = {name for name in allowed if name.endswith((".webp", ".otf"))} - sources
    if wrong or missing or contents.problems:
        raise NotApproved(f"封裝內容不符。多出：{wrong}，缺少：{sorted(missing)}，{list(contents.problems)}")
    return sorted(sources)


def main(arguments: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="組出表情展示原型的獨立專案")
    parser.add_argument("--archive", type=pathlib.Path)
    parser.add_argument("--output", type=pathlib.Path, default=ROOT / "build/expression_demo/project")
    parser.add_argument("--check-package", type=pathlib.Path, help="只檢查匯出的 APK 或 PCK")
    options = parser.parse_args(arguments)
    try:
        if options.check_package:
            print("封裝內的圖片與字型：", *check_package(options.check_package), sep="\n  ")
            return 0
        if options.archive is None:
            parser.error("請以 --archive 指定美術分支解出的目錄")
        description = build(options.archive.resolve(), options.output.resolve())
    except (ValueError, OSError, KeyError) as error:
        print(f"沒有產生：{error}", file=sys.stderr)
        return 3
    for figure in description["figures"]:
        print(f"{figure['name']} {figure['label']} {figure['version']}（{figure['batch']}）核准，立繪品質 {figure['quality']}")
    print(f"專案：{options.output}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
