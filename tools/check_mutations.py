#!/usr/bin/env python3
"""故意改壞規則，確認測試抓得到。需先執行 tools/install_godot.sh 與 tools/verify.sh。

每個改動都在暫存副本執行，不碰工作目錄。任何改動沒被抓到就回傳非零。
可加上路徑片段只檢查部分檔案，例如 tools/check_mutations.py services/saves
"""
import os
import re
import shutil
import subprocess
import sys
import tempfile
import threading
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
RULES = "src/domain/week_rules.gd"
TRAIT_RULES = "src/domain/trait_rules.gd"
COURSES = "src/domain/courses.gd"
LOADER = "src/services/content_loader.gd"
COURSES_DATA = "data/courses.json"
COURSES_VALIDATOR = "src/services/courses_validator.gd"
OFFER = "src/domain/course_offer.gd"
TRAITS = "src/domain/traits.gd"
TRAIT_WORDS = "src/domain/trait_words.gd"
TRAITS_DATA = "data/traits.json"
TRAITS_VALIDATOR = "src/services/traits_validator.gd"
TRAIT_PANEL = "src/ui/components/trait_panel.gd"
TRAIT_ICON = "src/ui/components/trait_icon.gd"
SESSION = "src/domain/game_session.gd"
CATALOG = "src/domain/catalog.gd"
ACTIVITY = "src/domain/activity_offer.gd"
LEDGER_WORDS = "src/domain/ledger_words.gd"
OPENING_DATA = "data/opening.json"
CONTENT_VALIDATOR = "src/services/content_validator.gd"
REPORT = "src/domain/week_report.gd"
ENTRY = "src/domain/ledger_entry.gd"
KEYSTORE = "tools/debug_keystore.sh"
LOYALTY = "src/domain/loyalty_rules.gd"
ARTIST_STATE = "src/domain/artist_state.gd"
SHARE_BAR = "src/ui/components/share_bar.gd"
CODEC = "src/services/saves/save_codec.gd"
LEDGER = "src/services/saves/ledger_audit.gd"
STORE = "src/services/saves/save_store.gd"
ENVELOPE = "src/services/saves/save_envelope.gd"
MIGRATIONS = "src/services/saves/save_migrations.gd"
SERVICE = "src/services/game_service.gd"
STATE = "src/domain/game_state.gd"
CANDIDATE = "src/domain/candidate_state.gd"
STORY = "src/domain/story.gd"
PLAYER = "src/domain/story_player.gd"
STORY_VALIDATOR = "src/services/story_validator.gd"
PEOPLE = "src/domain/people.gd"
CONTRACT_RULES = "src/domain/contract_rules.gd"
TALKS = "src/domain/contract_talks.gd"
REVENUE = "src/domain/revenue_share.gd"
SPOKEN = "src/domain/spoken_text.gd"
TALKS_SCREEN = "src/ui/screens/talks_screen.gd"
CHARACTER_VIEW = "src/ui/art/character_view.gd"
RELATIONSHIP = "src/domain/relationship_state.gd"
RELATIONSHIP_RULES = "src/domain/relationship_rules.gd"
PEOPLE_VALIDATOR = "src/services/people_validator.gd"
PEOPLE_DATA = "data/people.json"
ABILITY_RULES = "src/domain/ability_rules.gd"
ABILITIES_VALIDATOR = "src/services/abilities_validator.gd"
ABILITIES_DATA = "data/abilities.json"
RNG = "src/domain/seeded_rng.gd"
CANDIDATES = "src/ui/screens/candidates_screen.gd"
RADAR = "src/ui/components/radar_chart.gd"
METER = "src/ui/components/stat_meter.gd"
OFFICE = "src/ui/screens/office_screen.gd"
SCHEDULE = "src/ui/screens/schedule_screen.gd"
SLOT_TRIAL = "src/domain/slot_trial.gd"
WEEK_BOARD = "src/ui/components/week_board.gd"
ACTIVITY_PICKER = "src/ui/components/activity_picker.gd"
ACTIVITY_TILE = "src/ui/components/activity_tile.gd"
SCHEDULE_WORDS = "src/ui/schedule_words.gd"
FATIGUE_LINE = "src/ui/components/fatigue_line.gd"
PROLOGUE = "src/ui/screens/prologue_screen.gd"
MAP = "src/ui/screens/city_map_screen.gd"
SHELL = "src/ui/app_shell.gd"
SCREEN = "src/ui/game_screen.gd"
TITLE = "src/ui/screens/title_screen.gd"
SAVES = "src/ui/screens/saves_screen.gd"
CONTRACT = "src/ui/screens/contract_screen.gd"
PROFILE = "src/ui/screens/profile_screen.gd"
DIALOGUE = "src/ui/screens/dialogue_screen.gd"
ART = "src/ui/art/art_library.gd"
ART_VIEW = "src/ui/art/art_view.gd"
PORTRAIT = "src/ui/components/portrait_view.gd"
THEME = "src/ui/design/theme_builder.gd"
LOCATION = "src/ui/screens/location_screen.gd"
TRANSITION = "src/ui/components/screen_transition.gd"
MODAL = "src/ui/components/modal_host.gd"
MOTION = "src/ui/motion.gd"
SETTINGS = "src/services/settings_store.gd"
READ_LOG = "src/services/read_log.gd"
HISTORY = "src/ui/dialogue_history.gd"
DAY_WORDS = "src/domain/day_words.gd"
SAFE = "src/ui/components/safe_frame.gd"
PIN = "src/ui/components/map_pin.gd"
TICKET = "src/ui/components/save_ticket.gd"
MAP_SCENE = "scenes/screens/city_map.tscn"
DIALOGUE_SCENE = "scenes/screens/dialogue.tscn"

