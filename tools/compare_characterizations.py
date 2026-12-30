#!/usr/bin/env python3
"""比較兩份 tools/characterize_saves.sh 的輸出，用在改變存檔格式的時候。

用法：tools/compare_characterizations.py <修改前> <修改後>

純重構時兩份輸出應該逐位元組相同，直接比較即可。改變格式時，判定的名稱與錯誤訊息的文字會有預期的差異，
這支工具只看真正重要的事：每一項輸入是被接受還是被拒絕、接受後的狀態、接著玩到結束的結果與之後的亂數。
任何一項不同就失敗，並列出是哪一類。
"""
import collections
import sys

ACCEPTED = {"LOADED", "RECOVERED"}


def read(path):
    records = {}
    for line in open(path, encoding="utf-8"):
        fields = line.rstrip("\n").split("\t")
        if fields[0] == "樣本":
            key = ("樣本", fields[1])
            status, rest = fields[2], fields[4:]
        else:
            key = ("改壞", fields[1], fields[2], fields[3])
            status, rest = fields[4], fields[6:]
        assert key not in records, key
        # 錯誤訊息的文字不比較：版本的編號與檢查的先後會改變它，接受與否才是判定。
        records[key] = (status, tuple(field for field in rest if not field.startswith("結束後讀取")),
                        tuple(field.split(" ")[1] for field in rest if field.startswith("結束後讀取")))
    return records


def main():
    before, after = read(sys.argv[1]), read(sys.argv[2])
    problems = collections.Counter()
    examples = collections.defaultdict(list)
    statuses = collections.Counter()

    def report(kind, key, detail):
        problems[kind] += 1
        if len(examples[kind]) < 5:
            examples[kind].append("%s：%s" % (" / ".join(key), detail))

    for key, (status, facts, reloaded) in before.items():
        if key not in after:
            report("修改後少了這一項", key, status)
            continue
        new_status, new_facts, new_reloaded = after[key]
        statuses[(status, new_status)] += 1
        if (status in ACCEPTED) != (new_status in ACCEPTED):
            report("原本接受、現在拒絕" if status in ACCEPTED else "原本拒絕、現在接受", key, "%s → %s" % (status, new_status))
        elif facts != new_facts:
            report("接受後的狀態、位元組、結束的結果或亂數不同", key, "%s → %s" % (facts, new_facts))
        elif reloaded != new_reloaded:
            report("結束後存檔再讀取的判定不同", key, "%s → %s" % (reloaded, new_reloaded))
    added = [key for key in after if key not in before]
    print("修改前 %d 項，修改後 %d 項，其中新增 %d 項（新的樣本）" % (len(before), len(after), len(added)))
    print("判定的名稱（修改前 → 修改後）：")
    for (old, new), count in sorted(statuses.items(), key=lambda item: -item[1]):
        print("  %6d  %s → %s" % (count, old, new))
    for key in added:
        status, _, _ = after[key]
        if status not in ACCEPTED:
            report("新增的樣本沒有被接受", key, status)
    if not problems:
        print("接受與拒絕、接受後的狀態、結束的結果與亂數：全部相同")
        return 0
    for kind, count in problems.items():
        print("不同：%s，%d 項" % (kind, count))
        for example in examples[kind]:
            print("    " + example)
    return 1


if __name__ == "__main__":
    sys.exit(main())
