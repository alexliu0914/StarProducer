#!/usr/bin/env python3
"""核准試作的藝人走完正式驗收流程：真實的立繪加上模擬表情。需要 Pillow 與 numpy，約一分鐘。

全規模演練的唐心妍與周以辰以另外兩位翻轉代替，臉型不同，測不到真正的側臉，因此另外以核准的 V4 與 V1 執行。
立繪是真實素材（REAL），表情是位移產生的**模擬圖**（SIMULATED）。結果只會是「模擬」，不代表任何正式表情通過驗收。
用法：python3 tools/art/experiments/trial_rehearsal.py 美術分支解出的目錄，結果在 docs/images/art-opt-006/trial-results.json
"""
from __future__ import annotations

import hashlib
import json
import pathlib
import shutil
import sys

import numpy as np
from PIL import Image

sys.path[:0] = [str(pathlib.Path(__file__).resolve().parent), str(pathlib.Path(__file__).resolve().parents[1])]
import accept_delivery  # noqa: E402
import delivery_checks as checks  # noqa: E402
import ghost_inventory  # noqa: E402
import overlays  # noqa: E402

WORK = checks.ROOT / "build/art/trial"
OUT = checks.ROOT / "docs/images/art-opt-006"
# 名稱: (每位藝人交付的表情與變形, 預期的結果)。唐心妍只核准 troubled，其餘必須退件。唐心妍的側臉與周以辰的眼鏡都要由人逐項確認。
BATCHES = {
    "只改臉部": ({"tang": {"troubled": None}, "zhou": dict.fromkeys(overlays.EXPRESSIONS[1:])}, {"tang": {"troubled": "review"}, "zhou": dict.fromkeys(overlays.EXPRESSIONS[1:], "review")}),
    "整張平移 5 像素": ({"tang": {"troubled": "shift"}, "zhou": {"troubled": "shift", "surprised": "shift"}}, {"tang": {"troubled": "review"}, "zhou": {"troubled": "review", "surprised": "review"}}),
    "平移、縮小與旋轉": ({"tang": {"troubled": "combined"}}, {"tang": {"troubled": "review"}}),
    "還沒有核准的表情": ({"tang": {"smile": None, "surprised": None}}, {"tang": {"smile": "reject", "surprised": "reject"}}),
}


def picture(character: str, expression: str, move: str | None, archive: pathlib.Path) -> np.ndarray:
    _, _, delivery, truth, *_ = ghost_inventory.prepare(("grid", character, expression, archive, move or "shift"))
    return delivery if move else truth


def main() -> int:
    archive = pathlib.Path(sys.argv[1]).resolve()
    shutil.rmtree(WORK, ignore_errors=True)
    (checks.ROOT / "build").mkdir(exist_ok=True)
    (checks.ROOT / "build/.gdignore").touch()
    results, wrong = {}, []
    for number, (label, (pictures, expected)) in enumerate(BATCHES.items()):
        batch, sums = WORK / f"batch-{number}", []
        for character, chosen in pictures.items():
            for expression, move in chosen.items():
                path = batch / f"characters/{character}/default/{expression}.png"
                path.parent.mkdir(parents=True, exist_ok=True)
                Image.fromarray(picture(character, expression, move, archive)).save(path, compress_level=1)
                sums.append(f"{hashlib.sha256(path.read_bytes()).hexdigest()}  {path.relative_to(batch).as_posix()}\n")
        (batch / "SHA256SUMS").write_text("".join(sums), encoding="utf-8")
        (batch / "delivery.json").write_text(json.dumps({"simulated": True, "note": label}, ensure_ascii=False), encoding="utf-8")
        report = accept_delivery.run(batch, WORK / f"result-{number}", archive=archive)
        rows = {}
        for item in report["items"]:
            character = item["body"].split("/")[0]
            values = item["values"]
            rows[f"{character}-{item['name']}"] = {"decision": item["decision"], "state": item["state"], "confirm": item["confirm"], "codes": sorted({note["code"] for note in item["notes"] if note["level"] != "info"}),
                                                   "ghost_after_alignment": values.get("alignment", {}).get("ghost", {}).get("pixels"), "recomposition": values.get("recomposition")}
            if item["decision"] != expected[character][item["name"]]:
                wrong.append(f"{label} {item['path']}：預期 {expected[character][item['name']]}，實際 {item['decision']}")
        results[label] = {"evidence": report["evidence"], "pictures": rows}
    summary = {"note": "立繪是核准的真實素材（REAL），表情與變形是模擬（SIMULATED）。真正的表情圖：NOT VERIFIED。", "batches": results, "unexpected": wrong}
    OUT.mkdir(parents=True, exist_ok=True)
    (OUT / "trial-results.json").write_text(json.dumps(accept_delivery.overlays_finite(summary), ensure_ascii=False, indent=1) + "\n", encoding="utf-8")
    for label, result in results.items():
        for name, row in result["pictures"].items():
            print(label, name, row["decision"], row["state"], "對齊後殘影", row["ghost_after_alignment"], row["recomposition"], *row["codes"])
    print("與預期不符：", "、".join(wrong) or "無")
    return 1 if wrong else 0


if __name__ == "__main__":
    sys.exit(main())
