# SAVE-003 ｜ 移除的測試與去向
**歷史紀錄。** 2026-12-29 第 1 到 9 版存檔升級退役時，`tests/test_save_migration.gd`（43 項）整份移除。以下記錄每一項原本驗證什麼、為什麼可以移除，以及仍然需要的驗證移到哪裡。移除前的檔案在 main `1a7a39bc5ffb1e107d88090ef04cc142c3156da6`。

分類：
* **A**：只驗證升級步驟本身。步驟已經移除，沒有對應的行為。
* **B**：驗證的行為在第 10 版仍然存在。改用由舊版升級而成的第 10 版樣本（`schema_10_from_N_*`），測試保留。
* **C**：舊版原檔的保護。改為驗證「不再支援的舊版」。
* **D**：多版本共用的安全性檢查。確認第 10 版已有相同的檢查。
* **E**：升級的流程，下一次改變格式時仍會用到。改用測試專用的舊格式保留。

|原本的測試|驗證什麼|分類|去向|
|---|---|---|---|
|`test_every_phase_of_schema_1_can_be_read`|第 1 版五種階段升級後可讀，內容與當時的遊戲相同|A、B|升級不再存在。升級後的內容：`test_save_samples.test_every_sample_loads_and_writes_back_the_same_content`（`from_1_*` 五份），以及 `test_save_store.test_reads_progress_that_began_in_schema_1` 逐欄比對|
|`test_signed_players_do_not_have_to_sign_again`、`test_unsigned_player_explores_from_the_beginning`|第 1 版補上探索紀錄的規則|A|`test_scouting_flow.test_progress_that_began_in_schema_1_opens_the_signed_studio` 仍以升級後的樣本確認不必重新簽約|
|`test_saving_after_upgrade_keeps_the_old_file_as_backup`|升級後存檔，舊檔成為備份|E|`test_save_store.test_migrates_an_older_schema_in_memory`|
|`test_reads_the_recorded_schema_2_file`、`test_schema_2_exploration_is_kept`、`test_schema_2_players_continue_with_the_next_chapter`|第 2 版換算熟悉度、接到下一段劇情|A|升級後的內容由 `from_2` 樣本保存|
|`test_reads_the_recorded_schema_3_file`、`test_schema_3_players_can_negotiate_right_away`|第 3 版補上合約與談判|A|`from_3_*` 樣本|
|`test_schema_3_contracts_stay_at_forty_percent`|沒有談判紀錄的合約是 40%|B|`test_save_samples.test_contracts_from_before_negotiation_stay_at_forty_percent`|
|`test_reads_every_recorded_schema_4_file`|第 4 版十五份樣本升級|A|`from_4_*` 十五份樣本|
|`test_schema_4_contracts_keep_their_share_forever`|舊合約的分成不變，之後的收入也用原本的分成|B|`test_save_samples.test_old_contracts_keep_their_share_forever`|
|`test_reads_the_recorded_schema_5_files`|第 5 版樣本升級|A|`from_5_*` 樣本|
|`test_added_potential_never_changes_between_loads`、`test_added_potential_is_frozen`、`test_added_caps_are_never_below_the_current_ability`|升級時補上的潛力固定而且不低於能力|A|不再補上。已經補上的潛力照存檔讀取：`test_save_samples.test_potential_and_traits_added_to_old_progress_are_read_as_saved`|
|`test_schema_5_growth_and_caps_are_kept`、`test_schema_6_training_continues_after_upgrading`、`test_schema_7_rests_and_plans_carry_over`|由舊進度接著訓練|B|`test_save_samples.test_training_continues_from_old_progress`|
|`test_schema_7_capped_ability_stops_paying`|到達上限的課程免費休息|B|`test_save_samples.test_capped_ability_from_old_progress_stops_paying`|
|`test_the_original_old_file_is_kept_forever`、`test_signing_right_after_upgrading_keeps_the_original`、`test_nothing_is_written_when_the_original_cannot_be_kept`|升級前的原檔另存一份，保留不了就不寫入|E|同名的三項測試移到 `test_save_store.gd`，改用測試專用的舊格式|
|`test_reads_the_recorded_schema_6_files`、`test_added_traits_are_stable_and_frozen`、`test_frozen_pool_matches_generation_one`|第 6 版補上天賦，凍結的抽取名單|A|不再補上。`from_6_*` 樣本保存結果。新遊戲的天賦產生由 `test_traits.gd` 的固定結果保護|
|`test_reads_the_recorded_schema_7_files`、`test_every_legal_schema_7_rest_is_converted`|第 7 版零頭換算|A|`from_7_*` 樣本|
|`test_illegal_schema_7_rests_are_refused`|不合法的零頭被拒絕|D|`test_save_samples.test_illegal_rests_in_old_progress_are_not_loaded`，以及 `test_save_codec.gd` 既有的零頭檢查|
|`test_schema_8_fields_are_refused_in_schema_7`、`test_schema_8_content_is_refused_in_schema_7`|較新的欄位不可出現在較舊的版本|A|版本低於第 10 版時不再解讀內容，沒有對應的情況|
|`test_reads_the_recorded_schema_8_files`|第 8 版樣本升級|A|`from_8_*` 樣本|
|`test_schema_8_growth_is_still_verified`|舊公式的帳本仍然逐筆核對|D|`test_save_samples.test_ledgers_written_by_older_formulas_are_still_verified`，並加上只記得結果的公式|
|`test_reads_the_recorded_schema_9_files`|第 9 版樣本升級|A|`from_9_*` 樣本|
|`test_overfull_schema_9_plans_follow_the_new_rule_when_executed`|沒有每週上限時排好的行程，執行時依現在的規則|B|`test_save_samples.test_overfull_plans_follow_the_current_rule_when_executed`|
|`test_damaged_schema_N_content_is_refused`（第 1 到 7 版與第 9 版，共 8 項）|升級步驟拒絕不合法的舊內容|A、D|步驟已移除。第 10 版內容的同類檢查在 `test_save_codec.gd`（缺少欄位、型別錯誤、範圍、帳本不符），沒有改動。舊版的檔案現在一律不解讀|

另外兩個測試檔案改用升級後的樣本，測試內容不變：`test_contract_terms.gd`（6 份 `from_4_*`、`from_5_talks`），`test_scouting_flow.gd`（`from_1_planning`）。

`test_save_store.gd` 原本以從未發布的第 0 版樣本加上全部九個正式步驟來測試升級流程。改為只有一步的測試專用舊格式，`schema_0_test_only.json` 移除。「沒有對應步驟」原本是升級失敗，現在是不再支援的舊版。
