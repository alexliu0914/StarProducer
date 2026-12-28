#!/usr/bin/env python3
"""由 docs/COURSE_BALANCE_DATA.csv 產生 docs/COURSE_BALANCE.md 的比較表。

用法：build_balance_report.py [--check]
採用的理由寫在 docs/COURSE_SYSTEM.md。--check 只確認文件與資料一致。
"""
import csv
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
RULES = {"A": "A 不限制", "B": "B 每週最多 3 堂", "C": "C 遞減", "D": "D 較強的遞減", "E": "E 另外提出"}
ARTISTS = {"mu": "江沐禾", "yuan": "許知遠"}
KITS = {"none": "無天賦", "core": "只有核心", "typical": "一般組合", "legend": "傳奇組合", "negative": "核心加慢熱"}
PICKS = {"basic": "只上基礎", "highest": "最高等級", "mixed": "各半"}
WEEKS = ["v4", "v12", "v26", "v52", "v104", "v156"]
GOALS = ["w400", "w600", "w700", "w850", "w900", "w950"]
TARGETS = {"v4": (400, 480), "v12": (550, 650), "v26": (700, 800), "v52": (850, 900), "v104": (900, 950)}
TEXTS = {"artist", "focus", "kit", "pick", "rule"}

with (ROOT / "docs/COURSE_BALANCE_DATA.csv").open() as source:
    ROWS = [{key: value if key in TEXTS else (int(value) if value else None) for key, value in row.items()} for row in csv.DictReader(source)]
INDEX = {tuple(row[key] for key in ("artist", "focus", "share", "kit", "lessons", "pick", "rule", "budget", "shifts", "careful")): row for row in ROWS}
OFFICIAL = [row for row in ROWS if row["rule"] == "O"]
ROWS = [row for row in ROWS if row["rule"] != "O"]
BUSINESS = [row for row in ROWS if row["focus"] != "formula"]
lines: list[str] = []


def find(artist="mu", focus="main", share=70, kit="core", lessons=6, pick="highest", rule="A", budget=0, shifts=6, careful=1) -> dict:
    return INDEX[(artist, focus, share, kit, lessons, pick, rule, budget, shifts, careful)]


def table(header: list[str], body: list[list]) -> None:
    lines.append("|" + "|".join(header) + "|")
    lines.append("|" + "---|" * len(header))
    lines.extend("|" + "|".join(str(cell) for cell in row) + "|" for row in body)
    lines.append("")


def week(value: int | None) -> str:
    return str(value) if value else "—"


def money(value: int | None) -> str:
    return f"{value:,}" if value is not None else "—"


def fits(row: dict) -> str:
    """每個檢查週是否落在參考目標內。"""
    return "".join("○" if low <= row[key] <= high else ("↑" if row[key] > high else "↓") for key, (low, high) in TARGETS.items())


def lessons_name(count: int) -> str:
    return "極限（12 堂）" if count == 12 else f"{count} 堂"


lines += ["# 培訓平衡的候選方案比較", "",
          "由 `tools/simulate_balance.sh` 產生，請重新執行工具而不是修改這份文件。全部數據見 [COURSE_BALANCE_DATA.csv](COURSE_BALANCE_DATA.csv)，採用的理由見 [COURSE_SYSTEM](COURSE_SYSTEM.md) 的「採用方案 B 的理由」。", "",
          "**2026-12-28 專案擁有者決定採用方案 B，並暫不採用 E。** 正式規則見 [COURSE_SYSTEM](COURSE_SYSTEM.md) 的「每週堂數」。其他方案只存在於測試支援程式，不會匯出。", "",
          "@MATCH@", "",
          "|方案|內容|", "|---|---|",
          "|A|不限制，也就是採用 B 之前的規則|", "|**B，已採用**|同一項能力每週最多 3 堂，第 4 堂起改為免費休息|",
          "|C|第 1 到 3 堂 100%，第 4 堂 50%，第 5 堂 25%，第 6 堂起 10%|", "|D|第 1、2 堂 100%，第 3 堂 75%，第 4 堂 35%，第 5 堂 15%，第 6 堂起 5%|",
          "|E|**另外提出，不在原本的四個方案內。** 方案 B，加上能力 700 以上的效率由 25%、10%、5% 改為 15%、8%、4%|", "",
          "共同規則：次數依藝人、能力與週次獨立計算，不同等級共用，只計算真正執行的課程。C 與 D 的費用與疲勞不變。遞減百分比直接乘進訓練量，並把訓練量的單位細分為百分之一，因此沒有捨去。", "",
          "模擬條件：正式結算規則，開局 60,000 元，每週 6 份打工，疲勞達 50 就先休息，至少保留 16,000 元。能力取各自範圍的中間值，江沐禾歌藝 320、上限 940，許知遠演技 320、上限 950。"
          f"正式經營共 {len(BUSINESS):,} 種組合。控制資金的組合中破產 {sum(1 for row in BUSINESS if row['bankrupt'] and row['careful'])} 種，在疲勞 50 以上時上課 {sum(row['tired'] for row in BUSINESS)} 堂，因此主要的表格省略這兩欄。破產另外列在「不控制資金」。", ""]