# (檔案, 原文, 改壞後)。前 17 項為 P1.1 首次審查時的項目，不可移除。
MUTATIONS = [
    (RULES, "artist.fatigue >= catalog.tired_fatigue", "artist.fatigue > catalog.tired_fatigue"),
    (RULES, "fatigue >= catalog.exhausted", "fatigue > catalog.exhausted"),
    (RULES, "state.cash < planned.cost", "state.cash <= planned.cost"),
    (RULES, "planned.cost > 0 and ", ""),
    (RULES, "course.tired_percent if is_tired else 100", "100"),
    (RULES, ", 0, 100)", ", 0, 1000)"),
    (RULES, "before.copy()", "before"),
    (RULES, "state.cash < 0 else", "state.cash <= 0 else"),
    (RULES, "state.debt_weeks + 1 if", "1 if"),
    (RULES, "entry.expense = action.cost", "entry.expense = planned.cost"),
    (SESSION, "\tif plan.week != state.week:\n\t\treturn Outcome.STALE_WEEK\n", ""),
    (SESSION, "> action.weekly_limit:", ">= action.weekly_limit:"),
    (SESSION, "if action.event_only", "if false"),
    (SESSION, "state.phase != GameState.Phase.REPORT", "false"),
    (SESSION, "return _is_bankrupt(settled) or settled.week", "return settled.week"),
    (SESSION, "state.plan = WeekPlan.new(state.week)", "state.plan.week = state.week"),
    # 週報隔離
    (REPORT, "entry.copy()", "entry"),
    (ENTRY, "\tother.stat = stat\n", ""),
    (ENTRY, "\tother.reason = reason\n", ""),
    (RULES, "\tentries.make_read_only()\n", ""),
    # 首次負債與休息規則
    (SESSION, "return _is_bankrupt(settled) or settled.week", "return settled.debt_weeks > 0 or settled.week"),
    (SESSION, "return settled.debt_weeks > catalog.debt_grace_weeks", "return settled.cash < 0"),
    (RULES, "clampi(artist.fatigue + action.fatigue", "clampi(artist.fatigue - 20 if action.id == Catalog.REST else artist.fatigue + action.fatigue"),
    (RULES, "clampi(artist.fatigue + action.fatigue", "clampi(artist.fatigue if reason == LedgerEntry.Reason.NO_CASH else artist.fatigue + action.fatigue"),
    # 存檔內容轉換與檢查
    (LEDGER, "\t\tpage.make_read_only()\n", ""),
    (CODEC, "value >= minimum and value <= maximum", "true"),
    (LEDGER, "value >= minimum and value <= maximum", "true"),
    (CODEC, "value == floorf(value)", "true"),
    (LEDGER, "value == floorf(value)", "true"),
    (ENVELOPE, "const MAX_INT: int = 9007199254740991", "const MAX_INT: int = 9223372036854775807"),
    (CODEC, "int(body[\"catalog\"]) != _catalog.version", "false"),
    (CODEC, "_check(random != null,", "_check(true,"),
    (LEDGER, "records.size() == settled * ENTRIES_PER_WEEK", "records.size() >= settled * ENTRIES_PER_WEEK"),
    (LEDGER, "_int(record, \"week\", week, week)", "_int(record, \"week\", 1, MAX_INT)"),
    (LEDGER, "expected.cash == state.cash", "true"),
    (LEDGER, "expected.debt_weeks == state.debt_weeks", "true"),
    (LEDGER, "expected.artist.abilities == state.artist.abilities", "true"),
    (LEDGER, "expected.artist.fatigue == state.artist.fatigue", "true"),
    (LEDGER, "entry.cash_after == expected.cash", "true"),
    (LEDGER, "entry.fatigue_before == artist.fatigue", "true"),
    (LEDGER, "entry.ability_before == artist.abilities[entry.stat]", "true"),
    (LEDGER, "entry.ability_after >= entry.ability_before", "true"),
    (LEDGER, "entry.action_id == entry.planned_id", "true"),
    (CODEC, "session.check_plan(state.plan) == GameSession.Outcome.OK", "true"),
    (CODEC, "state.plan.action_at(entry.slot) == entry.planned_id", "true"),
    (CODEC, "state.week == _catalog.final_week or session.is_bankrupt()", "true"),
    (CODEC, "str(slot) == key and ", ""),
    (LEDGER, " and entry.planned_id != Catalog.REST", ""),
    (LEDGER, "if week < settled and expected.debt_weeks > _catalog.debt_grace_weeks:", "if false:"),
    (LEDGER, "entry.stat == _catalog.ability_of(entry.action_id)", "true"),
    (CODEC, "record.has_all(fields) and record.size() == fields.size()", "record.has_all(fields)"),
    (LEDGER, "record.has_all(fields) and record.size() == fields.size()", "record.has_all(fields)"),
    (CODEC, "GameState.Phase.REPORT: \"report\"", "GameState.Phase.REPORT: \"weekly\""),
    # 存檔外層格式與遷移
    (ENVELOPE, "if schema > supported_schema:", "if false:"),
    (ENVELOPE, "if checksum != _checksum(schema, rest):", "if false:"),
    (ENVELOPE, "if checksum == _checksum(supported, rest):", "if false:"),
    (MIGRATIONS, "body.duplicate(true)", "body"),
    (MIGRATIONS, "if not _steps.has(version):\n\t\t\treturn {}", "if false:\n\t\t\treturn {}"),
    (MIGRATIONS, "if not _steps.has(version):\n\t\t\treturn false", "if false:\n\t\t\treturn false"),
    (MIGRATIONS, "for version: int in range(from_schema, CURRENT_SCHEMA):", "for version: int in range(from_schema + 1, CURRENT_SCHEMA):"),
    # 存檔槽、備份與恢復
    (STORE, "\tLoadResult.Status.NEWER_SCHEMA,\n", ""),
    (STORE, "\tLoadResult.Status.INCOMPATIBLE_CATALOG,\n", ""),
    (STORE, "\tLoadResult.Status.MIGRATION_FAILED,\n", ""),
    (STORE, "\tLoadResult.Status.UNREADABLE,\n", ""),
    (STORE, "written.error != OK or written.bytes != bytes", "written.error != OK"),
    (STORE, "if result.status != LoadResult.Status.LOADED:\n\t\treturn SaveResult", "if false:\n\t\treturn SaveResult"),
    (STORE, "if _files.rename(move[1], move[0]) != OK:\n\t\t\treturn", "_files.rename(move[1], move[0])"),
    (STORE, "\t\t\t_undo(moves.slice(0, index))\n", ""),
    (STORE, "if _files.exists(path(slot, BACKUP)):", "if false:"),
    (STORE, "[path(slot), path(slot, DAMAGED)]", "[path(slot), path(slot, BACKUP)]"),
    (STORE, "\t\t\tLoadResult.Status.DAMAGED:\n\t\t\t\t#", "\t\t\tLoadResult.Status.DAMAGED, LoadResult.Status.UNREADABLE:\n\t\t\t\t#"),
    (STORE, "if statuses[MAIN] != LoadResult.Status.LOADED and statuses[TEMPORARY] == LoadResult.Status.LOADED:", "if false:"),
    (STORE, "\t_remove_if_exists(temporary)\n\treturn failure", "\treturn failure"),
    (STORE, "[PREVIOUS, BACKUP, DAMAGED, TEMPORARY, MAIN]", "[MAIN, TEMPORARY, DAMAGED, BACKUP, PREVIOUS]"),
    (STORE, "_verified.has(_fingerprint(content.bytes, catalog))", "not _verified.is_empty()"),
    (STORE, "if result.status == LoadResult.Status.DAMAGED:\n\t\tresult.status = LoadResult.Status.MIGRATION_FAILED", "if false:\n\t\tresult.status = LoadResult.Status.MIGRATION_FAILED"),
    (STORE, "LoadResult.Status.MIGRATION_FAILED if is_old else LoadResult.Status.REJECTED", "LoadResult.Status.MIGRATION_FAILED"),
    (STORE, "LoadResult.Status.MIGRATION_FAILED if is_old else LoadResult.Status.REJECTED", "LoadResult.Status.REJECTED"),
    # 帳本稽核的接線
    (CODEC, "\tif not _error:\n\t\t_error = LedgerAudit.read(body.get(\"ledger\"), state, _catalog)", "\t_error = LedgerAudit.read(body.get(\"ledger\"), state, _catalog)"),
    (CODEC, "\t\t_error = LedgerAudit.read(body.get(\"ledger\"), state, _catalog)\n", "\t\tLedgerAudit.read(body.get(\"ledger\"), state, _catalog)\n"),
    (LEDGER, "\taudit._read_ledger(value, state)\n\treturn audit._error", "\taudit._read_ledger(value, state)\n\treturn \"\""),
    # 受保護的存檔與封存
    (STORE, "\tLoadResult.Status.REJECTED,\n", ""),
    # 不再支援的舊版
    (STORE, "\tLoadResult.Status.RETIRED_SCHEMA,\n", ""),
    (STORE, "if not _migrations.can_upgrade(envelope.schema):", "if false:"),
    (STORE, "[LoadResult.Status.REJECTED, LoadResult.Status.RETIRED_SCHEMA]", "[LoadResult.Status.REJECTED]"),
    (STORE, "[LoadResult.Status.REJECTED, LoadResult.Status.RETIRED_SCHEMA]", "[LoadResult.Status.RETIRED_SCHEMA]"),
    (STORE, "and suffix != MAIN and statuses[MAIN] == LoadResult.Status.LOADED", "and suffix != MAIN"),
    (STORE, "if _set_aside(path(slot, suffix)) != OK:", "if false:"),
    (STORE, "return error if error != OK else _files.remove(file)", "return _files.remove(file)"),
    (STORE, "_keep(path(slot, suffix)) if existing.status in PROTECTED else", "_keep(path(slot, suffix)) if false else"),
    (STORE, "for suffix: String in [MAIN, TEMPORARY, BACKUP, PREVIOUS, DAMAGED]:", "for suffix: String in [MAIN]:"),
    (STORE, "\t\tif result.error != OK:\n\t\t\tresult.outcome = ArchiveResult.Outcome.NOT_KEPT\n\t\t\tresult.files.clear()\n\t\t\treturn result\n", ""),
    (STORE, "\t\t\tresult.outcome = ArchiveResult.Outcome.NOT_KEPT\n", ""),
    (STORE, "result.outcome = ArchiveResult.Outcome.KEPT_NOT_CLEARED", "result.outcome = ArchiveResult.Outcome.CLEARED"),
    (STORE, "\t\t\tif existing.error != OK:\n\t\t\t\treturn existing.error\n", ""),
    (STORE, "\t\t\tif existing.bytes != bytes:\n\t\t\t\tcontinue\n", ""),
    (STORE, "if error == OK and written.error != OK:", "if false:"),
    (STORE, "if error == OK and written.bytes != bytes:", "if false:"),
    (STORE, "var kept: String = base if attempt == 0 else \"%s.%d\" % [base, attempt]", "var kept: String = base"),
    (SAVES, "\t\tSaveStore.ArchiveResult.Outcome.KEPT_NOT_CLEARED:\n\t\t\tmodal.notice(\"已封存，欄位還沒清出\"", "\t\tSaveStore.ArchiveResult.Outcome.KEPT_NOT_CLEARED:\n\t\t\tmodal.notice(\"沒有封存\""),
    (ENVELOPE, "\t\tstatus = LoadResult.Status.REJECTED\n", ""),
    (SAVES, "if mode != Mode.DELETE and _is_protected(slot):", "if false:"),
    (SAVES, "if mode == Mode.LOAD and backup.session:", "if false:"),
    (SAVES, "result.session == null and not _is_protected(slot)", "result.session == null"),
    (SAVES, "slot in AUTOMATIC and not _is_protected(slot)", "slot in AUTOMATIC"),
    # 讀取另一份進度前的自動存檔風險
    (SERVICE, "if found.status in SaveStore.PROTECTED:\n\t\trisk.kind", "if false:\n\t\trisk.kind"),
    (SERVICE, "if not is_continued or risk.is_only_draft:", "if true:"),
    (SERVICE, "if not is_continued or risk.is_only_draft:", "if risk.is_only_draft:"),
    (SERVICE, "risk.is_same_seed = _seed_of(next) == _seed_of(found.session)", "risk.is_same_seed = true"),
    (SERVICE, "risk.is_same_seed = _seed_of(next) == _seed_of(found.session)", "risk.is_same_seed = false"),
    (SERVICE, "\tif not _includes(later, earlier):\n\t\treturn false\n\tvar before", "\tvar before"),
    (SERVICE, "if after.artist == null or after.artist.id != before.artist.id:", "if after.artist == null:"),
    (SERVICE, "if [kept.terms, kept.company_share, kept.signed_day] != [signed.terms, signed.company_share, signed.signed_day]:", "if false:"),
    (SERVICE, "if not after.ledger.has(week) or not _same_week(after.ledger[week], before.ledger[week]):", "if not after.ledger.has(week):"),
    (SERVICE, "if not after.ledger.has(week) or not _same_week(after.ledger[week], before.ledger[week]):", "if false:"),
    (SERVICE, "return SaveCodec.encode(first, 0, \"\") == SaveCodec.encode(second, 0, \"\")", "return true"),
    (SAVES, "\t\t\telif risk.is_same_seed:", "\t\t\telif false:"),
    (SAVES, "\t\t\telif risk.is_same_seed:", "\t\t\telif true:"),
    (SAVES, "\t\t\tif slot != SaveStore.Slot.AUTO:\n\t\t\t\tlosses.append", "\t\t\tif true:\n\t\t\t\tlosses.append"),
    (MODAL, "if not is_open() or not _on_confirm.is_valid() or Time.get_ticks_msec() < _settle_until:", "if Time.get_ticks_msec() < _settle_until:"),
    (SERVICE, "elif shown == null or not is_same_save(shown, found.session):", "elif shown == null:"),
    (SERVICE, "elif shown == null or not is_same_save(shown, found.session):", "elif not is_same_save(shown, found.session):"),
    (SERVICE, "\tif found.session == null:\n\t\tresult.outcome = ConfirmedLoad.Outcome.UNREADABLE\n\telif", "\tif"),
    (SERVICE, "\t\t_use(found.session)\n\t\t_kept_in = source", "\t\t_use(found.session)"),
    (SERVICE, "return _adopt(inspect(slot), shown, slot)", "return _adopt(inspect(slot), shown, NOWHERE)"),
    (SERVICE, "_adopt(inspect_backup(slot), shown, NOWHERE)", "_adopt(inspect(slot), shown, NOWHERE)"),
    (SAVES, "\t\tGameService.ConfirmedLoad.Outcome.CHANGED:\n\t\t\t# 確認視窗開著的時候，存檔可能已經換成另一份進度，例如進入背景時的自動存檔。玩家同意的是原本看到的那一份。\n\t\t\trefresh()", "\t\tGameService.ConfirmedLoad.Outcome.CHANGED:\n\t\t\tpass"),
    (SAVES, "context.service.load_confirmed_backup(slot, _shown_backup)", "context.service.load_confirmed(slot, _shown_backup)"),
    (SAVES, "body + (\"\\n\\n\" + loss if loss else \"\")", "body"),
    (SAVES, "and _results[slot].status != LoadResult.Status.UNREADABLE", ""),
    # 自動存檔
    (SERVICE, "inspect(slot)\n\tif result.session:\n\t\t_use", "inspect(slot)\n\tif true:\n\t\t_use"),
    (SERVICE, "\t\tsession.progressed.disconnect(autosave)", "\t\tpass"),
    (SESSION, "\t\tstate = WeekRules.settle(catalog, state, plan)\n\t\tprogressed.emit()", "\t\tstate = WeekRules.settle(catalog, state, plan)"),
    (SESSION, "\t\tstate.phase = GameState.Phase.PLANNING\n\tprogressed.emit()", "\t\tstate.phase = GameState.Phase.PLANNING"),
    # 探索自動存檔
    (TITLE, "\tif not replaced.is_empty():\n\t\tlines.append_array", "\tif blocked.is_empty():\n\t\tlines.append_array"),
    (SERVICE, "SaveStore.Slot.EXPLORE if is_exploring() else SaveStore.Slot.AUTO", "SaveStore.Slot.AUTO"),
    (SERVICE, "\tif stored and _includes(session, stored):", "\tif stored:"),
    (SERVICE, "later.rng.to_save()[\"seed\"] == earlier.rng.to_save()[\"seed\"]", "true"),
    (SERVICE, "later.state.story.read.has_all(earlier.state.story.read.keys())", "true"),
    (SERVICE, "later.state.story.choices.get(node) == earlier.state.story.choices[node]", "true"),
    (SERVICE, "game.state.story.read.keys(), game.state.story.choices,", "game.state.story.read.keys(),"),
    (SERVICE, "\t_forget(slot)\n\treturn _store.delete(slot)", "\treturn _store.delete(slot)"),
    (SERVICE, "\tif next.state.phase != GameState.Phase.SCOUTING:\n\t\treturn false\n", ""),
    (SAVES, "if slot != SaveStore.Slot.EXPLORE and context.service.would_replace_exploration(next):", "if false:"),
    (SERVICE, "\tif result.status == SaveResult.Status.SAVED:\n\t\t_kept_in", "\tif true:\n\t\t_kept_in"),
    (SERVICE, "\t\t_store.clear(SaveStore.Slot.EXPLORE, catalog)\n", "\t\tpass\n"),
    (SERVICE, "\tsession = null\n\t_kept_in = NOWHERE\n", "\tsession = null\n"),
    (SERVICE, "\t\t_kept_in = slot\n\treturn result\n", "\treturn result\n"),
    (SERVICE, "return session != null and (_has_lost_copy or _saved_progress != _progress_of(session))", "return session != null"),
    (SERVICE, "func _on_explored() -> void:\n\tif is_exploring():", "func _on_explored() -> void:\n\tif true:"),
    (SHELL, "NOTIFICATION_WM_CLOSE_REQUEST] and context and context.service:\n\t\tcontext.service.flush_progress()\n", "NOTIFICATION_WM_CLOSE_REQUEST] and context and context.service:\n\t\tpass\n"),
    (SHELL, "\tif _warned_session == playing and _warned_status == result.status and _warned_stage == stage:\n\t\treturn\n", ""),
    (SHELL, "_warned_session == playing and ", "_warned_session and "),
    (SHELL, " and _warned_status == result.status", ""),
    (SHELL, "func _retry_autosave() -> void:\n\t_warned_session = null\n", "func _retry_autosave() -> void:\n"),
    (OFFICE, "\tcontext.service.flush_progress()\n", ""),
    (OFFICE, "elif context.service.is_exploring() and not", "elif false and not"),
    (SHELL, "\tif context.service.session == null or context.service.session != _warned_session:\n\t\t_save_problem = null\n\t\treturn\n", ""),
    (OFFICE, "\tif context.service.is_progress_saved():\n", "\tif true:\n"),
    (SAVES, "[SaveStore.Slot.AUTO, SaveStore.Slot.EXPLORE]\n", "[SaveStore.Slot.AUTO]\n"),
    # 人格、關係與合約評價
    (PEOPLE_DATA, "\"trust\": 30, \"preference\": 25, \"respect\": 15", "\"trust\": 25, \"preference\": 30, \"respect\": 15"),
    (PEOPLE_DATA, "{\"score\": 20, \"company_share\": 25}", "{\"score\": 19, \"company_share\": 25}"),
    (PEOPLE_DATA, "{\"score\": 75, \"company_share\": 75}", "{\"score\": 76, \"company_share\": 75}"),
    (PEOPLE_DATA, "{\"score\": 95, \"company_share\": 85}", "{\"score\": 95, \"company_share\": 60}"),
    (PEOPLE_DATA, "{\"score\": 95, \"company_share\": 60}", "{\"score\": 95, \"company_share\": 65}"),
    (PEOPLE_DATA, "\"current_terms\": \"rookie\"", "\"current_terms\": \"trial\""),
    (PEOPLE_DATA, "{\"gap\": 10, \"bonus\": 10}", "{\"gap\": 10, \"bonus\": 9}"),
    (PEOPLE_DATA, "\"gaps\": [10, 15, 20]", "\"gaps\": [10, 10, 10]"),
    (PEOPLE_DATA, "\"vague_strain\": 1", "\"vague_strain\": 0"),
    (PEOPLE_DATA, "[100, 60, 30, 0]", "[100, 100, 100, 100]"),
    (PEOPLE, "people.persons[record[\"artist\"]] = person", "people.persons[data[\"people\"][1 - people.persons.size()][\"artist\"]] = person"),
    (PEOPLE, "\t\t\t\treaction.after.assign(item.get(\"after\", []))\n", ""),
    (PEOPLE, "\t\t\t\treaction.setback = item.get(\"setback\", false)\n", ""),
    (RELATIONSHIP_RULES, "\tif state.has_event(source):\n\t\treturn\n", ""),
    (RELATIONSHIP_RULES, "People.AXIS_MAX - value if axis == People.WARINESS else value", "value"),
    (RELATIONSHIP_RULES, "return total / 100", "return (total + 50) / 100"),
    (RELATIONSHIP_RULES, "contract_score >= band.score", "contract_score > band.score"),
    (RELATIONSHIP_RULES, "return change < 0 if axis == People.WARINESS else change > 0", "return true"),
    (RELATIONSHIP_RULES, "return change < 0 if axis == People.WARINESS else change > 0", "return change > 0"),
    (RELATIONSHIP_RULES, "past.repairs if repairing else state.count(approach)", "state.count(approach)"),
    (RELATIONSHIP_RULES, "gain = mini(gain, past.losses.get(axis, 0) * people.repair_percent / 100)", "gain = gain"),
    (RELATIONSHIP_RULES, "(gain * mini(room, taper_room) + taper_room - 1) / taper_room", "gain"),
    (RELATIONSHIP_RULES, "+ taper_room - 1) / taper_room", ") / taper_room"),
    (RELATIONSHIP_RULES, "return repairs > 0 and not has_setback", "return repairs > 0"),
    (RELATIONSHIP_RULES, "return repairs > 0 and not has_setback", "return not has_setback"),
    (RELATIONSHIP_RULES, "\t\t\t\tresult.losses.clear()\n", ""),
    (RELATIONSHIP_RULES, "change = clampi(before + change, 0, People.AXIS_MAX) - before", "change = change"),
    (RELATIONSHIP_RULES, "\t\t\t\tresult.has_setback = false\n", ""),
    (RELATIONSHIP_RULES, "\t\t\tif result.has_setback:\n", "\t\t\tif true:\n"),
    (RELATIONSHIP, "\tother.start = start.duplicate()\n", ""),
    (RELATIONSHIP, "other.events = events.duplicate()", "other.events = events"),
    (SESSION, "\tif not is_waiting_for_choice(step_id):\n", "\tif not _is_at(step_id):\n"),
    (STORY, "\tif step.is_final:\n\t\tfor option", "\tif true:\n\t\tfor option"),
    (SESSION, " and Story.decided_in(_step, state.story) == null", ""),
    (PLAYER, "_has_progress = _session.read_step(_step_id) or _has_progress", "_session.read_step(_step_id)"),
    (PLAYER, "\t_has_progress = true\n", ""),
    (PLAYER, "\t\t_has_progress = false\n", ""),
    (PLAYER, "\t_has_progress = true\n\t_arrive()\n\t_publish()\n", "\t_has_progress = true\n\t_publish()\n\t_arrive()\n"),
    (SESSION, "\tif step.once and was_read:\n\t\treturn true\n", ""),
    (SESSION, "\treturn not meets(step.when)\n", "\treturn false\n"),
    (SESSION, "_scene.is_remembered and (was_read or state.story.skipped.has(step.id))", "_scene.is_remembered and was_read"),
    (SESSION, "_scene.is_remembered and (was_read or state.story.skipped.has(step.id))", "_scene.is_remembered and state.story.skipped.has(step.id)"),
    (SESSION, "_scene.is_remembered and (was_read or", "(was_read or"),
    (SESSION, "\t\t_decide_following()\n", "\t\tpass\n"),
    (SESSION, "\t_remember_skip(_step)\n", ""),
    (CODEC, "\t\tstate.story.skipped[id] = true\n", "\t\tpass\n"),
    (STORY_VALIDATOR, "if outcomes.size() > 1:", "if false:"),
    (STORY_VALIDATOR, "if node.has(\"when\") or node.has(\"once\"):", "if false:"),
    (STORY, "in [EffectType.ACT, EffectType.LEARN]", "in [EffectType.ACT]"),
    (STORY, "\t\teffects.append_array(option.effects)\n", "\t\tpass\n"),
    (STORY_VALIDATOR, "not _is_remembered(_scene_of[condition[\"node\"]])", "false"),
    (RELATIONSHIP_RULES, "maxi(0, room - past.losses.get(axis, 0))", "room"),
    (RELATIONSHIP_RULES, "<= -people.setback_trust", "< -people.setback_trust"),
    (RELATIONSHIP_RULES, "<= -people.setback_trust", "< 0"),
    (RELATIONSHIP_RULES, "event.is_setback = reaction.change.get(\"trust\", 0) <= -people.setback_trust", "event.is_setback = false"),
    (RELATIONSHIP, "return events[index].approach if index >= 0 else \"\"", "return \"\""),
    (CODEC, "\"setback\": event.is_setback", "\"setback\": false"),
    (CODEC, "\t\tevent.is_setback = record[\"setback\"]\n", ""),
    (SESSION, "return days_since_visit(condition.target) >= condition.at_least", "return days_since_visit(condition.target) >= 0"),
    (SESSION, ".last_setback() == condition.approach", ".did(condition.approach)"),
    (STORY, "\t\tif _is_unfinished(session, scene) and (action != REPLY or session.meets(scene.when)):\n\t\t\treturn scene\n", "\t\tpass\n"),
    (STORY, "part.is_remembered and not _was_finished(session, part))", "part == scene and not _was_finished(session, part))"),
    (STORY, "\tif progress.read.has(scene.steps[-1].id):\n\t\treturn true\n", ""),
    (STORY, "\t\tresult.append(scenes[result[-1].next_scene])\n", "\t\tbreak\n"),
    (STORY, "session.state.phase != GameState.Phase.SCOUTING or not scene.is_remembered", "not scene.is_remembered"),
    (STORY_VALIDATOR, "and not scene.has(\"when\") and not scene.get(\"daily\", false)):\n\t\t\t\t_errors.append(\"%s 的 %s 需要一個沒有條件、", "and not scene.has(\"when\")):\n\t\t\t\t_errors.append(\"%s 的 %s 需要一個沒有條件、"),
    (STORY_VALIDATOR, "(action == Story.MEET or not scene.get(\"daily\", false)) and", "true and"),
    (STORY_VALIDATOR, "str(scene.get(\"action\")) == Story.CHAINED and scene.has(\"when\")", "false"),
    (STORY_VALIDATOR, "not _requires_reading(scene, node, key.trim_prefix(\"ago:\"))", "false"),
    (DIALOGUE, "\tif Time.get_ticks_msec() < _settle_until:\n\t\treturn\n", ""),
    (DIALOGUE, "\t%Choices.hide()\n", "\t%Choices.show()\n"),
    (DIALOGUE, "\tif Time.get_ticks_msec() >= _settle_until:\n\t\t_choose(option_id)", "\t_choose(option_id)"),
    (DIALOGUE, "\t%AdvanceButton.focus_mode = Control.FOCUS_NONE\n", ""),
    (DIALOGUE, "\tmodal.closed.connect(_focus_choices)\n", ""),
    (STORY, "return scene != null and scene.is_daily", "return scene != null"),
    (DIALOGUE, "%Character.visible = not step.is_offstage", "%Character.visible = true"),
    (DIALOGUE, "\t\t\treturn step.guest_name\n", "\t\t\treturn \"\"\n"),
    (SCREEN, "\tfocus_behavior_recursive = Control.FOCUS_BEHAVIOR_DISABLED\n", "\tpass\n"),
    (SCREEN, "context.service.has_unsaved_progress() and not even_if_unsaved", "false"),
    (SAVES, "% TopBar.date_text(found.session.state)", "% \"第 1 週\""),
    (SERVICE, "all(func(day: int) -> bool: return day in later.state.candidates[id].visits)", "all(func(_day: int) -> bool: return true)"),
    (SERVICE, "\t\tand later.state.prep_day >= earlier.state.prep_day \\\n", ""),
    (SERVICE, "\tflush_progress()\n\treturn session.end_day()", "\treturn session.end_day()"),
    (SERVICE, "plan, game.state.prep_day, ", "plan, "),
    (SESSION, "\t\t_move_on(decided.next, decided.exit)\n", "\t\t_move_on(_step.next, _step.exit)\n"),
    (DIALOGUE, "\tif not _player.is_waiting_for_choice():\n\t\treturn\n\t_settle_until", "\tif _player.step.options.is_empty():\n\t\treturn\n\t_settle_until"),
    (SESSION, "return first >= 0 and first < then", "return first < then"),
    (SESSION, "return first >= 0 and first < then", "return first >= 0 and then >= 0"),
    (SESSION, ".value(condition.axis) >= condition.at_least", ".value(condition.axis) > condition.at_least"),
    (SESSION, " and not state.prep_day in state.candidates[artist_id].visits:", ":"),
    (SESSION, "\tif state.phase != GameState.Phase.SCOUTING:\n\t\treturn Outcome.WRONG_PHASE\n\tstate.prep_day += 1\n", "\tstate.prep_day += 1\n"),
    (SESSION, "\tstate.prep_day += 1\n\texplored.emit()\n", "\tstate.prep_day += 1\n"),
    (SESSION, "return day < state.prep_day)", "return true)"),
    (SESSION, "return days_since_read(condition.target) >= condition.at_least", "return days_since_read(condition.target) >= 0"),
    (SESSION, "state.story.read[step_id] = state.prep_day\n", "state.story.read[step_id] = 1\n"),
    (SESSION, "\t\t\t\tstate.candidates[effect.artist].facts[effect.fact] = true\n", "\t\t\t\tpass\n"),
    (SCREEN, "\t\telif accepts_back:\n", "\t\telse:\n"),
    (SCREEN, "\tsession.visit(location.artist_id)\n", ""),
    (CANDIDATE, "\tother.facts = facts.duplicate()\n", "\tother.facts = facts\n"),
    (CANDIDATE, "\tother.visits = visits.duplicate()\n", "\tother.visits = visits\n"),
    (CODEC, "\"visits\": state.candidates[id].visits.duplicate()", "\"visits\": []"),
    (CODEC, "\"prep_day\": state.prep_day", "\"prep_day\": 1"),
    (CODEC, "result[-1] + 1 if not result.is_empty() else 1, today", "1, today"),
    (CODEC, "_int(value[\"read\"], id, 1, state.prep_day)", "_int(value[\"read\"], id, 1, MAX_INT)"),
    (CODEC, "\t\trelationship.events.append(event)\n", ""),
    (CODEC, "\t\t\tcandidate.facts[fact] = true\n", "\t\t\tpass\n"),
    (CODEC, "\t\t\t_check(values[axis] >= 0 and values[axis] <= People.AXIS_MAX, \"%s 的 %s 超出範圍\" % [id, axis])\n", ""),
    (CODEC, "not relationship.has_event(record[\"source\"])", "true"),
    (PEOPLE_VALIDATOR, "total == 100", "total > 0"),
    (PEOPLE_VALIDATOR, "conditional == (index < reactions.size() - 1)", "true"),
    (PEOPLE_VALIDATOR, "_check(score == 0,", "_check(true,"),
    (STORY_VALIDATOR, "count > 1) or (acts[0] > 0", "count > 9) or (acts[0] > 0"),
    (STORY_VALIDATOR, "not effect[\"artist\"] in promised", "false"),
    (PEOPLE_VALIDATOR, "if change.get(\"trust\", 0) >= 0:", "if true:"),
    (STORY_VALIDATOR, "value < 1 or value > People.AXIS_MAX", "value < 1"),
    (DIALOGUE, "\t\t\treturn \"你\"\n", "\t\t\treturn \"\"\n"),
    # 探索、揭露與簽約
    (SESSION, "\tif not knows(artist_id, CandidateState.Mark.AUDITIONED):\n\t\treturn Outcome.NOT_AUDITIONED\n\tif is_refused(artist_id):\n\t\treturn Outcome.REFUSED\n\tvar talks: ContractTalks = state.candidates[artist_id].talks\n\tif talks.is_closed()", "\tif is_refused(artist_id):\n\t\treturn Outcome.REFUSED\n\tvar talks: ContractTalks = state.candidates[artist_id].talks\n\tif talks.is_closed()"),
    (SESSION, "\tif not knows(artist_id, CandidateState.Mark.AUDITIONED):\n\t\treturn Outcome.NOT_AUDITIONED\n\tif is_refused(artist_id):\n\t\treturn Outcome.REFUSED\n\tvar talks: ContractTalks = state.candidates[artist_id].talks\n\tif not talks.is_open():\n", "\tif is_refused(artist_id):\n\t\treturn Outcome.REFUSED\n\tvar talks: ContractTalks = state.candidates[artist_id].talks\n\tif not talks.is_open():\n"),
    (SESSION, "\tstate.rival_id = other_artist(artist_id)\n", ""),
    (SESSION, "other_artist(artist_id)\n\tstate.phase = GameState.Phase.PLANNING\n\tprogressed.emit()", "other_artist(artist_id)\n\tprogressed.emit()\n\tstate.phase = GameState.Phase.PLANNING"),
    (SESSION, "\tif is_new:\n\t\tstate.story.read[step_id]", "\tif true:\n\t\tstate.story.read[step_id]"),
    (SESSION, "state.candidates[artist_id].revealed.has(ability)", "true"),
    (SESSION, "_holds(condition) == condition.expected", "_holds(condition)"),
    (SESSION, "return state.phase == GameState.Phase.SCOUTING and knows(", "return knows("),
    (SESSION, "\t\t\tstate.story.choices[step_id] = option_id\n", ""),
    (SESSION, "\t\t\t\tstate.candidates[effect.artist].add(effect.mark)", "\t\t\t\tpass"),
    (SESSION, "\t\treturn state.artist.abilities[ability]\n", "\t\treturn state.candidates[artist_id].potential.start[ability]\n"),
    (STATE, "other.candidates[id] = candidates[id].copy()", "other.candidates[id] = candidates[id]"),
    (STATE, "other.story = story.copy()", "other.story = story"),
    (CANDIDATE, "\t\tadd(REQUIRES[mark])\n", "\t\tpass\n"),
    (SESSION, "\tif _step == null and _scene.next_scene:\n", "\tif false:\n"),
    (SESSION, "\tif not _is_at(step_id) or is_waiting_for_choice(step_id):\n", "\tif not _is_at(step_id):\n"),
    (STORY, "if session.meets(scene.when) and not", "if not"),
    (STORY_VALIDATOR, "order.find(record[\"next\"]) <= index", "false"),
    (STORY_VALIDATOR, "or not item.get(\"type\") is String or not kinds.has(item[\"type\"])", "or not kinds.has(item.get(\"type\", \"\"))"),
    (STORY_VALIDATOR, "\t\t_check_scene_chains()\n", ""),
    (STORY_VALIDATOR, "\t\t_check_actions()\n", ""),
    (STORY_VALIDATOR, "\t_unknown(node, NODE_FIELDS, label)\n", ""),
    # 第 2 版存檔與遷移
    (CODEC, "_check(state.rival_id == expected,", "_check(true,"),
    (CODEC, "state.candidates[id].has(CandidateState.Mark.AUDITIONED)", "true"),
    (CODEC, "not CandidateState.REQUIRES.has(mark) or candidate.has(CandidateState.REQUIRES[mark])", "true"),
    (CODEC, "not item in result", "true"),
    (CODEC, "allowed.is_empty() or item in allowed", "true"),
    (CODEC, "\t\tstate.story.choices[id] = choices[id]\n", ""),
    # 畫面流程
    (CONTRACT, "%SignButton.disabled = not session.can_sign(artist_id)", "%SignButton.disabled = false"),
    (SHELL, "\t\tcontext.service.autosaved.connect(_on_autosaved)\n", "\t\tpass\n"),
    (SHELL, "if _save_problem == null or _changing or", "if _save_problem == null or"),
    (SHELL, "\tif context.service.autosave().status == SaveResult.Status.SAVED:\n", "\tif true:\n"),
    (SHELL, "\t_history.pop_back()\n\tif _history.is_empty() or", "\tif _history.is_empty() or"),
    (SCREEN, "not session.knows(location.artist_id, CandidateState.Mark.MET)", "true"),
    (SCREEN, "session.state.phase == GameState.Phase.SCOUTING and not", "not"),
    (LOCATION, "\tif session.is_signed(location.artist_id):\n", "\tif false:\n"),
    (LOCATION, "\tif session.is_rival(location.artist_id):\n", "\tif false:\n"),
    (LOCATION, "\t%NextButton.visible = talked\n", "\t%NextButton.visible = true\n"),
    (DIALOGUE, "\tif params[\"action\"] == Story.SIGNED:\n", "\tif false:\n"),
    (DIALOGUE, "%SkipButton.visible = _was_read and not _player.is_waiting_for_choice()", "%SkipButton.visible = not _player.is_waiting_for_choice()"),
    (DIALOGUE, "%SkipButton.visible = _was_read and not _player.is_waiting_for_choice()", "%SkipButton.visible = _was_read"),
    (DIALOGUE, "while _was_read and _player.advance():", "while _player.advance():"),
    (DIALOGUE, "\t\tcontext.history.add(_speaker_name(step), _text_of(step))\n", ""),
    (DIALOGUE, "\t\tcontext.history.add(\"你選擇\", label)\n", ""),
    (DIALOGUE, "\tif speed == 0.0:\n", "\tif false:\n"),
    (SESSION, "\tif is_refused(artist_id):\n\t\treturn Outcome.REFUSED\n\tvar talks: ContractTalks = state.candidates[artist_id].talks\n\tif not talks.is_open():\n\t\treturn Outcome.TALKS_CLOSED\n\tif share != talks.offer():", "\tvar talks: ContractTalks = state.candidates[artist_id].talks\n\tif not talks.is_open():\n\t\treturn Outcome.TALKS_CLOSED\n\tif share != talks.offer():"),
    (SESSION, "\tif is_refused(artist_id):\n\t\treturn Outcome.REFUSED\n\tvar talks: ContractTalks = state.candidates[artist_id].talks\n\tif talks.is_closed()", "\tvar talks: ContractTalks = state.candidates[artist_id].talks\n\tif talks.is_closed()"),
    (SESSION, "state.phase == GameState.Phase.SCOUTING and is_refused(artist_id) \\\n", "state.phase == GameState.Phase.SCOUTING \\\n"),
    (SESSION, "and not state.candidates[artist_id].relationship.has_event(_start_over_source())", "and true"),
    (SESSION, "\t\t\t\tif can_start_over(effect.artist):\n", "\t\t\t\tif true:\n"),
    (SESSION, "\"start_over@%d\" % state.prep_day", "\"start_over\""),
    (RELATIONSHIP_RULES, "event.approach == People.START_OVER or people", "people"),
    (RELATIONSHIP_RULES, "clampi(before + people.start_over[axis], 0, People.AXIS_MAX) - before", "people.start_over[axis]"),
    (PEOPLE_VALIDATOR, "gain >= 100 and gain <= MAX_START_OVER * 100", "true"),
    (PEOPLE_VALIDATOR, "_check(better >= 0,", "_check(true,"),
    (STORY_VALIDATOR, "scene[\"nodes\"].any(starts_over) or", "false or"),
    (STORY_VALIDATOR, "(_is_remembered(scene) and _choices_of(scene).any(starts_over))", "false"),
    (STORY, "(other != scene or scene.is_remembered) and", "true and"),
    (CONTRACT, "\t\t\treplace_with(Routes.DIALOGUE, {\"artist\": artist_id, \"action\": Story.REFUSE})\n", "\t\t\tpass\n"),
    (SERVICE, "[candidate.visits, candidate.relationship.events.size(), candidate.talks.moves.size()]", "[candidate.visits]"),
    (SERVICE, "return later.state.candidates[id].relationship.has_event(event.source)", "return event != null"),
    (TRANSITION, "\tmouse_filter = Control.MOUSE_FILTER_STOP\n", "\tpass\n"),
    (TRANSITION, "\twhile Time.get_ticks_msec() < unlock_at:\n\t\tawait get_tree().process_frame\n", ""),
    (TRANSITION, "elif kind == Motion.Kind.END_DAY:", "elif false:"),
    (TRANSITION, "from.asset_id == to.asset_id and from.tint == to.tint", "true"),
    (TRANSITION, "tween.tween_property(layer, \"modulate:a\", shown[index], seconds - out).set_delay(out)", "tween.tween_property(layer, \"modulate:a\", shown[index], seconds - out)"),
    (TRANSITION, "tween.tween_property(layer, \"modulate:a\", 0.0, seconds - out).set_delay(out)", "tween.tween_property(layer, \"modulate:a\", 0.0, seconds)"),
    (TRANSITION, "\tawait get_tree().process_frame\n\tawait get_tree().process_frame\n", "\tawait get_tree().process_frame\n"),
    (TRANSITION, "\t\t\tunlock_at = Time.get_ticks_msec() + guard_msec\n", "\t\t\tpass\n"),
    (MODAL, "\tif is_settling() and not event", "\tif false and not event"),
    (SCREEN, "not accepts_back or modal.is_settling()", "not accepts_back"),
    (TRANSITION, "seconds if layer is CharacterView else out", "out"),
    (TRANSITION, "\tto.modulate.a = 1.0\n", ""),
    (ART_VIEW, "\t_blend.tween_callback(func() -> void: _previous = null)\n", ""),
    (MODAL, "_confirm.visible or Time.get_ticks_msec() >= _settle_until", "true"),
    (TRANSITION, "\t\tunlock_at = _loaded_at + guard_msec\n", "\t\tpass\n"),
    (MODAL, " or Time.get_ticks_msec() < _settle_until:\n\t\treturn\n\tvar action", ":\n\t\treturn\n\tvar action"),
    (MODAL, "\t_center.mouse_behavior_recursive = Control.MOUSE_BEHAVIOR_DISABLED\n", ""),
    (MODAL, "\t\t_fade.tween_callback(hide)\n", "\t\tpass\n"),
    (MOTION, "return 0 if instant else GUARD_MSEC", "return 0"),
    (MOTION, "instant or not _settings.soft_transitions", "instant"),
    (REVENUE, "return gross * company_share / 100", "return (gross * company_share + 99) / 100"),
    (REVENUE, "return gross - company_part(gross, company_share)", "return gross * (100 - company_share) / 100"),
    (RULES, "entry.income = RevenueShare.company_part(action.gross, artist.contract.company_share)", "entry.income = RevenueShare.company_part(action.gross, catalog.share_percent)"),
    (RULES, "RevenueShare.artist_part(action.gross, artist.contract.company_share)", "RevenueShare.artist_part(action.gross, catalog.share_percent)"),
    (CONTRACT_RULES, "state.value(style.open_axis) < style.open_until", "false"),
    (CONTRACT_RULES, "clampi(band.company_share - style.gaps[step], lowest_share(terms), band.company_share)", "band.company_share"),
    (CONTRACT_RULES, "clampi(band.company_share - style.gaps[step], lowest_share(terms), band.company_share)", "band.company_share - style.gaps[step]"),
    (CONTRACT_RULES, "(top - score) * style.gaps.size() / (top - band.score + 1)", "0"),
    (CONTRACT_RULES, "\t\ttop = band.score - 1\n", ""),
    (CONTRACT_RULES, "return clampi(ceiling - STEP, lowest_share(terms), ceiling)", "return ceiling"),
    (CONTRACT_RULES, "\t\t\t\tleft = people.max_counters\n", "\t\t\t\tleft = 4\n"),
    (CONTRACT_RULES, "\t\t\t\tleft = 0\n\t\t\t\tis_broken = true\n", "\t\t\t\tis_broken = true\n"),
    (CONTRACT_RULES, "if is_broken and not had_second_chance:", "if is_broken:"),
    (CONTRACT_RULES, "if is_broken and not had_second_chance:", "if not had_second_chance:"),
    (CONTRACT_RULES, "and move.kind != ContractTalks.Kind.CONCEDED", "and true"),
    (CONTRACT_RULES, "\t\t\ttotal = 0\n", "\t\t\tpass\n"),
    (CONTRACT_RULES, "(style.plan_step if has_plan else STEP)", "style.plan_step"),
    (CONTRACT_RULES, "(style.plan_step if has_plan else STEP)", "STEP"),
    (CONTRACT_RULES, "if asked - offer <= (style.plan_step", "if asked - offer < (style.plan_step"),
    (CONTRACT_RULES, "\t\tif not has_plan:\n", "\t\tif true:\n"),
    (CONTRACT_RULES, "\tif asked <= ceiling:\n", "\tif asked <= ceiling + STEP:\n"),
    (CONTRACT_RULES, "if asked - ceiling >= style.greedy_over:", "if asked - ceiling > style.greedy_over:"),
    (CONTRACT_RULES, "if asked > ceiling and strain(style, talks) + STRAIN[kind] >= patience:", "if false:"),
    (CONTRACT_RULES, "if asked > ceiling and strain(style, talks)", "if strain(style, talks)"),
    (CONTRACT_RULES, "style.vague_strain if move.kind == ContractTalks.Kind.ASKED_WHY else ", ""),
    (CONTRACT_RULES, "mini(offer + (style.meet_step_planned if has_plan else style.meet_step), ceiling)", "offer + (style.meet_step_planned if has_plan else style.meet_step)"),
    (CONTRACT_RULES, "(style.meet_step_planned if has_plan else style.meet_step)", "style.meet_step"),
    (CONTRACT_RULES, "(style.meet_step_planned if has_plan else style.meet_step)", "STEP"),
    (CONTRACT_RULES, "return share in terms.shares()", "return share >= 25 and share <= 85"),
    (CONTRACT_RULES, "return terms.shares()[0]", "return 60"),
    (CONTRACT_RULES, "best_weekly_income(catalog, share) < catalog.rent", "false"),
    (CONTRACT_RULES, "(action.weekly_limit if action.weekly_limit > 0 else WeekPlan.SLOT_COUNT)", "WeekPlan.SLOT_COUNT"),
    (TALKS, "\tother.moves = moves.duplicate()\n", "\tother.moves = moves\n"),
    (TALKS, "\tother.basis = basis\n", ""),
    (TALKS, "\tif earlier.moves.size() > moves.size():\n\t\treturn false\n", ""),
    (TALKS, "return is_started() and moves[-1].kind in [Kind.BROKE, Kind.ENDED]", "return is_started() and moves[-1].kind == Kind.BROKE"),
    (SESSION, "\tif not talks.is_open():\n\t\treturn Outcome.TALKS_CLOSED\n\tif share != talks.offer():", "\tif share != talks.offer():"),
    (SESSION, "\tif share != talks.offer():\n\t\treturn Outcome.INVALID_SHARE\n", ""),
    (SESSION, "\tcontract.company_share = share\n", "\tcontract.company_share = catalog.share_percent\n"),
    (SESSION, "\tcontract.promises = promises_to(artist_id)\n", ""),
    (SESSION, "and not event.approach in result", ""),
    (SESSION, "\tif talks.is_closed() and talks.moves[-1].day == state.prep_day:\n\t\treturn Outcome.TOO_SOON\n", ""),
    (SESSION, "share_ceiling(artist_id) > talks.basis:", "share_ceiling(artist_id) >= talks.basis:"),
    (SESSION, "var is_outdated: bool = talks.is_closed() and talks.terms != catalog.people.current_terms", "var is_outdated: bool = false"),
    (SESSION, "var is_outdated: bool = talks.is_closed() and talks.terms != catalog.people.current_terms", "var is_outdated: bool = talks.is_closed()"),
    (SESSION, "var is_outdated: bool = talks.is_closed() and talks.terms", "var is_outdated: bool = talks.is_started() and talks.terms"),
    (SESSION, "\t\t\ttalks.terms = terms.id\n", "\t\t\tpass\n"),
    (SESSION, "talks.basis = _same_level(_terms_of(artist_id), terms, talks.basis)", "talks.basis = 0"),
    (SESSION, "talks.basis = _same_level(_terms_of(artist_id), terms, talks.basis)", "pass"),
    (SESSION, "\tcontract.terms = talks.terms\n", "\tcontract.terms = catalog.people.current_terms\n"),
    (SESSION, "at_signing(catalog.people, share_ceiling(artist_id), share)", "at_signing(catalog.people, share, share_ceiling(artist_id))"),
    (LOYALTY, "if ceiling - share >= concession.gap:", "if share - ceiling >= concession.gap:"),
    (LOYALTY, "if ceiling - share >= concession.gap:", "if ceiling - share > concession.gap:"),
    (LOYALTY, "clampi(people.loyalty_initial + concession.bonus, 0, MAXIMUM)", "people.loyalty_initial"),
    (ARTIST_STATE, "\tother.loyalty = loyalty\n", ""),
    (ARTIST_STATE, "\tother.loyalty = loyalty\n", "\tother.loyalty = loyalty + 5\n"),
    (PEOPLE, "return terms[talks.terms] if talks.is_started() else current()", "return current()"),
    (PEOPLE, "return terms[talks.terms] if talks.is_started() else current()", "return terms[\"trial\"]"),
    (SESSION, "maxi(talks.offer(), ContractRules.opening(", "maxi(0, ContractRules.opening("),
    (SESSION, "_add_move(artist_id, ContractTalks.Kind.REOPENED, talks.offer())", "_add_move(artist_id, ContractTalks.Kind.OPENED, talks.offer())"),
    (SESSION, "\tif talks.moves.size() != before:\n\t\texplored.emit()\n", ""),
    (SESSION, "\t\t_add_move(artist_id, ContractTalks.Kind.HEARD, talks.offer())\n\t\texplored.emit()\n", "\t\t_add_move(artist_id, ContractTalks.Kind.HEARD, talks.offer())\n"),
    (SESSION, "talks.is_open() and talks.moves[-1].kind == ContractTalks.Kind.OPENED:", "talks.is_open():"),
    (SESSION, "\tif turn != talks.moves.size():\n\t\treturn Outcome.STALE_TALKS\n", ""),
    (SESSION, "not ContractRules.is_share(_terms_of(artist_id), share) or share == talks.offer()", "share == talks.offer()"),
    (SESSION, "not ContractRules.is_share(_terms_of(artist_id), share) or share == talks.offer()", "not ContractRules.is_share(_terms_of(artist_id), share)"),
    (SESSION, "if share > talks.offer() and counters_left(artist_id) == 0:", "if false:"),
    (SESSION, "if share > talks.offer() and counters_left(artist_id) == 0:", "if counters_left(artist_id) == 0:"),
    (SESSION, "\t\tRelationshipRules.act(catalog.people, artist_id, state.candidates[artist_id].relationship, People.OVERREACH, \"talks@%d\" % talks.moves.size())\n", "\t\tpass\n"),
    (SESSION, "\t\t\t\t\tif state.candidates[effect.artist].talks.is_open():\n\t\t\t\t\t\t_review_offer(effect.artist, false)\n", ""),
    (SESSION, "and talks.moves[-1].kind != ContractTalks.Kind.OPENED and not is_refused(artist_id)", "and not is_refused(artist_id)"),
    (SESSION, "\ttalks.moves.append(move)\n\texplored.emit()\n", "\ttalks.moves.append(move)\n"),
    (SESSION, "\t_add_move(artist_id, ContractTalks.Kind.ENDED, state.candidates[artist_id].talks.offer())\n\texplored.emit()\n", "\t_add_move(artist_id, ContractTalks.Kind.ENDED, state.candidates[artist_id].talks.offer())\n"),
    (SESSION, "if ceiling != People.REFUSED and talks.offer() > ceiling:", "if false:"),
    (SESSION, "\tif is_at_table:\n\t\ttalks.basis = maxi(talks.basis, ceiling)\n", "\ttalks.basis = maxi(talks.basis, ceiling)\n"),
    (SESSION, "\tif is_at_table:\n\t\ttalks.basis = maxi(talks.basis, ceiling)\n", "\tpass\n"),
    (STORY, "step.is_at_table = scene.action in TABLE_ACTIONS", "step.is_at_table = false"),
    (CANDIDATE, "\tother.talks = talks.copy()\n", "\tother.talks = talks\n"),
    (CODEC, "\"company_share\": contract.company_share", "\"company_share\": 40"),
    (CODEC, "\"basis\": talks.basis", "\"basis\": 60"),
    (CODEC, "\t\ttalks.moves.append(ContractTalks.Move.new(day, kind, offer, asked))\n", "\t\tif kind in [ContractTalks.Kind.OPENED, ContractTalks.Kind.ENDED, ContractTalks.Kind.REOPENED]:\n\t\t\ttalks.moves.append(ContractTalks.Move.new(day, kind, offer, asked))\n"),
    (CODEC, "_check(talks.is_open() or starts,", "_check(true,"),
    (CODEC, "_check(kind != ContractTalks.Kind.REOPENED or talks.is_closed(),", "_check(true,"),
    (CODEC, "(terms.is_empty() or each.id == terms) and ContractRules.is_share(each, share)", "ContractRules.is_share(each, share)"),
    (CODEC, "(terms.is_empty() or each.id == terms) and ContractRules.is_share(each, share)", "each.id == _catalog.people.current_terms and ContractRules.is_share(each, share)"),
    (CODEC, "(terms.is_empty() or each.id == terms) and ContractRules.is_share(each, share)", "true"),
    (CODEC, "talks.terms if talks.moves.size() >= latest else \"\"", "talks.terms"),
    (CODEC, "talks.terms if talks.moves.size() >= latest else \"\"", "\"\""),
    (CODEC, "_check(artist.contract.terms == talks.terms or not talks.is_started(),", "_check(true,"),
    (CODEC, "_check(value.get(\"terms\") is String and value[\"terms\"] == \"\",", "_check(true,"),
    (CODEC, "\tartist.loyalty = _int(record, \"loyalty\", 0, LoyaltyRules.MAXIMUM)\n", "\tartist.loyalty = 50\n"),
    (CODEC, "\"loyalty\": state.artist.loyalty}", "\"loyalty\": 50}"),
    (CODEC, "_check(artist.contract.company_share == (talks.offer() if talks.is_open() else Contract.ORIGINAL_SHARE) and not talks.is_closed(),", "_check(true,"),
    (CODEC, "_check(offer == asked or not kind in [ContractTalks.Kind.ACCEPTED, ContractTalks.Kind.CONCEDED],", "_check(true,"),
    (CODEC, "_check(not kind in KEEPS_OFFER or offer == talks.offer(),", "_check(true,"),
    (CODEC, "_check(not talks.is_started() or candidate.has(CandidateState.Mark.AUDITIONED),", "_check(true,"),
    (CODEC, "_int(value, \"signed_day\", state.prep_day, state.prep_day)", "_int(value, \"signed_day\", 1, MAX_INT)"),
    (SERVICE, "and later.state.candidates[id].talks.continues(earlier.state.candidates[id].talks))", "and true)"),
    (PEOPLE_VALIDATOR, "and _check(int(value) % SHARE_STEP == 0,", "and _check(true,"),
    (PEOPLE_VALIDATOR, "_check(int(gap) >= previous,", "_check(true,"),
    (PEOPLE_VALIDATOR, "_check(People.OVERREACH in _approaches,", "_check(true,"),
    (PEOPLE_VALIDATOR, "and style[\"open_axis\"] != People.WARINESS", ""),
    (STORY_VALIDATOR, "if scene[\"action\"] in Story.TABLE_ACTIONS and returns == broke:", "if false:"),
    (STORY_VALIDATOR, "if not scene[\"action\"] in Story.TABLE_ACTIONS and str(_outcomes(scene[\"nodes\"])).contains(TABLE):", "if false:"),
    (STORY_VALIDATOR, "\t\treturn scene[\"action\"] == Story.REPLY\n", "\t\treturn true\n"),
    (SPOKEN, "85: \"八成五\"", "85: \"八成\""),
    (REVENUE, "return gross * company_share / 100", "return gross - gross * company_share / 100"),
    (SHARE_BAR, "_write(_artist, _artist_name, 100 - company_share, room)", "_write(_artist, _artist_name, company_share, room)"),
    (SHARE_BAR, "return size.x * company_share / 100.0", "return size.x * mini(company_share, 80) / 100.0"),
    (PEOPLE_VALIDATOR, "_check(previous <= int(style[\"plan_step\"]) * int(talks[\"counters\"]),", "_check(true,"),
    (PEOPLE_VALIDATOR, "_check(refusals.size() <= 1,", "_check(true,"),
    (STORY_VALIDATOR, "\t\"loyalty\": [\"artist\", \"at_least\"],\n", "\t\"loyalty\": [\"artist\"],\n"),
    (SPOKEN, "share(100 - talks.offer())", "share(talks.offer())"),
    (STORY, " and (action != REPLY or session.meets(scene.when))", ""),
    (TALKS_SCREEN, "func _ask_to_end() -> void:\n\tif _is_asked():\n", "func _ask_to_end() -> void:\n\tif false:\n"),
    (STORY, "return reply != null and reply.is_remembered", "return reply != null and reply.is_remembered and _was_started(session, reply)"),
    (TALKS_SCREEN, "func _accept() -> void:\n\tif _is_asked():\n", "func _accept() -> void:\n\tif false:\n"),
    (TALKS_SCREEN, "func _ask_to_propose() -> void:\n\tif _is_asked():\n", "func _ask_to_propose() -> void:\n\tif false:\n"),
    (TALKS_SCREEN, "%CounterButton.disabled = draft == offer or (draft > offer and left == 0)", "%CounterButton.disabled = false"),
    (TALKS_SCREEN, "clampi(draft + change, ContractRules.lowest_share(terms), ContractRules.highest_share(terms))", "draft + change"),
    (TALKS_SCREEN, "== GameSession.Outcome.OK:\n\t\t_talk_about(Story.REPLY)\n", "== GameSession.Outcome.OK:\n\t\tpass\n"),
    (TALKS_SCREEN, "0.0 if %WarningLabel.text.is_empty() else 1.0", "0.0"),
    (SESSION, "move.kind == talks.moves[-1].kind and move.day == talks.moves[-1].day)", "move.kind == talks.moves[-1].kind)"),
    (SESSION, "return talks.is_started() and talks.moves[-1].day == state.prep_day\n", "return talks.is_started()\n"),
    (LOCATION, "\tif talks.is_closed() and talks.moves[-1].day == session.state.prep_day:\n", "\tif false:\n"),
    (LOCATION, "\tif talks.is_closed() and talks.moves[-1].day == session.state.prep_day:\n", "\tif talks.is_closed():\n"),
    (LOCATION, "talks.is_closed() and not session.is_refused(id) else \"談談簽約\"", "talks.is_open() else \"談談簽約\""),
    (LOCATION, "\"改天再來吧。\" if session.is_refused(id) else \"明天可以重新談。\"", "\"明天可以重新談。\""),
    (TALKS_SCREEN, "\t\tbutton.remove_theme_stylebox_override(style)\n", ""),
    (TALKS_SCREEN, "_show_limit(%MoreButton, draft >= ", "_show_limit(%MoreButton, draft > "),
    (CODEC, "[ContractTalks.Kind.LOWERED, ContractTalks.Kind.CONCEDED] or offer < talks.offer()", "[ContractTalks.Kind.LOWERED, ContractTalks.Kind.CONCEDED] or true"),
    (CODEC, "(offer > talks.offer() and offer <= asked)", "(offer <= asked)"),
    (CODEC, "(offer > talks.offer() and offer <= asked)", "(offer > talks.offer())"),
    (TRANSITION, "\tif stays:\n\t\t_keep_paper(old, fresh)\n", ""),
    (TALKS_SCREEN, "\"接受 %d%%\" % offer", "\"接受 %d%%\" % draft"),
    (CONTRACT, "\tmatch context.service.session.sign_artist(artist_id, _share):\n", "\tmatch context.service.session.sign_artist(artist_id, 40):\n"),
    (CONTRACT, "\"\\n\" + warning if warning else \"\"", "\"\""),
    (CONTRACT, "\t%PromisesLabel.visible = not %PromisesLabel.text.is_empty()\n", "\t%PromisesLabel.visible = false\n"),
    (DIALOGUE, "\t\t\t\tcontext.service.session.hear_terms(artist_id)\n", "\t\t\t\tpass\n"),
    (DIALOGUE, "\telif params[\"action\"] in [Story.CONCERN, Story.DIRECTION, Story.REPLY] and talks.is_open():\n\t\t_return_to_table()\n", ""),
    (DIALOGUE, "\telif talks.moves[-1].kind == ContractTalks.Kind.OPENED:\n", "\telif false:\n"),
    (CHARACTER_VIEW, "return character_id == other.character_id and", "return false and"),
    (TRANSITION, "tween.tween_callback(layer.set_indexed.bind(\"modulate:a\", shown[index])).set_delay(seconds)", "pass"),
    (MOTION, "\tKind.END_DAY: 450,", "\tKind.END_DAY: 300,"),
    (SETTINGS, "\t\tsoft_transitions = saved[\"soft_transitions\"]\n", "\t\tpass\n"),
    (SETTINGS, "\"soft_transitions\": soft_transitions,", ""),
    (SCREEN, "\tis_ending_day = true\n", ""),
    (SHELL, "\told.accepts_back = false\n", ""),
    (READ_LOG, "[step.id, step.text.hash()]", "[step.id, 0]"),
    (READ_LOG, "\tfile.store_string(JSON.stringify(_seen.keys()))\n", ""),
    (HISTORY, "\t\tlines.pop_front()\n", "\t\tpass\n"),
    (DAY_WORDS, "if days >= entry[0]", "if days > entry[0]"),
    (DAY_WORDS, "ago(session.days_since_read(found.get_string(1)))", "ago(0)"),
    (STORY, "and not _is_waiting_for_tomorrow(session, scene)", ""),
    (STORY, "and other.artist == scene.artist and _was_played_today", "and _was_played_today"),
    (STORY, "\ttomorrow.end_day()\n", ""),
    (SESSION, "\t\t\tif meets(option.when):\n\t\t\t\tresult", "\t\t\tif true:\n\t\t\t\tresult"),
    (OFFICE, "%EndDayButton.visible = artist == null", "%EndDayButton.visible = true"),
    (SCREEN, "\tcontext.service.end_day()\n", ""),
    (PEOPLE_DATA, "\"setback_trust\": 4", "\"setback_trust\": 1"),
    (PROFILE, "\t\t%SignButton.disabled = true\n", ""),
    (PROFILE, "for fact: String in session.state.candidates[id].facts:", "for fact: String in texts:"),
    (SHELL, "_history[-1][\"route\"] != route or _history[-1][\"params\"] != params", "true"),
    (DIALOGUE, "\tif _player.step:\n\t\t_show_step()\n", "\t_show_step()\n"),
    (STORY_VALIDATOR, "return node.has(\"when\") or node.has(\"once\")", "return false"),
    (STORY_VALIDATOR, "not scene.has(\"when\") and not scene.get(\"daily\", false)):\n\t\t\t\t_errors.append(\"%s 的 %s 需要一個沒有條件、", "not scene.get(\"daily\", false)):\n\t\t\t\t_errors.append(\"%s 的 %s 需要一個沒有條件、"),
    (PROLOGUE, "\t\t_finish()\n\t\treturn\n", "\t\treturn\n"),
    (MAP, "\t%TravelButton.disabled = true\n", ""),
    (METER, "HIDDEN_TEXT if amount == GameSession.UNKNOWN else str(amount)", "str(amount)"),
    (SHELL, "\t_changing = true\n", ""),
    (SHELL, "\t\tget_viewport().set_input_as_handled()", "\t\tpass"),
    (TITLE, "\tcontext.service.close_game()\n", ""),
    (SCREEN, "\tif modal.is_open():\n\t\tmodal.close()\n\telse:\n\t\t_on_back()", "\t_on_back()"),
    (SCREEN, "go_back.call_deferred()", "go_back()"),
    (TITLE, "\tif warning.is_empty():\n", "\tif true:\n"),
    (TITLE, "%LoadButton.disabled = SaveStore.Slot.values().all(_is_empty)", "%LoadButton.disabled = false"),
    (SAVES, "\t\t\t\tLoadResult.Status.EMPTY:\n\t\t\t\t\t_save(slot)", "\t\t\t\tLoadResult.Status.EMPTY, LoadResult.Status.LOADED:\n\t\t\t\t\t_save(slot)"),
    (SAVES, "\t\t\t\tLoadResult.Status.DAMAGED:\n", "\t\t\t\tLoadResult.Status.NEWER_SCHEMA:\n"),
    (SAVES, "_tickets[slot].disabled = slot in AUTOMATIC", "_tickets[slot].disabled = false"),
    (SAVES, "\tif found.status == LoadResult.Status.RECOVERED:\n", "\tif false:\n"),
    (SAVES, "RECOVERY_TEXTS[found.source][0]", "RECOVERY_TEXTS[LoadResult.Source.BACKUP][0]"),
    (SAVES, "SaveTicket.RECOVERY_NAMES[found.source]", "SaveTicket.RECOVERY_NAMES[LoadResult.Source.BACKUP]"),
    (SAVES, "\t\tif loss:\n", "\t\tif false:\n"),
    (TICKET, "RECOVERY_NAMES[result.source]", "RECOVERY_NAMES[LoadResult.Source.BACKUP]"),
    # 美術載入與版面
    (ART, "return official if official else", "return"),
    (ART, "\t\tif has_official(face):\n", "\t\tif assets.has(face):\n"),
    (PORTRAIT, "\t\tif _texture == null:\n", "\t\tif false:\n"),
    (PORTRAIT, "height * asset.size.y / asset.size.x, height", "height, height"),
    (THEME, "UiTokens.TEXT_OUTLINE if (style[3] as Color).get_luminance() > 0.3 else 0", "0"),
    (LOCATION, "\t_character.zoom = location.figure_height\n", "\t_character.zoom = 0.9\n"),
    (ART, "return png if not ResourceLoader.exists(asset.file) and ResourceLoader.exists(png) else asset.file", "return asset.file"),
    (ART, "if assets.has(body_id(character_id, outfit)) else DEFAULT_OUTFIT", ""),
    (ART_VIEW, "maxf(view.x / image.x, view.y / image.y)", "minf(view.x / image.x, view.y / image.y)"),
    (SAFE, "UiTokens.EDGE_X + ceili(maxf(_applied.z, 0.0))", "UiTokens.EDGE_X"),
    (PIN, "Vector2(200, 158)", "Vector2(200, 240)"),
    (MAP_SCENE, "custom_minimum_size = Vector2(280, 112)", "custom_minimum_size = Vector2(280, 60)"),
    (DIALOGUE_SCENE, "anchor = Vector2(0.7, 0.3)", "anchor = Vector2(0.3, 0.6)"),
    # 培訓課程、能力階段、停課原因、行程查詢與公式版本
    (COURSES, "if value >= stage.from:", "if value > stage.from:"),
    (COURSES, "return first.order < second.order", "return first.order > second.order"),
    (COURSES_DATA, "{\"from\":550,\"percent\":50}", "{\"from\":551,\"percent\":50}"),
    (COURSES_DATA, "{\"from\":950,\"percent\":5}", "{\"from\":950,\"percent\":6}"),
    (COURSES_DATA, "\"name\":\"專業編舞\",\"ability\":\"dance\",\"level\":\"professional\",\"text\":\"為自己的歌編一段只屬於自己的舞。\",\"requires\":600", "\"name\":\"專業編舞\",\"ability\":\"dance\",\"level\":\"professional\",\"text\":\"為自己的歌編一段只屬於自己的舞。\",\"requires\":601"),
    # 每週堂數、已知天賦的副本
    (RULES, ">= catalog.courses.weekly_limit:", "> catalog.courses.weekly_limit:"),
    (RULES, ">= catalog.courses.weekly_limit:", ">= 3:"),
    (RULES, "return LedgerEntry.Reason.WEEKLY_LIMIT", "return LedgerEntry.Reason.LOCKED"),
    (RULES, "count += int(entry.stat == ability)", "count += int(entry.stat != \"\")"),
    (RULES, "count += int(entry.stat == ability)", "count += int(entry.stat == ability or entry.reason == LedgerEntry.Reason.LOCKED)"),
    (RULES, "_check_slot(catalog, state, planned, earlier)", "_check_slot(catalog, state, planned, [])"),
    (REPORT, ", LedgerEntry.Reason.WEEKLY_LIMIT:", ":"),
    (COURSES_DATA, "\"weekly_limit\":3", "\"weekly_limit\":4"),
    (COURSES_VALIDATOR, "validator._check_int(content[\"weekly_limit\"], 1, WeekPlan.SLOT_COUNT, \"weekly_limit\")", "pass"),
    (SESSION, "WeekRules.lessons_taken(earlier, course.ability)", "0"),
    (SESSION, "Vector2i(1, int(entry.stat != \"\"))", "Vector2i(1, 1)"),
    (SESSION, "\t\tresult.append(catalog.traits.all[id].copy())\n\treturn result\n\n\nfunc unknown", "\t\tresult.append(catalog.traits.all[id])\n\treturn result\n\n\nfunc unknown"),
    (TRAITS, "other.effects.append(effect.copy())", "other.effects.append(effect)"),
    (TRAITS, "other.abilities = abilities.duplicate()", "other.abilities = abilities"),
    (TRAITS, "\t\tother.lessons = lessons\n", ""),
    (LEDGER_WORDS, "[Abilities.NAMES[course.ability], weekly_limit]", "[Abilities.NAMES[course.ability], weekly_limit + 1]"),
    (LEDGER, "_check(not stopped.has(entry.stat), \"每週堂數用完之後又上了課\")", "pass"),
    (LEDGER, "_check(limit > 0 and ", "_check("),
    (LEDGER, "return count == limit)", "return true)"),
    (LEDGER, "return count <= limit)", "return true)"),
    (LEDGER, "[LedgerEntry.Reason.CAPPED, LedgerEntry.Reason.LOCKED, LedgerEntry.Reason.WEEKLY_LIMIT]", "[LedgerEntry.Reason.CAPPED, LedgerEntry.Reason.LOCKED]"),
    # 分段成長
    (ABILITY_RULES, "var left: int = work * common", "var left: int = work * (common / 100 * 100)"),
    (ABILITY_RULES, "left -= gained * price", "left -= gained * common / 100"),
    (ABILITY_RULES, "left -= gained * price", "left = left / price * price - gained * price"),
    (ABILITY_RULES, "if position < end or position == limit or left == 0:", "if position < end or position == limit:"),
    (ABILITY_RULES, "if position < end or position == limit or left == 0:", "if true:"),
    (ABILITY_RULES, "position % POINT if position < limit else 0", "position % POINT if position < limit - 1 else 0"),
    (ABILITY_RULES, "mini(cap, Abilities.MAXIMUM) * POINT", "cap * POINT"),
    (ABILITY_RULES, "mini(cap, Abilities.MAXIMUM) * POINT", "Abilities.MAXIMUM * POINT"),
    (ABILITY_RULES, "\t\tif index > 0:\n\t\t\tgrowth.crossed.append(stages[index])\n", ""),
    (ABILITY_RULES, "if result > COMMON_LIMIT:", "if false:"),
    (COURSES, "\t\tif value >= stage.from:\n\t\t\tresult.clear()\n", ""),
    (COURSES, "other.gain = gain", "other.gain = cost"),
    (SESSION, "offer.course = course.copy()", "offer.course = course"),
    (SESSION, " or entry.crossed.any(func(stage: Vector2i) -> bool: return stage.y < 100)", ""),
    (RULES, "\t\tentry.crossed = growth.crossed\n", ""),
    (RULES, "catalog.courses.stages_from(entry.ability_before)", "catalog.courses.stages_from(entry.ability_before).slice(0, 1)"),
    (ENTRY, "crossed.duplicate()", "crossed"),
    (LOADER, "errors = CoursesValidator.validate_names(courses, traits)", "pass"),
    (COURSES_VALIDATOR, "_check(AbilityRules.common_multiple(steps) > 0", "_check(true"),
    (COURSES_VALIDATOR, "if course[\"name\"] in names:", "if false:"),
    (LEDGER, "_check(entry.formula != LedgerEntry.Formula.NONE, \"訓練沒有公式版本\")", "pass"),
    (LEDGER, " and entry.crossed == growth.crossed", ""),
    (LEDGER, "if not _check(AbilityRules.common_multiple(stages) > 0, \"能力階段的效率不合理\"):", "if false:"),
    (LEDGER, "_is_int(stage[0], previous + 1, Abilities.MAXIMUM)", "_is_int(stage[0], 0, MAX_INT)"),
    (LEDGER, "_is_int(stage[1], 1, MAX_PERCENT)", "_is_int(stage[1], 0, MAX_PERCENT)"),
    (LEDGER, "(value as Array).size() <= MAX_CROSSED", "true"),
    (LEDGER, "if entry.formula == LedgerEntry.Formula.SEGMENTED:", "if true:"),
    (LEDGER, "_check(planned != \"\", \"只有課程會因為門檻、上限或每週堂數改為休息\")", "planned != \"\""),
    (COURSES_VALIDATOR, "stages.size() <= LedgerAudit.MAX_CROSSED + 1", "true"),
    (LEDGER, "and entry.crossed.is_empty() and entry.rest == 0", "and entry.rest == 0"),
    (LEDGER, "entry.condition == 0 and entry.crossed.is_empty() and entry.rest % LEGACY_REST == 0", "entry.condition == 0 and entry.rest % LEGACY_REST == 0"),
    (RULES, "catalog.courses.stage_percent(entry.ability_before)", "100"),
    (RULES, "if value < planned.course.requires:", "if value <= planned.course.requires:"),
    (RULES, "if value < planned.course.requires:", "if false:"),
    (RULES, "if value >= state.candidates[state.artist.id].potential.caps[planned.course.ability]:", "if false:"),
    (RULES, "return LedgerEntry.Reason.CAPPED", "return LedgerEntry.Reason.LOCKED"),
    (REPORT, "LedgerEntry.Reason.LOCKED, LedgerEntry.Reason.CAPPED, LedgerEntry.Reason.WEEKLY_LIMIT:", "LedgerEntry.Reason.WEEKLY_LIMIT:"),
    (SESSION, "if action.course and not action.course.is_open:", "if false:"),
    (SESSION, "\t\tif not course.is_open:\n\t\t\tcontinue\n", ""),
    (SESSION, "WeekRules.run_slots(catalog, before, slot)\n\tfor course", "WeekRules.run_slots(catalog, before, 0)\n\tfor course"),
    (SESSION, "WeekRules.run_slot(catalog, before.copy(), slot, course.id, earlier)", "WeekRules.run_slot(catalog, before, slot, course.id, earlier)"),
    (SESSION, "WeekRules.run_slot(catalog, before.copy(), slot, course.id, earlier)", "WeekRules.run_slot(catalog, before.copy(), slot, course.id, [])"),
    (SESSION, "offer.can_join() and offer.gain == 0", "offer.gain == 0"),
    (SESSION, "catalog.courses.stage_percent(offer.value) < 100", "catalog.courses.stage_percent(offer.value) <= 100"),
    (SESSION, "before.artist.fatigue >= catalog.tired_fatigue", "state.artist.fatigue > catalog.tired_fatigue"),
    (LEDGER_WORDS, "[Abilities.NAMES[course.ability], course.requires, value]", "[Abilities.NAMES[course.ability], value, course.requires]"),
    (COURSES_VALIDATOR, "course[\"open\"] and course[\"requires\"] == 0", "course[\"open\"]"),
    (COURSES_VALIDATOR, "stage[\"percent\"] <= percent", "true"),
    (COURSES_VALIDATOR, " and first[\"gain\"] < second[\"gain\"]", ""),
    (COURSES_VALIDATOR, "{\"id\": actions.duplicate(),", "{\"id\": [],"),
    (LOADER, "loaded.add_courses(Courses.from_data(courses))", "loaded.add_courses(Courses.from_data({\"stages\": courses[\"stages\"], \"courses\": courses[\"courses\"].slice(1)}))"),
    (LEDGER, "_check(entry.formula >= _latest_formula, \"較舊公式的紀錄出現在新公式之後\")", "pass"),
    (LEDGER, " and entry.rest % LEGACY_REST == 0", ""),
    (LEDGER, "entry.effect > 0 and entry.gain == 0 and entry.stage == 0", "entry.effect > 0"),
    (LEDGER, "entry.ability_before < cap and entry.ability_after == growth.value and entry.rest == growth.rest", "entry.ability_after == growth.value"),
    (LEDGER, "entry.ability_before < cap and entry.ability_after == growth.value", "entry.ability_before < cap"),
    (LEDGER, "if not _check(entry.gain > 0 and entry.stage > 0 and entry.effect > 0 and entry.condition > 0, \"訓練沒有成長倍率\"):", "if false:"),
    (LEDGER, "(artist.abilities[planned] == expected.candidates[artist.id].potential.caps[planned])", "true"),
    (CODEC, "\t\t\"condition\": entry.condition,\n", "\t\t\"condition\": entry.stage,\n"),
    # 天賦的抽取、倍率、零頭、揭露與畫面
    (TRAIT_RULES, "\t\tif ticket <= 0:\n\t\t\treturn rarity.id", "\t\tif ticket < 0:\n\t\t\treturn rarity.id"),
    (TRAIT_RULES, " and not item.id in owned", ""),
    (TRAIT_RULES, "\t\t\t\tand not owned.any(func(id: String) -> bool: return rules.are_conflicting(id, item.id)):", "\t\t\t\tand true:"),
    (TRAIT_RULES, "\tresult.sort()\n", ""),
    (TRAIT_RULES, "Traits.Kind.NEGATIVE, \"\", result.cores + result.positives,", "Traits.Kind.NEGATIVE, \"\", result.cores,"),
    (TRAIT_RULES, "_stream(rules, seed_value, RARITY, artist_id, \"positive%d\" % draw)", "_stream(rules, seed_value, RARITY, artist_id, \"positive\")"),
    (TRAIT_RULES, "[\"generation\", str(rules.generation), purpose, artist_id, draw]", "[\"generation\", str(rules.generation), purpose, draw]"),
    (TRAIT_RULES, "clampi(total, rules.lowest_percent, rules.highest_percent)", "total"),
    (TRAIT_RULES, "\t\ttotal += bonus(rules.all[id], during)\n", "\t\ttotal = total * (FULL_PERCENT + bonus(rules.all[id], during)) / FULL_PERCENT\n"),
    (TRAIT_RULES, "during.order >= effect.amount", "during.order > effect.amount"),
    (TRAIT_RULES, "during.order <= effect.amount", "during.order < effect.amount"),
    (TRAIT_RULES, "during.value < effect.amount", "during.value <= effect.amount"),
    (TRAIT_RULES, "during.value >= effect.amount", "during.value > effect.amount"),
    (TRAIT_RULES, "previous != \"\" and previous != ability", "previous != ability"),
    (TRAIT_RULES, "entries[-1].stat == ability", "previous == ability"),
    (TRAIT_RULES, " or not contributes(rules, candidate.traits, id, during)", ""),
    (TRAIT_RULES, "not contributes(rules, candidate.traits, id, during)", "bonus(item, during) == 0"),
    (TRAIT_RULES, ">= item.lessons", "> item.lessons"),
    (TRAIT_RULES, "\t\t\tcandidate.trait_progress.erase(id)\n", ""),
    (TRAIT_RULES, "if rules.all[id].reveal == moment:", "if true:"),
    (TRAITS, "[[first, second], [second, first]]", "[[first, second]]"),
    (TRAITS_DATA, "\"weight\":50", "\"weight\":51"),
    (RULES, "artist.rests[course.ability], entry.gain", "0, entry.gain"),
    (RULES, "\t\tartist.rests[course.ability] = growth.rest\n", ""),
    (RULES, "TraitRules.lesson(earlier, ", "TraitRules.lesson([], "),
    (ARTIST_STATE, "\tother.rests = rests.duplicate()\n", "\tother.rests = rests\n"),
    (CANDIDATE, "known_traits.duplicate()", "known_traits"),
    (CANDIDATE, "trait_progress.duplicate()", "trait_progress"),
    (SESSION, "for moment: Traits.Reveal in [Traits.Reveal.AUDITION, Traits.Reveal.SIGNING]:", "for moment: Traits.Reveal in [Traits.Reveal.AUDITION]:"),
    (SESSION, "\t\t\t\t\tTraitRules.reveal(catalog.traits, state.candidates[effect.artist], Traits.Reveal.AUDITION)\n", "\t\t\t\t\tpass\n"),
    (SESSION, "for id: String in state.candidates[artist_id].known_traits:", "for id: String in state.candidates[artist_id].traits.ids():"),
    (LEDGER, "_check(state.artist.rests[ability] == 0 or ", "_check(true or "),
    (LEDGER, "_check(expected.artist.rests == state.artist.rests, \"藝人成長的零頭與帳本不符\")", "pass"),
    (CODEC, " and not candidate.known_traits.has(hidden)", ""),
    (CODEC, "TraitSet.FROM_OLD_SAVE, _catalog.traits.generation)", "TraitSet.FROM_OLD_SAVE, MAX_INT)"),
    (TRAITS_VALIDATOR, "total == 100", "true"),
    (TRAITS_VALIDATOR, ".size() > 1 + worst", ".size() > 0"),
    (TRAITS_VALIDATOR, "_check(negatives > TraitSet.POSITIVES", "_check(negatives >= 0 * TraitSet.POSITIVES"),
    (TRAITS_VALIDATOR, "or not _is_opposite(item, other) or", "or true or"),
    (TRAITS_VALIDATOR, "not rules.are_conflicting(core[0], core[1])", "true"),
    (TRAITS_VALIDATOR, "== Traits.Reveal.AUDITION).size() == 1", "== Traits.Reveal.AUDITION).size() >= 0"),
    (TRAIT_PANEL, "HIDDEN_HINT if can_learn else RIVAL_HINT", "HIDDEN_HINT"),
    (PROFILE, "[%AbilityTab, %NotesTab], [%NotesTab, %TraitTab], ", ""),
    ("data/world.json", "出了錯也接得住", "臨場反應快"),
    (TRAIT_WORDS, "%+d%%\" % [_condition(catalog, effect), target, effect.percent]", "%+d%%\" % [_condition(catalog, effect), target, absi(effect.percent)]"),
    (TRAIT_PANEL, "words.get_combined_minimum_size().y + 8.0", "0.0"),
    (TRAIT_PANEL, "\tselect(0)\n", ""),
    (TRAIT_ICON, "rules.rarities.find(rules.rarity_of(known)) + 1", "1"),
    (PROFILE, "[Tab.TRAITS, %Traits, %TraitTab]", "[Tab.TRAITS, %Traits, %NotesTab]"),
    # 六維能力的產生、等級與成長
    (ABILITY_RULES, "if value >= grade.from:", "if value > grade.from:"),
    (ABILITY_RULES, "var position: int = value * POINT + rest", "var position: int = value * POINT"),
    (ABILITY_RULES, "in aptitude.rolls - 1:", "in 0:"),
    (ABILITY_RULES, "maxi(cap, next) if aptitude.keeps_highest else mini(cap, next)", "maxi(cap, next)"),
    (ABILITY_RULES, "rng.roll(span.cap_from, span.cap_to)\n\t\tfor", "rng.roll(span.cap_from + 1, span.cap_to)\n\t\tfor"),
    (ABILITY_RULES, "ticket -= aptitude.weight\n\t\tif ticket <= 0:", "ticket -= aptitude.weight\n\t\tif ticket < 0:"),
    (ABILITY_RULES, "[\"generation\", str(rules.generation), purpose, artist_id, ability]", "[\"generation\", str(rules.generation), purpose, ability]"),
    (ABILITY_RULES, "[\"generation\", str(rules.generation), purpose, artist_id, ability]", "[\"generation\", str(rules.generation), purpose, artist_id]"),
    (ABILITY_RULES, "[\"generation\", str(rules.generation), purpose, artist_id, ability]", "[\"generation\", purpose, artist_id, ability]"),
    (ABILITY_RULES, "_stream(rules, seed_value, CAP, artist_id, ability)", "_stream(rules, seed_value, START, artist_id, ability)"),
    (RNG, "[seed_value, \"/\".join(names)]", "[0, \"/\".join(names)]"),
    (RNG, ".sha256_buffer().decode_s64(0)", ".sha256_buffer().decode_u8(0)"),
    (ABILITIES_DATA, "\"weight\":45,\"rolls\":2", "\"weight\":45,\"rolls\":1"),
    (ABILITIES_DATA, "{\"id\":\"B\",\"from\":400}", "{\"id\":\"B\",\"from\":401}"),
    (ABILITIES_DATA, "\"act\":{\"start\":[80,200],\"cap\":[550,850]}", "\"act\":{\"start\":[80,200],\"cap\":[550,851]}"),
    (ABILITIES_DATA, "\"charm\":{\"start\":[240,340]", "\"charm\":{\"start\":[241,340]"),
    (SESSION, "game_catalog.artists[id].template, seed_value, id)", "game_catalog.artists[id].template, int(Time.get_ticks_usec()), id)"),
    (SESSION, "game_catalog.artists[id].template, seed_value, id)", "game_catalog.artists[id].template, seed_value, str(initial.candidates.size()))"),
    (SESSION, "\t\treturn state.candidates[artist_id].potential.start[ability]\n", "\t\treturn state.candidates[artist_id].potential.caps[ability]\n"),
    (RULES, "candidate.potential.caps[course.ability]", "Abilities.MAXIMUM"),
    (CANDIDATE, "\tother.potential = potential\n", ""),
    (ARTIST_STATE, "potential.start.duplicate()", "potential.start"),
    (ARTIST_STATE, "potential.start.duplicate()", "potential.caps.duplicate()"),
    (CODEC, "\"start\": potential.start.duplicate(), \"caps\"", "\"start\": potential.caps.duplicate(), \"caps\""),
    (CODEC, "_int(value[\"start\"], ability, 0, potential.caps[ability])", "_int(value[\"start\"], ability, 0, Abilities.MAXIMUM)"),
    (CODEC, "_int(value[\"caps\"], ability, 0, Abilities.MAXIMUM)", "_int(value[\"caps\"], ability, 0, MAX_INT)"),
    (CODEC, "_catalog.abilities.aptitude(value[\"aptitude\"]) != null", "true"),
    (CODEC, "Potential.FROM_OLD_SAVE, _catalog.abilities.generation)", "Potential.FROM_OLD_SAVE, MAX_INT)"),
    (CODEC, "_int(record, ability, 0, state.candidates[id].potential.caps[ability])", "_int(record, ability, 0, MAX_INT)"),
    (STORE, "if _keep_original(slot, suffix, existing) != OK:", "if false:"),
    (SERVICE, "_store.clear(SaveStore.Slot.EXPLORE, catalog)", "_store.delete(SaveStore.Slot.EXPLORE)"),
    (CANDIDATES, "\tfirst.focus_neighbor_right = first.get_path_to(second)\n", ""),
    (STORE, "return _keep_copy(original.bytes, path(slot, \".v%d.%s\" % [existing.schema, _sha256(original.bytes).left(16)]))", "return OK"),
    (STORE, "return _keep_copy(original.bytes, path(slot, \".v%d.%s\" % [existing.schema, _sha256(original.bytes).left(16)]))", "return _files.write(path(slot, \".v%d.%s\" % [existing.schema, _sha256(original.bytes).left(16)]), original.bytes)"),
    (STORE, "path(slot, \".v%d.%s\" % [existing.schema, _sha256(original.bytes).left(16)])", "path(slot, \".v%d.%s\" % [existing.schema, \"0\"])"),
    (STORE, "existing.status != LoadResult.Status.LOADED or existing.schema >= SaveMigrations.CURRENT_SCHEMA", "existing.schema >= SaveMigrations.CURRENT_SCHEMA"),
    (STORE, "\t\t\t\t_remove_if_exists(kept)\n\t\t\t\treturn error", "\t\t\t\treturn error"),
    (STORE, "for attempt: int in KEPT_NAMES:", "for attempt: int in KEPT_NAMES + 1:"),
    (STORE, "\t\tnames.append(kept.get_file())\n\t\treturn OK\n\treturn ERR_ALREADY_EXISTS", "\t\tnames.append(kept.get_file())\n\t\treturn OK\n\treturn OK"),
    (STORE, "if result.status == LoadResult.Status.LOADED and not is_old:", "if result.status == LoadResult.Status.LOADED:"),
    (ABILITIES_VALIDATOR, "_check(total == 100,", "_check(true,"),
    (ABILITIES_VALIDATOR, "span[\"start\"][1] <= span[\"cap\"][0]", "true"),
    (ABILITIES_VALIDATOR, "lowest[ability][0] >= lowest[other][0] and lowest[ability][1] >= lowest[other][1]", "true"),
    (ABILITIES_VALIDATOR, "(previous >= 0 or int(grade[\"from\"]) == 0)", "true"),
    (METER, "minf(area.y * 0.22, pitch * 0.25)", "area.y * 0.22"),
    # 雷達圖與人物資料
    (RADAR, "return value > LOW_LIMIT", "return value >= LOW_LIMIT"),
    (RADAR, "if scale_mode == Mode.HIGH or exceeds_low(shown)", "if scale_mode == Mode.HIGH or scale_mode == Mode.AUTO and exceeds_low(shown)"),
    (RADAR, "if scale_mode == Mode.HIGH or exceeds_low(shown)", "if exceeds_low(shown)"),
    (RADAR, "return shown.any(func(each: Series) -> bool: return each.values", "return shown.slice(0, 1).any(func(each: Series) -> bool: return each.values"),
    (RADAR, "Vector2.UP.rotated(TAU", "Vector2.UP.rotated(-TAU"),
    (RADAR, "each.values.has(ability) and each.values.has(_next(ability))", "each.values.has(ability)"),
    (RADAR, "not each.is_dashed and each.values.size() == Abilities.IDS.size()", "not each.is_dashed"),
    (RADAR, "not each.is_dashed and each.values.size() == Abilities.IDS.size()", "each.values.size() == Abilities.IDS.size()"),
    (RADAR, "if not _is_known(ability):\n\t\treturn HIDDEN_TEXT", "if not _is_known(ability):\n\t\treturn \"0 F\""),
    (RADAR, "not series.is_empty() and series[0].values.has(ability)", "series.any(func(each: Series) -> bool: return each.values.has(ability))"),
    (PROFILE, "\t\ttab.focus_neighbor_top = tab.get_path_to(back)\n", "\t\tpass\n"),
    (PROFILE, "\t\tpair[0].focus_neighbor_right = pair[0].get_path_to(pair[1])\n", ""),
    (RADAR, "_limit_label.text = str(limit())", "_limit_label.text = str(LOW_LIMIT)"),
    (RADAR, "ends.x / 2.0 - GAP, 0.0, MAX_INSET)", "ends.x / 2.0 - GAP, MAX_INSET, MAX_INSET)"),
    (RADAR, "var lift: float = GAP + inset * tan(PI / 6.0)", "var lift: float = GAP"),
    (PROFILE, "earlier[ability] -= gains[ability]", "earlier[ability] += gains[ability]"),
    (PROFILE, "\tif not gains.is_empty():\n", "\tif true:\n"),
    (PROFILE, "elif before and before != _chart.limit():", "elif false:"),
    (PROFILE, "elif before and before != _chart.limit():", "elif before:"),
    (PROFILE, "%LowButton.disabled = RadarChart.exceeds_low(shown)", "%LowButton.disabled = false"),
    (PROFILE, "\tcontext.radar_mode = mode\n", ""),
    (PROFILE, "show_tab(Tab.NOTES if session.known_abilities(artist_id).is_empty() else Tab.ABILITIES)", "show_tab(Tab.ABILITIES)"),
    (PROFILE, "entry[1].visible = entry[0] == tab", "entry[1].visible = entry[0] <= tab"),
    (SESSION, "if known_ability(artist_id, ability) != UNKNOWN:", "if true:"),
    (SESSION, "if is_signed(artist_id) and not state.ledger.is_empty():", "if not state.ledger.is_empty():"),
    (SESSION, "report(state.ledger.keys().max()).ability_gains", "report(state.ledger.keys().min()).ability_gains"),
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
    # P1.4-PRE：五條路徑的深層副本、依 ID 選擇，以及主亂數的還原。
    (SESSION, "return _terms_of(artist_id).copy()", "return _terms_of(artist_id)"),
    (SESSION, "return decided.copy() if decided else null", "return decided"),
    (SESSION, "result.append(option.copy())", "result.append(option)"),
    (SESSION, "return step.copy() if step else null", "return step"),
    (SESSION, "return _story.scenes[scene_id].copy() if", "return _story.scenes[scene_id] if"),
    (STORY, "result.append(condition.copy())", "result.append(condition)"),
    (STORY, "result.append(effect.copy())", "result.append(effect)"),
    (STORY, "other.options.append(option.copy())", "other.options.append(option)"),
    (STORY, "other.steps.append(step.copy())", "other.steps.append(step)"),
    (STORY, "\t\tother.guest_name = guest_name\n", ""),
    (STORY, "\t\tother.at_least = at_least\n", ""),
    (PEOPLE, "other.bands.append(band.copy())", "other.bands.append(band)"),
    (PEOPLE, "other.styles[artist] = styles[artist].copy()", "other.styles[artist] = styles[artist]"),
    (PEOPLE, "other.gaps = gaps.duplicate()", "other.gaps = gaps"),
    (PEOPLE, "\t\tother.greedy_over = greedy_over\n", ""),
    (SESSION, "if option.id == option_id and meets(option.when):", "if option.id == option_id:"),
    (SESSION, "if option.id == option_id and meets(option.when):", "if meets(option.when):"),
    (SESSION, "\treturn _step != null and _is_shown and _step.id == step_id\n", "\treturn _step != null and _is_shown\n"),
    (SESSION, "\treturn _step != null and _is_shown and _step.id == step_id\n", "\treturn _step != null and _step.id == step_id\n"),
    (SESSION, "\treturn _step != null and not _is_shown and _step.id == step_id\n", "\treturn _step != null and not _is_shown\n"),
    (SESSION, "\tif not _is_arriving(step_id) or _is_passed_over(_step):\n", "\tif not _is_arriving(step_id):\n"),
    (SESSION, "\tif not _is_arriving(step_id) or not _is_passed_over(_step):\n", "\tif not _is_arriving(step_id):\n"),
    (SESSION, "if _story and not _is_story_closed else null", "if _story else null"),
    (PLAYER, " and _session.is_playing(_playback)", ""),
    (PLAYER, "\t\tpush_warning(\"StoryPlayer.step 只能讀取\")\n", "\t\t_step_id = _value.id if _value else \"\"\n"),
    (PLAYER, "\t\tpush_warning(\"StoryPlayer.scene 只能讀取\")\n", "\t\t_scene_id = _value.id if _value else \"\"\n"),
    (SERVICE, "\t\tsession.close_story()\n", ""),
    (SERVICE, "\tsession.use_story(story)\n", ""),
    (DIALOGUE, "\t\t_offer()\n\t\t_open_choices()\n", "\t\tpass\n"),
    (DIALOGUE, "(_player.advance() or _player.step == null)", "_player.advance()"),
    (RNG, "\trng._generator.state = (saved[\"rng_state\"] as String).to_int()\n", ""),
    (CODEC, "GameSession.new(_catalog, state, random)", "GameSession.new(_catalog, state, SeededRng.new((body[\"seed\"] as String).to_int()))"),
    # P1.4B：每週行程、預覽與週報的查詢
    (SESSION, "return state.artist.fatigue if state.artist else 0", "return 0"),
    (SESSION, "return state.plan.copy() if state.phase == GameState.Phase.PLANNING else", "return state.plan if state.phase == GameState.Phase.PLANNING else"),
    (SESSION, "return state.plan.copy() if state.phase == GameState.Phase.PLANNING else WeekPlan.new(state.week)", "return state.plan.copy()"),
    (SESSION, "\tif plan.week != state.week or not _has_valid_slots(plan):\n\t\treturn result\n", ""),
    (SESSION, "\tif not _has_valid_slots(plan):\n\t\treturn Outcome.SLOT_OUT_OF_RANGE\n", ""),
    (SESSION, "if action.weekly_limit > 0 and count", "if count"),
    (SESSION, "problem.reason = reason", "problem.reason = Outcome.UNKNOWN_ACTION"),
    (SESSION, "Catalog.Action.COURSE if action and action.course else id", "id"),
    (SESSION, "for kind: String in [Catalog.Action.COURSE] + others + [Catalog.REST]:", "for kind: String in found:"),
    (SESSION, "action.course or action.event_only or not action.is_offered", "action.course or action.event_only"),
    (SESSION, "action.course or action.event_only or not action.is_offered", "action.course or not action.is_offered"),
    (SESSION, "return other != slot and plan.action_at(other)", "return plan.action_at(other)"),
    (SESSION, "\t\toffer.outcome = check_plan(changed)\n", ""),
    (SESSION, "WeekRules.run_slot(catalog, before.copy(), slot, action.id, earlier)", "WeekRules.run_slot(catalog, before, slot, action.id, earlier)"),
    (SESSION, "WeekRules.run_slots(catalog, before, slot)\n\tfor action", "WeekRules.run_slots(catalog, before, 0)\n\tfor action"),
    (SESSION, "result.debt_weeks = settled.debt_weeks", "result.debt_weeks = state.debt_weeks"),
    (SESSION, "result.is_bankrupt = _is_bankrupt(settled)", "result.is_bankrupt = is_bankrupt()"),
    (SESSION, "result.is_final = _is_final(settled)", "result.is_final = result.is_bankrupt"),
    (SESSION, "for index: int in range(slot - 1, -1, -1):", "for index: int in range(20, -1, -1):"),
    (SESSION, "\tfor index: int in range(slot - 1, -1, -1):\n\t\tif report.entries[index].stat == ability:\n\t\t\treturn report.entries[index].ability_after\n", ""),
    (SESSION, "for week: int in range(report.week - 1, 0, -1):", "for week: int in range(state.week - 1, 0, -1):"),
    (SESSION, "for week: int in range(report.week - 1, 0, -1):", "for week: int in []:"),
    (SESSION, "course.is_open and growth.before < course.requires", "growth.before < course.requires"),
    (SESSION, "growth.before < course.requires and", "growth.before <= course.requires and"),
    (SESSION, "course.requires <= growth.after:", "course.requires < growth.after:"),
    (SESSION, "growth.unlocked.append(course.copy())", "growth.unlocked.append(course)"),
    (SESSION, "growth.before = lessons[0].ability_before", "growth.before = lessons[-1].ability_before"),
    (REPORT, "\tif entry.slot != LedgerEntry.NO_SLOT:\n", "\tif true:\n"),
    (REPORT, "maxi(report.fatigue_peak, first.fatigue_before)", "report.fatigue_peak"),
    (OFFER, "maxi(course.requires - value, 0)", "course.requires - value"),
    (ACTIVITY, "outcome == GameSession.Outcome.WEEKLY_LIMIT", "false"),
    (CATALOG, "return actions[action_id].name if actions.has(action_id) else \"\"", "return actions[action_id].name if actions.has(action_id) else action_id"),
    (OPENING_DATA, ",\"offered\":false", ""),
    (CONTENT_VALIDATOR, "\t_check_text(action, \"name\", label)\n", ""),
    (CONTENT_VALIDATOR, "[\"event_only\", \"offered\"]:", "[\"event_only\"]:"),
    (CONTENT_VALIDATOR, "\"weekly_limit\", \"event_only\", \"offered\"]:", "\"weekly_limit\", \"event_only\"]:"),
    (STORY, "session.state.phase != GameState.Phase.PLANNING or not session.state.ledger.is_empty()", "session.state.phase != GameState.Phase.PLANNING"),
    (STORY, "scene != null and _chain(scene).any(func(part: Scene) -> bool: return not _was_finished(session, part))", "scene != null"),
    (SESSION, "\tlearner.known_traits.clear()\n", ""),
    (SESSION, "\tlearner.trait_progress.clear()\n", ""),
    (SESSION, "\t\t\tearlier.append(entry)\n", ""),
    (SESSION, "entry.fatigue_before >= catalog.tired_fatigue))", "false))"),
    (REPORT, "entry.fatigue_before >= tired_fatigue if entry.formula", "false if entry.formula"),
    (REPORT, " else entry.condition < 100):", " else entry.fatigue_before > tired_fatigue):"),
    (SESSION, "\t\t\t\t\tresult.append(catalog.traits.all[id].copy())", "\t\t\t\t\tresult.append(catalog.traits.all[id])"),
    (SESSION, " or state.candidates[state.artist.id].traits.generation == 0:", ":"),
    (SESSION, "\tif not is_same:\n\t\tresult.clear()\n", ""),
    (SESSION, "\t\t\t\tif not id in known:\n", "\t\t\t\tif true:\n"),
    # P1.4B：排程草稿與簽約後劇情的保存
    (SERVICE, "hash([game.state.week, game.state.phase, plan,", "hash([game.state.phase, plan,"),
    (SERVICE, "hash([game.state.week, game.state.phase, plan,", "hash([game.state.week, plan,"),
    (SERVICE, "hash([game.state.week, game.state.phase, plan,", "hash([game.state.week, game.state.phase,"),
    (SERVICE, "\t\tplan.append(game.state.plan.action_at(slot))\n", "\t\tplan.append(str(game.state.plan.slots))\n"),
    (SERVICE, "\t\t_saved_progress = _progress_of(session)\n\t\t_has_lost_copy", "\t\t_has_lost_copy"),
    (SERVICE, "return session != null and _kept_in == _automatic_slot() and not has_unsaved_progress()", "return session != null and not has_unsaved_progress()"),
    (SERVICE, "return session != null and _kept_in == _automatic_slot() and not has_unsaved_progress()", "return session != null and _kept_in == _automatic_slot()"),
    (SERVICE, "risk.is_only_draft = is_continued and _drops_draft(next, found.session)", "risk.is_only_draft = false"),
    (SERVICE, "risk.is_only_draft = is_continued and _drops_draft(next, found.session)", "risk.is_only_draft = _drops_draft(next, found.session)"),
    (SERVICE, "return session != null and _kept_in != NOWHERE and not has_unsaved_progress()", "return session != null and not has_unsaved_progress()"),
    (SERVICE, "return not draft.is_empty() and not", "return not"),
    (SERVICE, " and not next.state.ledger.has(stored.state.week) and", " and"),
    (SERVICE, "(kept.week != stored.state.week or kept.slots != draft)", "kept.slots != draft and kept.week == stored.state.week"),
    (SERVICE, "(kept.week != stored.state.week or kept.slots != draft)", "true"),
    (SERVICE, "_has_lost_copy or slot in [_kept_in, _backup_in]", "_has_lost_copy"),
    (SERVICE, "_has_lost_copy or slot in [_kept_in, _backup_in]", "true"),
    (SERVICE, "result.outcome != SaveStore.ArchiveResult.Outcome.NOT_KEPT", "result.outcome == SaveStore.ArchiveResult.Outcome.CLEARED"),
    (SERVICE, "result.outcome != SaveStore.ArchiveResult.Outcome.NOT_KEPT", "true"),
    (SERVICE, "_has_lost_copy or slot in [_kept_in, _backup_in]", "slot in [_kept_in, _backup_in]"),
    (SERVICE, "\t\t_backup_in = slot\n", "\t\tpass\n"),
    (SERVICE, "\tif result.outcome == ConfirmedLoad.Outcome.LOADED:\n\t\t_backup_in", "\tif true:\n\t\t_backup_in"),
    (SERVICE, "and slot == _kept_in and is_changed:", "and false:"),
    (SERVICE, "\t\t_kept_in = NOWHERE\n\t\t_has_lost_copy = true\n", "\t\t_kept_in = NOWHERE\n"),
    (SERVICE, "\t\t_saved_progress = _progress_of(session)\n\t\t_has_lost_copy = false\n", "\t\t_saved_progress = _progress_of(session)\n"),
    (SHELL, "\tif context.service and not context.service.is_exploring():\n\t\tcontext.service.flush_progress()\n", ""),
    (SHELL, "\tif context.service and not context.service.is_exploring():\n", "\tif context.service:\n"),
    (SHELL, " and _warned_stage == stage:", ":"),
    (OFFICE, "elif not context.service.is_exploring() and context.service.is_progress_kept():", "elif not context.service.is_exploring():"),
    (OFFICE, " if context.service.is_exploring() else \"進度已自動保存。\\n可以從「讀取存檔」的「自動」繼續。\"", ""),
    (SAVES, "\t\t\tif risk.is_only_draft:", "\t\t\tif false:"),
    (SLOT_TRIAL, "(action == null or not action.is_offered)", "action == null"),
    (SLOT_TRIAL, "other.slot != target and not other.slot in stopped", "other.slot != target"),
    (SLOT_TRIAL, "other.slot != target and not other.slot in stopped", "not other.slot in stopped"),
    (SLOT_TRIAL, "offer.id == id and not offer.can_plan()", "not offer.can_plan() and false"),
    (SCHEDULE, "\tif Time.get_ticks_msec() >= _ready_at:\n", "\tif true:\n"),
    (SCHEDULE, "\tif not is_opening and Time.get_ticks_msec() < _ready_at:\n\t\treturn\n", ""),
    (SCHEDULE, "\t_ready_at = Time.get_ticks_msec() + context.motion.guard_msec()\n", ""),
    (SCHEDULE, "\telif _brush != NOTHING:\n\t\t_stop_filling()\n\telse:", "\telse:"),
    (SCHEDULE, "restart_at(Routes.OFFICE)", "back_requested.emit()"),
    (SCHEDULE, "_fill.bind(slot) if _brush != NOTHING else _pick_for.bind(slot)", "_pick_for.bind(slot)"),
    (SCHEDULE, "\t_brush = NOTHING\n\t_show_board()", "\t_show_board()"),
    (SCHEDULE, "\tif outlook.is_bankrupt:\n", "\tif false:\n"),
    (SCHEDULE, "\telif outlook.is_in_debt():\n", "\telif false:\n"),
    (SCHEDULE, "\telif report.interrupted:\n", "\telif false:\n"),
    (SCHEDULE, "\telif report == null:\n", "\telif false:\n"),
    (SCHEDULE, "change if _is_roomy() or warning.is_empty() else \"\"", "change"),
    (SCHEDULE, "\t%ConfirmButton.disabled = not is_allowed\n", ""),
    (SCHEDULE, "\tif trial.refusal:\n\t\t_reply_color", "\tif false:\n\t\t_reply_color"),
    (WEEK_BOARD, "\t\tif is_trouble:\n", "\t\tif slot in illegal:\n"),
    (WEEK_BOARD, "\"改休息\" if slot in stopped", "\"\" if slot in stopped"),
    (WEEK_BOARD, "cell.pressed.connect(slot_pressed.emit.bind(slot))", "cell.pressed.connect(slot_pressed.emit.bind(0))"),
    (ACTIVITY_PICKER, "\t\t\treturn offer.value\n\treturn session", "\t\t\tbreak\n\treturn session"),
    (ACTIVITY_TILE, "needed <= size.x - 8.0 or _title.length() < 4", "true"),
    (SCHEDULE_WORDS, "DAYS[slot / WeekPlan.PERIODS] + PERIODS[slot % WeekPlan.PERIODS]", "DAYS[slot % WeekPlan.DAYS] + PERIODS[slot % WeekPlan.PERIODS]"),
    (SCHEDULE_WORDS, "return known if known else \"已取消的活動\"", "return known"),
    (SAVES, "and not session.current_plan().slots.is_empty()\n", "\n"),
    (SAVES, "return Routes.SCHEDULE if has_draft else Routes.OFFICE", "return Routes.OFFICE"),
    (OFFICE, "%ReplayButton.visible = context.content.story.can_replay_signing(session)", "%ReplayButton.visible = false"),
    (OFFICE, "%ScheduleButton.visible = session.state.phase == GameState.Phase.PLANNING", "%ScheduleButton.visible = true"),
    (OFFICE, "\t\t_move_to_dock(%ExploreButton, \"出門\")\n", "\t\tpass\n"),
    (MOTION, "\tif from == Routes.SCHEDULE:\n\t\treturn Kind.BACK\n", ""),
    (SLOT_TRIAL, "session.check_plan(plan) == GameSession.Outcome.WRONG_PHASE or not", "not"),
    (SLOT_TRIAL, "\tif not trial.is_unchanged:\n\t\ttrial.refusal = trial.interruption", "\tif false:\n\t\ttrial.refusal = trial.interruption"),
    (SLOT_TRIAL, "\tif not trial.is_unchanged:\n\t\ttrial.refusal = trial.interruption", "\tif true:\n\t\ttrial.refusal = trial.interruption"),
    (SLOT_TRIAL, "if trial.refusal.is_empty() and not", "if not"),
    (OFFER, "return missing() > 0 and not is_capped()", "return missing() > 0"),
    (OFFER, "return missing() > 0 and not is_capped()", "return false"),
    (SCHEDULE, "\tif Time.get_ticks_msec() < _ready_at:\n\t\treturn\n\tif _is_picking():", "\tif _is_picking():"),
    (SCHEDULE, "\tif _is_picking():\n\t\t_show_board()\n\telif _brush", "\tif _brush"),
    (SCHEDULE, "\tget_viewport().size_changed.connect(_on_canvas_changed)\n", ""),
    (SCHEDULE, "\t\tlabel.custom_minimum_size.x = 105.0 if is_roomy else 78.0\n", "\t\tpass\n"),
    (SCHEDULE, "maxf(214.0 if is_roomy else 160.0, face.end.x - safe_area.get_theme_constant(\"margin_left\"))", "214.0 if is_roomy else 160.0"),
    (SCHEDULE, "\t%FatigueChart.visible = is_roomy\n", ""),
    (SCHEDULE, "report.fatigue_start, report.fatigue_peak, report.fatigue_end, ", "report.fatigue_start, report.fatigue_end, report.fatigue_end, "),
    (SCHEDULE, "\"\" if outlook.is_final else \"，帶到下週\"", "\"，帶到下週\""),
    (SCHEDULE, "UiTokens.money(report.action_cost), UiTokens.money(report.rent)", "UiTokens.money(report.rent), UiTokens.money(report.action_cost)"),
    (SCHEDULE, "%NowLabel.text = \"疲勞 %d\" % _session.active_fatigue()", "%NowLabel.text = \"疲勞 0\""),
    (SCHEDULE, "\tif trial.is_unchanged and trial.interruption.is_empty() and _reply:\n\t\treturn\n", ""),
    (SCHEDULE, "\telif trial.interruption:\n\t\t_reply_color", "\telif false:\n\t\t_reply_color"),
    (SCHEDULE, "\telif trial.disrupted:\n\t\t_reply_color", "\telif false:\n\t\t_reply_color"),
    (SCHEDULE, "course.is_locked() and _is_locked_all_week(id)", "course.is_locked()"),
    (SCHEDULE, "course.is_locked() and _is_locked_all_week(id)", "false"),
    (SCHEDULE, "course.value + course.gain])", "course.value])"),
    (SCHEDULE, "trial.entry.fatigue_before, trial.entry.fatigue_after]", "trial.entry.fatigue_before, trial.entry.fatigue_before]"),
    (SCHEDULE, "if trial.entry and trial.interruption.is_empty():", "if trial.entry:"),
    (SCHEDULE, "lessons[course.course.ability].x, course.weekly_limit]", "lessons[course.course.ability].x, 99]"),
    (SCHEDULE, "trial.interruption if trial.interruption else trial.refusal", "trial.refusal"),
    (SCHEDULE, "\telif course and course.is_tired:\n", "\telif false:\n"),
    (SCHEDULE, "\tif trial.disrupted:\n\t\tvar first", "\tif false:\n\t\tvar first"),
    (SCHEDULE, " and _session.catalog.actions[id].cost > 0:\n", ":\n"),
    (SCHEDULE, "trial.outlook and trial.outlook.is_in_debt()", "false and trial.outlook.is_in_debt()"),
    (SCHEDULE, "and offer.missing() == 0 and (best", "and (best"),
    (SCHEDULE, "\tif best.can_join():\n", "\tif true:\n"),
    (WEEK_BOARD, "\"成長減少\" if slot in slowed else \"\"", "\"\""),
    (WEEK_BOARD, "\t\t\tedge = ActivityTile.Edge.CHOSEN\n", "\t\t\tpass\n"),
    (ACTIVITY_PICKER, "else \"+%d\" % offer.gain", "else \"+%d\" % (offer.gain * 9)"),
    (ACTIVITY_PICKER, "courses.has(id) and courses[id].is_locked()", "false"),
    (SCHEDULE_WORDS, "if count.y < count.x else", "if false else"),
    (FATIGUE_LINE, "return entry.slot != LedgerEntry.NO_SLOT) if report else []", "return entry.slot != LedgerEntry.NO_SLOT) if false else []"),
    (OFFICE, " if session.state.phase == GameState.Phase.PLANNING else \"這週已經結束，週報還沒有開放。\"", ""),
]


