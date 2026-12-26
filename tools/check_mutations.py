#!/usr/bin/env python3
"""故意改壞規則，確認測試抓得到。需先執行 tools/install_godot.sh 與 tools/verify.sh。

每個改動都在暫存副本執行，不碰工作目錄。任何改動沒被抓到就回傳非零。
"""
import os
import shutil
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
RULES = "src/domain/week_rules.gd"
SESSION = "src/domain/game_session.gd"
REPORT = "src/domain/week_report.gd"
ENTRY = "src/domain/ledger_entry.gd"
KEYSTORE = "tools/debug_keystore.sh"

# (檔案, 原文, 改壞後)。前 17 項為 P1.1 首次審查時的項目，不可移除。
MUTATIONS = [
    (RULES, "fatigue < catalog.tired_fatigue", "fatigue <= catalog.tired_fatigue"),
    (RULES, "fatigue >= catalog.exhausted", "fatigue > catalog.exhausted"),
    (RULES, "state.cash < planned.cost", "state.cash <= planned.cost"),
    (RULES, "planned.cost > 0 and ", ""),
    (RULES, "mini(entry.ability_before + gain, cap)", "entry.ability_before + gain"),
    (RULES, ", 0, 100)", ", 0, 1000)"),
    (RULES, "before.copy()", "before"),
    (RULES, "state.cash < 0 else", "state.cash <= 0 else"),
    (RULES, "state.debt_weeks + 1 if", "1 if"),
    (RULES, "* catalog.share_percent / 100", "* catalog.share_percent / 100 + 1"),
    (RULES, "entry.expense = action.cost", "entry.expense = planned.cost"),
    (SESSION, "if plan.week != state.week", "if false"),
    (SESSION, "> action.weekly_limit:", ">= action.weekly_limit:"),
    (SESSION, "if action.event_only", "if false"),
    (SESSION, "state.phase != GameState.Phase.REPORT", "false"),
    (SESSION, "if is_bankrupt() or", "if"),
    (SESSION, "state.plan = WeekPlan.new(state.week)", "state.plan.week = state.week"),
    # 週報隔離
    (REPORT, "entry.copy()", "entry"),
    (ENTRY, "\tother.stat = stat\n", ""),
    (ENTRY, "\tother.reason = reason\n", ""),
    (RULES, "\tentries.make_read_only()\n", ""),
    # 首次負債與休息規則
    (SESSION, "if is_bankrupt() or", "if state.debt_weeks > 0 or"),
    (SESSION, "return state.debt_weeks > catalog.debt_grace_weeks", "return state.cash < 0"),
    (RULES, "clampi(artist.fatigue + action.fatigue", "clampi(artist.fatigue - 20 if action.id == Catalog.REST else artist.fatigue + action.fatigue"),
    (RULES, "clampi(artist.fatigue + action.fatigue", "clampi(artist.fatigue if reason == LedgerEntry.Reason.NO_CASH else artist.fatigue + action.fatigue"),
    # 測試金鑰檢查
    (KEYSTORE, 'candidate="$workdir/candidate.keystore"', 'candidate="$KEYSTORE"'),
    (KEYSTORE, "trap 'rm -rf \"$workdir\"' EXIT", "true"),
    (KEYSTORE, '|| fail "無法讀取 Keystore，或密碼不符"', "|| true"),
    (KEYSTORE, '|| fail "找不到別名 $ALIAS"', "|| true"),
    (KEYSTORE, '|| fail "別名 $ALIAS 沒有私鑰"', "|| true"),
    (KEYSTORE, '|| fail "私鑰無法簽章"', "|| true"),
    (KEYSTORE, " -storetype PKCS12 -storepass \"$PASSWORD\")", " -storepass \"$PASSWORD\")"),
    (KEYSTORE, "[0-9]+-bit (RSA|EC) ", ".*(RSA|EC)"),
    (KEYSTORE, '-printcertreq -file "$workdir/request"', '-list -v "${store[@]}" -alias "$ALIAS" | sed "s/Subject Public Key Algorithm/Public Key/"'),
    (KEYSTORE, 'echo "$message"', 'echo "$message"; tail -c 60 <<<"$secret"'),
    (KEYSTORE, '|| fail "APK 簽章只支援 RSA 或 EC 金鑰"', "|| true"),
]


def godot_binary() -> Path:
    toolchain = Path(os.environ.get("STARPRODUCER_TOOLCHAIN", ROOT / ".toolchain"))
    versions = dict(
        line.split("=", 1)
        for line in (ROOT / "tools/versions.env").read_text().splitlines()
        if "=" in line and not line.startswith("#")
    )
    return toolchain / f"godot-{versions['GODOT_VERSION']}-{versions['GODOT_STATUS']}" / "godot"


def run_tests(project: Path, file: str) -> bool:
    """回傳測試是否全部通過。"""
    if file == KEYSTORE:
        command = [str(project / "tools/test_debug_keystore.sh")]
    else:
        command = [str(godot_binary()), "--headless", "--path", str(project), "--script", "res://tests/run_tests.gd"]
    # 移除可能帶入的真實金鑰。
    env = {key: value for key, value in os.environ.items() if key != "ANDROID_DEBUG_KEYSTORE_BASE64"}
    result = subprocess.run(command, capture_output=True, text=True, timeout=300, env=env)
    output = result.stdout + result.stderr
    # 編譯錯誤不算抓到，改動本身必須是能執行的程式。
    if "Parse Error" in output or "syntax error" in output:
        raise RuntimeError(f"改動造成語法錯誤：\n{output[-800:]}")
    return result.returncode == 0


def check(mutation: tuple[str, str, str] | None, base: Path) -> str:
    with tempfile.TemporaryDirectory(dir=base) as directory:
        project = Path(directory) / "project"
        shutil.copytree(ROOT, project, ignore=shutil.ignore_patterns(".git", ".toolchain", "build"), symlinks=True)
        if mutation is None:
            files = [RULES, KEYSTORE]
            return "" if all(run_tests(project, file) for file in files) else "未改動時測試就失敗"
        file, original, broken = mutation
        source = (project / file).read_text()
        if source.count(original) != 1:
            return "原文必須剛好出現一次，請更新清單"
        (project / file).write_text(source.replace(original, broken))
        try:
            return "沒有被測試抓到" if run_tests(project, file) else ""
        except (RuntimeError, subprocess.TimeoutExpired) as error:
            return f"無法判定：{error}"


def main() -> int:
    with tempfile.TemporaryDirectory() as directory:
        base = Path(directory)
        problem = check(None, base)
        if problem:
            print(problem)
            return 1
        with ThreadPoolExecutor(max_workers=os.cpu_count()) as pool:
            results = list(pool.map(lambda mutation: check(mutation, base), MUTATIONS))
    for (file, original, broken), problem in zip(MUTATIONS, results):
        print(f"{'FAIL' if problem else 'PASS'} {file}: {original.strip()!r} -> {broken.strip()!r} {problem}")
    missed = sum(map(bool, results))
    print(f"改動 {len(MUTATIONS)} 項，未抓到 {missed} 項")
    return 1 if missed else 0


if __name__ == "__main__":
    sys.exit(main())