lines += ["# 一、純數學模擬", "", "**不是正式遊玩結果。** 資金無限、從不疲勞、天賦倍率固定、上限 1000，主能力由 320 開始。每格為「26 週能力／第幾週到 900」。"]
table(["天賦倍率", "每週", "選課", *RULES.values()], [[f"{percent}%", f"{count} 堂", PICKS[pick], *(f"{(row := find(focus='formula', share=0, kit=str(percent), lessons=count, pick=pick, rule=rule, shifts=0))['v26']}／{week(row['w900'])}" for rule in RULES)]
      for percent in (100, 120, 180) for count in (2, 3, 4, 6) for pick in ("basic", "highest")])

lines += ["# 二、正式經營", "", "## 參考目標", "一般資質、主能力初始約 320、具有核心天賦的新人，正常培養時的比較目標：", ""]
table(["4 週", "12 週", "26 週", "52 週", "104 週"], [["～".join(map(str, TARGETS[key])) for key in TARGETS]])
lines += ["○ 為落在範圍內，↑ 為高於，↓ 為低於，依序為五個檢查週。", ""]
for artist in ARTISTS:
    lines += [f"## {ARTISTS[artist]}，公司 70%，只有核心天賦"]
    body = []
    for count in (2, 3, 4, 6, 12):
        for pick in PICKS:
            for rule in RULES:
                row = find(artist, lessons=count, pick=pick, rule=rule)
                body.append([lessons_name(count), PICKS[pick], rule, *(row[key] for key in WEEKS), fits(row), *(week(row[key]) for key in GOALS), money(row["fees900"]), money(row["cash156"])])
    table(["每週", "選課", "方案", "4 週", "12 週", "26 週", "52 週", "104 週", "156 週", "目標", "到 400", "到 600", "到 700", "到 850", "到 900", "到 950", "到 900 的費用", "156 週現金"], body)
for artist in ARTISTS:
    lines += [f"## {ARTISTS[artist]}，天賦差異", "公司 70%，每週 6 堂、最高等級。每格為「26 週能力／第幾週到 900／到 900 的費用」。"]
    table(["天賦", *RULES.values()], [[KITS[kit], *(f"{(row := find(artist, kit=kit, rule=rule))['v26']}／{week(row['w900'])}／{money(row['fees900'])}" for rule in RULES)] for kit in KITS])
lines += ["## 公司分成", "江沐禾，一般組合。每格為「第幾週到 900／到 900 的費用／156 週現金」。"]
table(["分成", "每週", "選課", *RULES.values()], [[f"{share}%", lessons_name(count), PICKS[pick], *(f"{week((row := find(share=share, kit='typical', lessons=count, pick=pick, rule=rule))['w900'])}／{money(row['fees900'])}／{money(row['cash156'])}" for rule in RULES)]
      for share in (50, 70, 85) for count, pick in ((2, "basic"), (3, "highest"), (6, "basic"), (6, "highest"))])
lines += ["## 單項、雙項與六維", "公司 70%，一般組合，最高等級，每週 6 堂。每格為「52 週主能力／52 週六項總和／156 週六項總和／第幾週主能力到 900」。雙項為兩項核心能力輪流。"]
table(["人物", "培養", *RULES.values()], [[ARTISTS[artist], name, *(f"{(row := find(artist, focus, kit='typical', rule=rule))['v52']}／{row['sum52']}／{row['sum156']}／{week(row['w900'])}" for rule in RULES)]
      for artist in ARTISTS for focus, name in (("main", "單項專精"), ("pair", "雙項"), ("all", "六維平均"))])