def godot_binary() -> Path:
    toolchain = Path(os.environ.get("STARPRODUCER_TOOLCHAIN", ROOT / ".toolchain"))
    versions = dict(
        line.split("=", 1)
        for line in (ROOT / "tools/versions.env").read_text().splitlines()
        if "=" in line and not line.startswith("#")
    )
    return toolchain / f"godot-{versions['GODOT_VERSION']}-{versions['GODOT_STATUS']}" / "godot"


SHARDS = 6
LAYOUT_TESTS = "test_screen_layout,test_screen_layout_large,test_screen_layout_cutouts"
# 先跑最相關的測試，沒抓到才跑全部，結論與每次跑全部相同。
FOCUSED = {
    **dict.fromkeys([COURSES, COURSES_DATA, COURSES_VALIDATOR, OFFER], "test_courses,test_week_queries,test_schedule_screens"),
    **dict.fromkeys([CATALOG, ACTIVITY, LEDGER_WORDS, OPENING_DATA, CONTENT_VALIDATOR], "test_week_queries,test_content,test_courses"),
    **dict.fromkeys([TRAIT_RULES, TRAITS, TRAIT_WORDS, TRAITS_DATA, TRAITS_VALIDATOR, TRAIT_PANEL, TRAIT_ICON, "data/world.json"], "test_courses,test_traits,test_trait_screens"),
    RULES: "test_courses,test_traits,test_week_rules,test_abilities,test_game_session,test_negotiation",
    REPORT: "test_week_queries,test_courses,test_week_rules,test_game_session",
    ENTRY: "test_courses,test_save_codec,test_week_rules,test_game_session",
    SESSION: "test_week_queries,test_story_isolation,test_courses,test_traits,test_abilities,test_radar_chart,test_negotiation,test_contract_terms,test_loyalty,test_talks_screens,test_week_rules,test_game_session,test_game_service,test_scouting,test_story,test_relationships,test_full_story",
    **dict.fromkeys([STATE, CANDIDATE, STORY, PLAYER, STORY_VALIDATOR, DAY_WORDS], "test_week_queries,test_story_isolation,test_abilities,test_scouting,test_story,test_relationships,test_full_story,test_scouting_flow"),
    **dict.fromkeys([PEOPLE, RELATIONSHIP, RELATIONSHIP_RULES, PEOPLE_VALIDATOR, PEOPLE_DATA], "test_story_isolation,test_relationships,test_negotiation,test_contract_terms,test_loyalty,test_full_story"),
    **dict.fromkeys([ABILITY_RULES, ABILITIES_VALIDATOR, ABILITIES_DATA, RNG], "test_rng_continuation,test_courses,test_abilities,test_seeded_rng,test_week_rules"),
    **dict.fromkeys([CANDIDATES, PROLOGUE, MAP, OFFICE], "test_schedule_screens,test_progress_screens,test_scouting_flow"),
    SLOT_TRIAL: "test_slot_trial,test_schedule_screens",
    **dict.fromkeys([SCHEDULE, WEEK_BOARD, ACTIVITY_PICKER, ACTIVITY_TILE, SCHEDULE_WORDS, FATIGUE_LINE], "test_schedule_screens,test_screen_layout_large,test_screen_layout_cutouts"),
    **dict.fromkeys([CONTRACT_RULES, TALKS, REVENUE], "test_negotiation,test_contract_terms,test_save_codec,test_game_service"),
    **dict.fromkeys([LOYALTY, ARTIST_STATE], "test_loyalty,test_game_session,test_abilities"),
    RADAR: "test_radar_chart",
    PROFILE: "test_trait_screens,test_radar_chart,test_scouting_flow,test_talks_screens",
    METER: "test_abilities,test_scouting_flow",
    SHARE_BAR: "test_talks_screens,test_scouting_flow",
    SPOKEN: "test_full_story,test_negotiation",
    TALKS_SCREEN: "test_talks_screens",
    CHARACTER_VIEW: "test_talks_screens",
    CODEC: "test_save_codec,test_save_samples,test_contract_terms,test_loyalty",
    LEDGER: "test_save_codec,test_save_samples,test_contract_terms,test_loyalty",
    STORE: "test_original_keeping,test_save_retirement,test_save_protection,test_save_store",
    ENVELOPE: "test_save_protection,test_save_store",
    MIGRATIONS: "test_save_store,test_save_retirement,test_save_samples",
    SERVICE: "test_draft_saving,test_story_isolation,test_game_service,test_saves_screen",
    SAVES: "test_schedule_screens,test_progress_screens,test_saves_screen,test_scouting_flow",
    TICKET: "test_saves_screen",
    ART: "test_art_assets",
    ART_VIEW: "test_art_assets,test_transitions",
    PORTRAIT: "test_art_assets",
    THEME: "test_art_assets",
    SAFE: LAYOUT_TESTS,
    PIN: LAYOUT_TESTS,
    MAP_SCENE: LAYOUT_TESTS,
    DIALOGUE_SCENE: LAYOUT_TESTS,
    **dict.fromkeys([SHELL, SCREEN, TITLE, DIALOGUE, CONTRACT, LOCATION, READ_LOG, HISTORY], "test_progress_screens,test_talks_screens,test_scouting_flow,test_screen_flow,test_reading_aids,test_transitions"),
    **dict.fromkeys([TRANSITION, MODAL, MOTION, SETTINGS], "test_transitions,test_screen_flow,test_settings_store"),
}


