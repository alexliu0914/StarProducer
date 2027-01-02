#!/usr/bin/env python3
"""四種方案的美術數量與容量試算。ART-OPT-009。

MEASURED：四張立繪與八張覆蓋圖匯入後的大小，以及九次真實交付。其餘都是推估。
用法：python3 tools/art/experiments/outfit_estimate.py
"""
from __future__ import annotations

import sys

OUTFITS, EXPRESSIONS = 3, 9
# 匯入後的位元組，Godot 4.7.2，取自 ART-OPT-008A 的展示內容包。立繪依江沐禾、許知遠、唐心妍、周以辰。
BODIES = (384520, 223874, 314494, 355840)
PATCHES = (69408, 69494, 62984, 62506, 52716, 52448, 69224, 69616)
# p14a 三張，p14b 到 p14g 各一張，其中四張正式核准。
DELIVERIES, APPROVALS = 9, 4
# 已經完成的 default 立繪與表情。
DONE = (4, 4)
PLANS = {"A": "每套獨立製作", "B": "直接共用檔案", "C": "局部轉移", "D": "固定頭部"}
# 每張表情必填的人工確認欄位，依江沐禾、許知遠、唐心妍、周以辰。未來的藝人以平均估算。
FIELDS = (5, 5, 10, 6)


def estimate(plan: str, artists: int) -> dict:
    """一種方案在這個規模需要多少美術。B 以能夠共用為前提，實際上不可行。"""
    extra = EXPRESSIONS - 1
    bodies, every = artists * OUTFITS, artists * OUTFITS * extra
    drawn = every if plan == "A" else artists * extra
    patches = artists * EXPRESSIONS * (1 if plan == "B" else OUTFITS)
    size = bodies * sum(BODIES) / len(BODIES) + patches * sum(PATCHES) / len(PATCHES)
    return {"bodies": bodies, "drawn": drawn, "derived": 0 if plan == "B" else every - drawn, "pictures": bodies + drawn, "patches": patches, "mib": round(size / 2**20, 1), "saved": round(1 - (bodies + drawn) / (bodies + every), 3),
            "deliveries": round(drawn * DELIVERIES / APPROVALS), "fields": round((drawn if plan == "B" else every) * sum(FIELDS) / len(FIELDS))}


def main() -> int:
    print(f"立繪平均 {sum(BODIES) / len(BODIES) / 1024:.0f} KiB，覆蓋圖平均 {sum(PATCHES) / len(PATCHES) / 1024:.0f} KiB，每張核准的表情平均交付 {DELIVERIES / APPROVALS:.2f} 次")
    for artists in (4, 8, 12):
        for plan, label in PLANS.items():
            row = estimate(plan, artists)
            print(f"{artists} 位 {plan} {label}：立繪 {row['bodies']}、要繪製的表情 {row['drawn']}、沿用或合成 {row['derived']}，原圖共 {row['pictures']}（少 {row['saved']:.0%}）；覆蓋圖 {row['patches']}，人物美術 {row['mib']} MiB；預估交付 {row['deliveries']} 次，必填欄位 {row['fields']}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
