#!/usr/bin/env python3
"""估算不同藝人數量的貼圖記憶體與 APK 容量，輸出 Markdown 表格。只用標準函式庫。

每張圖的大小以 texture_bytes 計算，與 Godot 量得的數值相同。單檔容量取自 docs/ART_COMPRESSION_REPORT.md 與
docs/CHARACTER_LAYERING_POC.md 的實測平均。人數、服裝與畫面組合是假設，因此結果一律是 ESTIMATED。
用法：python3 tools/art/memory_model.py
"""
from __future__ import annotations

from asset_formats import texture_bytes

MIB = 1024 * 1024
ROSTERS = (2, 10, 30, 50)
EXPRESSIONS, OUTFITS = 6, 3
BODY = texture_bytes(1136, 1704, "RGBA8", True)
BACKGROUND = texture_bytes(1672, 941, "RGB8", True)
PATCH = texture_bytes(160, 160, "RGBA8", True)
PORTRAIT_LARGE = texture_bytes(1024, 1024, "RGB8", True)
PORTRAIT_SMALL = texture_bytes(256, 256, "RGB8", True)
# 標題畫面扣掉背景後的貼圖用量：字型圖集、繪圖緩衝區與圖示。1280×720 軟體繪圖實測，高解析度螢幕會更大。
FIXED = 26808061 - BACKGROUND
# 匯入後的單檔平均位元組，江沐禾與許知遠各半。
BODY_LOSSLESS, BODY_95, PATCH_FILE = (1054346 + 782132) / 2, (391604 + 233396) / 2, (320608 + 301376) / 12
# 名單畫面同時看得到的列數，超出畫面的不載入。
VISIBLE = 8


def memory(artists: int) -> dict[str, float]:
    shown = min(artists, VISIBLE)
    return {
        "對話：1 背景＋1 立繪": FIXED + BACKGROUND + BODY,
        "對話：再加 1 張表情覆蓋圖": FIXED + BACKGROUND + BODY + PATCH,
        "換場瞬間：2 背景＋2 立繪": FIXED + 2 * BACKGROUND + 2 * BODY,
        "名單：全部藝人以全身圖裁頭像（現行做法）": FIXED + BACKGROUND + artists * BODY,
        "名單：全部藝人用 1024 頭像": FIXED + BACKGROUND + artists * PORTRAIT_LARGE,
        "名單：全部藝人用 256 頭像": FIXED + BACKGROUND + artists * PORTRAIT_SMALL,
        f"名單：只載入看得到的 {VISIBLE} 位，256 頭像": FIXED + BACKGROUND + shown * PORTRAIT_SMALL,
        "全部預先載入：每人 6 張整張表情": FIXED + BACKGROUND + artists * EXPRESSIONS * BODY,
        "全部預先載入：每人 1 立繪＋6 覆蓋圖": FIXED + BACKGROUND + artists * (BODY + EXPRESSIONS * PATCH),
    }


def capacity(artists: int) -> dict[str, float]:
    bodies = artists * OUTFITS
    return {
        "A 整張表情，無損（現行規格）": bodies * EXPRESSIONS * BODY_LOSSLESS,
        "A 整張表情，品質 95": bodies * EXPRESSIONS * BODY_95,
        "B 立繪無損＋無損覆蓋圖": bodies * (BODY_LOSSLESS + EXPRESSIONS * PATCH_FILE),
        "B 立繪品質 95＋無損覆蓋圖": bodies * (BODY_95 + EXPRESSIONS * PATCH_FILE),
        "B 同上，各套服裝共用覆蓋圖": bodies * BODY_95 + artists * EXPRESSIONS * PATCH_FILE,
    }


def table(title: str, rows) -> str:
    columns = [rows(artists) for artists in ROSTERS]
    lines = [f"|{title}|" + "|".join(f"{artists} 位" for artists in ROSTERS) + "|", "|---|" + "---:|" * len(ROSTERS)]
    lines += [f"|{name}|" + "|".join(f"{column[name] / MIB:,.0f} MiB" for column in columns) + "|" for name in columns[0]]
    return "\n".join(lines)


if __name__ == "__main__":
    print(table("貼圖記憶體（ESTIMATED）", memory))
    print()
    print(table(f"角色美術的 APK 容量，每人 {OUTFITS} 套服裝、{EXPRESSIONS} 種表情（ESTIMATED）", capacity))