def run_all(project: Path, file: str) -> bool:
    """分組執行，整套測試才不會超過單次時間上限。"""
    if file == KEYSTORE:
        return run_tests(project, file)
    return all(run_tests(project, file, f"--shard={shard}/{SHARDS}") for shard in range(1, SHARDS + 1))


def run_tests(project: Path, file: str, option: str = "") -> bool:
    """回傳測試是否全部通過。"""
    if file == KEYSTORE:
        command = [str(project / "tools/test_debug_keystore.sh")]
    else:
        command = [str(godot_binary()), "--headless", "--path", str(project), "--script", "res://tests/run_tests.gd"]
        if option:
            command += ["--", option]
    # 移除可能帶入的真實金鑰。
    env = {key: value for key, value in os.environ.items() if key != "ANDROID_DEBUG_KEYSTORE_BASE64"}
    # 各自使用獨立的 user://，否則平行執行的測試會互相刪除存檔，把干擾誤判成抓到改動。
    env["XDG_DATA_HOME"] = str(project.parent / "user")
    process = subprocess.Popen(command, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, errors="replace", env=env)
    timer = threading.Timer(300, process.kill)
    timer.start()
    try:
        # 逐行判斷。改動可能讓程式無止境地輸出錯誤，全部讀進記憶體會拖垮整台機器。
        for line in process.stdout:
            # 編譯錯誤不算抓到，改動本身必須是能執行的程式。
            if "Parse Error" in line or "syntax error" in line:
                raise RuntimeError(f"改動造成語法錯誤：\n{line}")
            # 與 tools/common.sh 的 run_godot 相同，腳本錯誤也算失敗。
            if re.match(r"(SCRIPT |USER )?ERROR:", line):
                return False
        if not timer.is_alive():
            raise subprocess.TimeoutExpired(command, 300)
        return process.wait() == 0
    finally:
        timer.cancel()
        process.kill()
        process.wait()