lines += ["## 不控制資金", "江沐禾與許知遠，一般組合，最高等級。排課時不管現金，付不起才改為休息。每格為「結果／52 週主能力／沒錢停課次數」。"]
table(["人物", "分成", "打工", "每週", *RULES.values()], [[ARTISTS[artist], f"{share}%", f"{shifts} 份", f"{count} 堂", *(f"{'第 ' + str(row['bankrupt']) + ' 週破產' if (row := find(artist, share=share, kit='typical', lessons=count, rule=rule, shifts=shifts, careful=0))['bankrupt'] else '撐過'}／{row['v52'] or '—'}／{row['stop_cash']}" for rule in RULES)]
      for artist in ARTISTS for share in (50, 70, 85) for shifts, count in ((6, 6), (4, 6), (2, 9))])

lines += ["## 每點成本", "江沐禾，公司 70%，只有核心天賦，由 320 到 900 平均每點花費。"]
table(["每週", "選課", *RULES.values()], [[lessons_name(count), PICKS[pick], *(f"{row['fees900'] / 580:.0f} 元" if (row := find(lessons=count, pick=pick, rule=rule))["fees900"] else "—" for rule in RULES)] for count in (2, 3, 4, 6, 12) for pick in PICKS])

lines += ["## 同一預算下最有效的組合", "公司 70%，一般組合，全部課程費用不超過預算，26 週後主能力最高的組合。同分時選費用較低、堂數較少的。"]
body = []
for artist in ARTISTS:
    for budget in (30000, 60000, 90000, 120000):
        cells = []
        for rule in RULES:
            options = [find(artist, kit="typical", lessons=count, pick=pick, rule=rule, budget=budget) for count in (2, 3, 4, 6, 12) for pick in PICKS]
            best = max(options, key=lambda row: (row["v26"], -row["fees"], -row["lessons"]))
            cells.append(f"{best['v26']}（{lessons_name(best['lessons'])}，{PICKS[best['pick']]}）")
        body.append([ARTISTS[artist], money(budget), *cells])
table(["人物", "預算", *RULES.values()], body)

lines += ["## 有沒有單一最佳玩法", "以江沐禾單項培養的 15 種組合（5 種堂數 × 3 種選課），比較到達 900 的週數與費用。「合理的選擇」是指沒有其他組合同時更快又更便宜。"]
body = []
for rule in RULES:
    options = [find(lessons=count, pick=pick, rule=rule) for count in (2, 3, 4, 6, 12) for pick in PICKS]
    options = [row for row in options if row["w900"]]
    good = {}
    for row in options:
        if not any((other["w900"] <= row["w900"] and other["fees900"] < row["fees900"]) or (other["w900"] < row["w900"] and other["fees900"] <= row["fees900"]) for other in options):
            good.setdefault((row["w900"], row["fees900"]), f"{lessons_name(row['lessons'])}{PICKS[row['pick']]}")
    fastest = min(options, key=lambda row: (row["w900"], row["fees900"], row["lessons"]))
    six = find(lessons=6, rule=rule)
    body.append([RULES[rule], len(good), "、".join(f"{name}（{key[0]} 週，{money(key[1])}）" for key, name in sorted(good.items())), f"{lessons_name(fastest['lessons'])}{PICKS[fastest['pick']]}", f"第 {six['w900']} 週，{money(six['fees900'])}"])
table(["方案", "合理的選擇", "內容", "最快", "每週 6 堂最高等級"], body)

# 正式結算與方案 B 當時的模擬是兩份獨立的程式，逐欄比較全部組合。
KEYS = ("artist", "focus", "share", "kit", "lessons", "pick", "rule", "budget", "shifts", "careful")
pairs = [(row, INDEX[tuple({**row, "rule": "B"}[key] for key in KEYS)]) for row in OFFICIAL]
different = [row for row, trial in pairs if any(row[key] != trial[key] for key in row if key not in ("rule", "stop_rule"))]
relabelled = [row for row, trial in pairs if row["stop_rule"] != trial["stop_rule"]]
match = (f"正式結算與方案 B 當時的模擬是兩份獨立的程式。以相同的 {len(OFFICIAL):,} 種正式經營組合比較，能力、到達週次、費用、現金與破產不同的有 {len(different)} 種。"
         f"另有 {len(relabelled)} 種只有超額停課的次數不同：到達潛力上限的那一週，正式規則優先記為「沒有成長空間」，當時的模擬則一律算超額，兩者都是免費休息。")
text = "\n".join(lines).strip().replace("@MATCH@", match) + "\n"
target = ROOT / "docs/COURSE_BALANCE.md"
if "--check" in sys.argv:
    if target.read_text() != text:
        sys.exit("docs/COURSE_BALANCE.md 與資料不同，請執行 tools/build_balance_report.py")
    print("平衡比較與資料一致")
else:
    target.write_text(text)