def copy_project(directory: str) -> Path:
    project = Path(directory) / "project"
    shutil.copytree(ROOT, project, ignore=shutil.ignore_patterns(".git", ".toolchain", "build"), symlinks=True)
    return project


def check_unchanged(groups: set[str], base: Path) -> str:
    """指定的測試一起執行時若本來就會失敗，每一項改動都會被誤判成抓到，因此連同組合一起確認。"""
    with tempfile.TemporaryDirectory(dir=base) as directory:
        project = copy_project(directory)
        if not all(run_all(project, file) for file in [RULES, KEYSTORE]):
            return "未改動時測試就失敗"
        failed = [group for group in sorted(groups) if not run_tests(project, RULES, f"--files={group}")]
        return f"未改動時一起執行就失敗：{failed}" if failed else ""


def check(mutation: tuple[str, str, str], base: Path) -> str:
    with tempfile.TemporaryDirectory(dir=base) as directory:
        project = copy_project(directory)
        file, original, broken = mutation
        source = (project / file).read_text()
        if source.count(original) != 1:
            return "原文必須剛好出現一次，請更新清單"
        (project / file).write_text(source.replace(original, broken))
        try:
            if file in FOCUSED and not run_tests(project, file, f"--files={FOCUSED[file]}"):
                return ""
            return "沒有被測試抓到" if run_all(project, file) else ""
        except (RuntimeError, subprocess.TimeoutExpired) as error:
            return f"無法判定：{error}"


def main() -> int:
    wanted = sys.argv[1] if len(sys.argv) > 1 else ""
    mutations = [mutation for mutation in MUTATIONS if wanted in mutation[0]]
    if not mutations:
        print(f"沒有符合 {wanted} 的項目")
        return 1
    with tempfile.TemporaryDirectory() as directory:
        base = Path(directory)
        problem = check_unchanged({FOCUSED[file] for file, _, _ in mutations if file in FOCUSED}, base)
        if problem:
            print(problem)
            return 1
        with ThreadPoolExecutor(max_workers=os.cpu_count()) as pool:
            results = list(pool.map(lambda mutation: check(mutation, base), mutations))
    for (file, original, broken), problem in zip(mutations, results):
        print(f"{'FAIL' if problem else 'PASS'} {file}: {original.strip()!r} -> {broken.strip()!r} {problem}")
    missed = sum(map(bool, results))
    print(f"改動 {len(mutations)} 項，未抓到 {missed} 項")
    return 1 if missed else 0


if __name__ == "__main__":
    sys.exit(main())
