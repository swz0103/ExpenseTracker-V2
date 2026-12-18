# Known defects: status

Each row is a finding of the audit with a test that states the CORRECT behaviour and is skipped until its work package fixes it (`skip: knownDefect(id, package)`, see `known_defect.dart`). To run them all: `flutter test --dart-define=RUN_KNOWN_DEFECTS=true test/known_defects`.

`fails-when-enabled` records whether the test FAILS when run enabled, i.e. whether it detects the defect today. `registry_test.dart` requires every skipped id to be listed here and no row to say `no`, and runs the same check on a sample defect, so it still finds what it is for while nothing is skipped; CI's step 「Known defects still fail」 (`tool/known_defects_still_fail.dart`) runs every skipped test enabled and fails when one passes, so a fixed row cannot stay here.

The expectations were written against today's APIs. A fix that changes an API (for example `BudgetService.allowance`) must update the call in the test it un-skips; the asserted behaviour stays.

| id | package | test file | fails-when-enabled | note |
|---|---|---|---|---|

0 findings covered: every known defect is fixed or decided (D153–D156). Not in this table: 65 findings that still have no test of their own (section "not covered" at the end).

## fixed in D154

- ACC-01: the owner's decision D154, replacing D130's provisional spending or income: a reconciliation adjustment (對帳調整) moves the balance, and so net worth, to what was counted, and is neither spending nor income: reports, budgets, tags and the day's totals leave it out (`Entry.spending` and `earning` are 0 for it), and the journal posts it against equity (`Reconciliation`, `equity:reconciliation`, journal rules 5, so kept journals are posted afresh). The records list shows it as before, titled 對帳調整. An adjustment written from now on carries the mark `EntryMark.reconciliation` (kept by the record codec, read as none by an older app, written to and read from a CSV as 對帳調整, as 改記支出 is, D148), so its note or category can change and it still counts as one. Those old books hold, unmarked, under 其他支出 or 其他收入, are told by D130's shape when they have no mark (`Entry.isReconciliationByShape`: an expense under 其他支出 or an income under 其他收入, noted 對帳調整, no refund, split or instalments) and count the new way with nothing rewritten: no book step, so no version an older app or a backup reads differently; one edited in 記一筆 takes the mark as it is saved, so its note is free from then on. One whose note was renamed some other way before it was marked counts as spending or income again. `p2_4_accounts_test.dart` (runs in the ordinary suite), `packages/ledger/entries/test/model/entry_test.dart`, `packages/ledger/postings/test/rules/money_rules_test.dart`.

## fixed in D156

- INV-02: the owner's decision D156: 預計配息 shows this month and the twelve after it, thirteen bars, this month's dividends not yet paid in the first (`DividendOutlook.monthsShown`); its total reads 一年內合計約, what is expected within a year from today, and 每月平均 stays a twelfth of it. A holding's 下次 is the chart's first bar again, this month's when not yet paid (R108-4's stopgap, which left this month out of both, is undone). `p2_5_market_test.dart` (runs in the ordinary suite), `modules/investments/test/calc/dividend_outlook_test.dart`, `modules/investments/test/calc/returns_test.dart` (D156).

## fixed in D153 (Phase 5)

- JRN-01–10 (D47, D124, D153): every record of an old shape is listed on 待檢查紀錄 (更多, shown only while it lists any; `ReviewPage`, `ReviewList`), each with what is wrong in plain words and what to do (`ReviewMessages`); a tap opens it in 記一筆 to change at once, that said below the form; put right, it leaves the list, its figures as they were until then. `p2_0_journal_test.dart` now states this for the kept book's record of each shape (ten tests, none skipped); `test/app/review_page_test.dart`, `test/app/review_list_test.dart` (each shape put right in 記一筆).
- Book step 9 (`old_shapes_step.dart`) puts JRN-01, 02 and 05 right by itself where a rate of the record's very day is kept (the worth at home, what arrived; a foreign fee taken out as spending of its own under the fee's category), and moves JRN-09's records to the archived account 找不到的帳戶, made once; what it did is kept on the setting shelf (`autoFixes`) and shown under 已自動補上，請確認 for 30 days. The journal stays in parity: `test/core/ledger/persistence/old_shapes_step_test.dart`.

## fixed in KD-1

- ENT-05 (4.2): picking a merchant brings its last account and category only where the person has not picked them on this tab (`ComposeForm.pickAccount`, used by the account card and a transfer's 轉出; `pickCategory`). `p4_2_forms_test.dart` (an account and category picked stay; nothing picked, the merchant brings both; an account picked through `receiveInto`).
- ENT-06 (4.2): a transfer opened again previews what each end holds without the transfer itself (and the others written as one with it), so saving it unchanged leaves the balances as they are. `p4_2_forms_test.dart` (99,000 and 3,000 unchanged; changed to 1,500, 98,500 and 3,500; a new transfer still counts against today's balances).
- F22 (2.5), the silent-failure part: a rate board had but not readable (`Bad board`, `Bad rate`) is written to the diagnostics log as 讀取匯率牌告 (`ErrorSteps.rateBoard`); no board had at all (offline, a server down) is not, as before. `p2_5_market_test.dart` (two tests). The live parse failure itself is still not reproducible offline.
- DAY-01: won't fix, by design (D107): the week strip of 總覽 and the recurring calendar stay seven across, not scrolled sideways, so under about 376 dp a day cell is narrower than Android's 48 dp. `r15_day_targets_test.dart` now holds D107's floor instead: every target of both places at least 24 by 24 dp (WCAG 2.2, 2.5.8) at 320 and 360 dp; `test/rules/accessibility_test.dart` (400 dp) and the 100% rounds of `layout_small_test.dart` and `layout_common_test.dart` (320 and 360 dp) keep 48 dp everywhere else.
- No known defect is open: JRN-01–10 are listed on 待檢查紀錄 (D153); ACC-01, INV-02 and IMP-01 were decided by D154, D156 and D155 (their sections).

## fixed in D155

- IMP-01: `p6_1_import_test.dart` (a positive amount with no type column is not taken as income). The owner decided D155: a CSV with no 類型 column is not read until the person says, in the preview, whether its positive amounts are income or spending (這個檔案的正數是收入還是支出); the import button waits until then. The answer is kept for that file only. `modules/import_export/test/calc/import_matching_corpus_test.dart` (the file read as spending and as income, through the one matching of FIX-R73) and `test/feature/import_page_test.dart` (the question, the button that waits, the other reading).

## fixed in DS-1

- DSN-01: `p5_1_design_test.dart` (the 收入 and 轉帳 tabs of 記一筆 read at 4.5:1 on white). The tabs not chosen are in `hint`, not `faint` (2.21:1), as is the 重填 mark beside them; the 100% rounds of `test/rules/layout_common_test.dart` and `layout_common_dark_test.dart` run Android's contrast guideline on every place in both themes (review 55 #5; in `accessibility_test.dart` until review 159), and `packages/design/test/theme_test.dart` holds every text colour at 4.5:1 on every ground.

## fixed in FIX-R34

- DEB-01: `p2_4_accounts_test.dart` (a person who still owes 5,000 is not archived: refused with `ArchivedOwing`); the rule `archiveIssues` in `packages/ledger/entries/test/rules/record_rules_test.dart`, the command in `test/core/ledger/commands/account_commands_test.dart`, the person page saying 還有沒結清的款項，結清後才能封存 and archiving once paid back in `test/scenarios/loans/person_page_test.dart`; the account editor already settles the balance before it archives.

Review round 33 (findings 1–3), D119 and PERF-2's holdsWith. No known-defect id: stated by ordinary tests. A note about the book told again once a restore or a key reset puts another book in place (#1): `test/app/quiet_failures_test.dart`, `test/core/platform/startup_keys.dart`, `test/app/bootstrap_test.dart` ("review 33"); a loan rate below nothing by however little, too small to keep, with a %, full-width (#2, #3): `modules/loans/test/model/rate_test.dart`, `test/features/accounts/model/account_form_test.dart`, mutants loans-35..43; what an undo puts back at its place after the app is opened again (D119): `test/core/ledger/persistence/write_batch_test.dart`, `infrastructure/storage/test/encrypted_database_test.dart`; a save held to its own stock (holdsWith): `test/core/ledger/services/entry_validator_test.dart` (fuzzed against the whole replay), `test/core/ledger/repositories/holding_repository_test.dart`, gate `test/perf/holds_with_gate_test.dart`.

## fixed in FLOW-1

- ENT-03: `p4_2_forms_test.dart` (back and a tap beside the sheet on 記一筆 with something typed ask 要捨棄修改嗎？); the one guard of every edit form (D83), `packages/design/test/edit_guard_test.dart` (取消, back, the scrim and a swipe ask; 繼續編輯 brings the sheet back up; saving does not ask), `test/features/entries/forms/composer_state_test.dart`, `test/rules/edit_forms_rules_test.dart` (every form listed and guarded)

## fixed in CORR-1

Work package CORR-1 (money correctness, decisions D52-D54, D59, D60, D62-D65, D67). Its one audit id:

- BUD-02: `p2_2_budgets_test.dart` (a parent category's budget counts its sub-categories) runs in the ordinary suite; `modules/budgets/test/calc/budget_service_test.dart`, `packages/ledger/entries/test/rules/category_rules_test.dart` (the one rule, `isUnder`/`spendingUnder`)

The findings of reviews 3-5 it fixes have no id in this table; their tests: `test/core/ledger/services/balance_service_test.dart` (one net worth, D59 by side, instalment refunds, flows), `test/scenarios/cards/card_summary_test.dart` (D67), `test/features/entries/model/compose_form_test.dart` (D62, D65), `modules/budgets/test/calc/budget_service_test.dart` (D64, D54), `modules/reports/test/calc/report_test.dart` (D53, D54), `test/scenarios/ledger/journal/money_parity_test.dart` and `test/scenarios/ledger/journal/journal_incremental_test.dart` (the journal agrees), `test/scenarios/ledger/money_properties_test.dart` (review 5's invariants on seeded books).

## fixed in 2.0

Work package 2.0 (the journal of postings) was assigned no finding of the audit, and fixes none. It adds the ten JRN rows above: the old shapes of records the journal makes visible, each posted today in a recorded form that keeps every figure as the app shows it and counted in the kept book of awkward shapes (`test/fixtures/journal/awkward_book.json`), decided by D47: none is changed by the app; `Ledger.recordsNeedingReview()` lists each with its reason (one per shape, `journal/review.dart`) for the person to put right by hand. The rows stay until a screen shows that list; which work package builds it is still open (`待決定`). The package's own tests: `packages/kernel/test`, `packages/ledger/postings/test`, `infrastructure/storage/test/journal_store_test.dart`, `test/core/ledger/journal/parity_test.dart`, `test/scenarios/ledger/journal/awkward_book_test.dart`, `test/core/ledger/persistence/journal_keeper_test.dart`.

## fixed in 1.1

Work package 1.1 (one source for amounts). Each test below now runs in the ordinary suite and states the corrected behaviour; the four that were known-defect tests keep their place in `p1_1_amounts_test.dart` without the skip.

- F107: `p1_1_amounts_test.dart` (entry row read as 支出 1,844); `packages/design/test/display/amount_text_test.dart`, `test/core/widgets/entry_tile_test.dart`, `test/core/widgets/calculator_test.dart` (keys named)
- IMP-04: `p1_1_amounts_test.dart` (.5 does not abort the import); `test/scenarios/import_export/import_file_test.dart` (misreads refused per line)
- F78: `p1_1_amounts_test.dart` (100.35% says 超支); `modules/budgets/test/feature/budgets_month_picker_test.dart` (literal expectations)
- ACC-05: `p1_1_amounts_test.dart` (80,000 is 80000; only the amount part); `test/features/accounts/model/account_form_test.dart`
- ENT-04: `test/core/widgets/calculator_test.dart`, `test/core/widgets/amount_keys_test.dart`
- ENT-09: `test/features/entries/ui/entries_filter_sheet_test.dart`
- F06: `packages/design/test/display/amount_test.dart`, `test/core/widgets/entry_tile_test.dart`
- F03: `test/features/entries/forms/composer_state_test.dart`
- RPT-06: `test/app/more_page_test.dart`, `packages/design/test/display/amount_test.dart` (number part only; dates belong to the next package)
- F34: `modules/reports/test/calc/report_test.dart`
- INV-03: `test/scenarios/investments/holding_page_test.dart`
- F21: `test/scenarios/cards/card_page_test.dart`

## fixed in 3.1

Work package 3.1 (one lock gate above every screen). The two tests that were skipped here run unskipped in `p3_1_lock_test.dart` (the loop of wrong passwords in SEC-03 also accepts `UnlockDelayed`, the refusal 3.1 added; its expectation is unchanged). The other findings had no known-defect test; each is stated by the ordinary tests named.

- SEC-05: `p3_1_lock_test.dart`; `test/app/bootstrap_test.dart` (a sheet, a pushed page, a dialog and a note all go, widgets and semantics), `test/core/platform/lock_gate_test.dart` (sessions), `test/core/widgets/lock_cover_test.dart`
- SEC-03: `p3_1_lock_test.dart`; `infrastructure/vault/test/backup_security/attempt_policy_test.dart` (the table), `test/core/platform/unlock_attempts_test.dart` (kept across restarts, clocks set back and forth), `test/core/platform/startup_gate.dart` (run by `startup_test.dart`; passwords and recovery codes), `test/features/lock/ui/lock_screen_test.dart` (the wait counted down, the field off)
- F43: `test/app/bootstrap_test.dart` (a tap on a locked ledger shows only the lock screen, the form opens after unlocking; a tap arriving as the app comes back too late), `test/core/platform/lock_gate_test.dart` (ways in)
- SEC-07: `test/core/platform/lock_gate_test.dart` (each choice, a clock the test moves), `test/core/platform/preferences_test.dart` (the table and its keeping), `test/app/bootstrap_test.dart` (the cover), `test/features/lock/ui/security_section_test.dart` (the picker)
- SEC-08: `test/core/platform/screen_privacy_test.dart`, `test/app/bootstrap_test.dart`, `android/app/src/test/.../LockWindowTest.kt`
- AND-06, F42: `test/features/overview/model/home_widget_test.dart` (nothing written while amounts are hidden), `test/features/overview/forms/widget_face_test.dart`, `test/scenarios/app/widget_words_test.dart`, `android/app/src/test/.../WidgetViewTest.kt`
- F39: `test/features/lock/ui/security_section_test.dart` (the switch), `test/core/platform/startup_gate.dart` (on, off, not offered again), `test/features/backup/model/encrypted_backup_manager_test.dart`
- F40, F52: `test/core/platform/startup_gate.dart` (turned down: nothing thrown, nothing noted), `test/features/lock/ui/lock_screen_test.dart`, `test/features/lock/ui/security_section_test.dart`
- F38: `test/features/lock/ui/lock_screen_test.dart` (typing or trying again takes the old words away)
- F67: `test/app/shell_test.dart`, `test/app/bootstrap_test.dart`, `test/app/android/lock_adapter_test.dart`
- F92: `infrastructure/vault/test/ledger_vault/ledger_vault_test.dart` (reopen), `test/core/platform/startup_gate.dart`, `test/core/platform/lock_gate_test.dart`, `test/features/lock/ui/lock_screen_test.dart`, `test/app/shell_test.dart`, `test/app/bootstrap_test.dart`

## fixed in 6.3

These tests run (no `knownDefect` skip) and pass.

- AND-01 (p6_3_release_test.dart): REQUEST_INSTALL_PACKAGES and the update code are in the sideload flavor only; the play flavor has neither.

## fixed in 1.3

Their tests run without `knownDefect` and must pass.

- INV-01 (p1_3_trade_costs_test.dart): the holding page, the entry list, the balances and the composer all show a trade at `Entry.settlement` (ledger_trade_costs `settlementAmount`); the sale shows +996,145
- ENT-01 (p1_3_trade_costs_test.dart, 2 tests): a fee or tax still at its suggestion when the trade is opened is untouched and follows every change (1,026 after doubling the shares; 427 and 1,500 for half a sale); one the person typed stays
- ENT-08 (p1_3_trade_costs_test.dart): the cost preview of a sale replays the book up to the sale's day without the sale being changed (100,000, not 200,000)
- ACC-06 (no known-defect test; tests in test/core/ledger/services/balance_service_test.dart): `BalanceService.entriesOf` and `flowOf` replace the scans of the person, loan and account pages; ETFs are grouped by ledger_trade_costs `isEtf`
- PKG-04 / F72 (no known-defect test; decision D4, approved by the owner 2026-11-23): every loan figure is read off one exact schedule, ledger_loans `loanSchedule`, each month's interest rounded half up on its own (`loanInterestRounding`); tests in `modules/loans/test/calc/loan_plan_test.dart`, `test/baseline/loans_baseline_test.dart` (1,000,000 at 2% over 240 months: last month 5,010, interest 214,111; interest only adds up to 400,000) and `test/features/accounts/forms/loan_cards_test.dart`

## fixed in 3.2

The tests that were skipped here now run unskipped in `p3_2_keys_test.dart`; the other findings of the package are covered by the tests named.

- SEC-01: `p3_2_keys_test.dart`; `test/core/platform/startup_keys.dart` (run by `startup_test.dart`) (sealed key, migration of a plain `quick-open.key`)
- SEC-04: `p3_2_keys_test.dart`; `startup_keys.dart` (the password stays until a new one is set)
- SEC-02, SEC-13: `infrastructure/vault/test/backup_security/password_policy_test.dart`, `infrastructure/vault/test/ledger_backup/backup_v4_test.dart`, `test/core/messages/key_failures_test.dart`, `test/features/backup/model/drive_backup_test.dart`
- SEC-06: `infrastructure/vault/test/ledger_vault/reset_keys_test.dart`, `infrastructure/vault/test/backup_security/keyring_slots_test.dart`, `startup_keys.dart`
- SEC-09: `reset_keys_test.dart` (restore with files), `startup_keys.dart`
- SEC-10: `test/features/lock/ui/lock_screen_test.dart`
- SEC-11: `backup_v4_test.dart`
- SEC-12: `test/core/platform/sensitive_clipboard_test.dart`
- F97: `test/features/lock/ui/security_section_test.dart`
- F98: `key_failures_test.dart`
- F91: `startup_keys.dart`, `lock_screen_test.dart`
- F46, F90: `test/features/backup/ui/backup_section_test.dart`, `drive_backup_test.dart`

## fixed in 1.4

The tests run unskipped in `p1_4_write_invariants_test.dart`.

- LOG-02: 3 tests; every command that writes an entry checks it against the write rules of `packages/ledger/entries` and refuses a zero amount, a same-account transfer and foreign spending without NT$ amount (`RecordRefused`)
- LOG-12: renaming a merchant renames it on the recurring items too; a refused write is one typed `LedgerProblem` (`RecordRefused`; an oversold sale too, as `SaleExceedsHolding`, since D12) told by `describeProblem` wherever it is caught

## fixed in 1.2

Work package 1.2 (one source for dates, the clock and holidays). None of these had a known-defect test; each is now stated by ordinary tests with literal expectations.

- PKG-05: `packages/core/test/time/clock_test.dart`, `test/core/time/app_clock_test.dart` (today is the phone's own calendar day, not Taipei's)
- ARC-09: `packages/core/test/time/clock_test.dart` (time to the next local midnight; the app's lifecycle sets a timer to it)
- PKG-07: `packages/core/test/time/holidays/business_days_test.dart`, `test/scenarios/cards/card_summary_test.dart`, `packages/design/test/display/date_test.dart` (card due date 順延至); stock settlement skips holidays, the market's own closures (5/1) and make-up Saturdays (the exchange neither trades nor settles on them) since decision D24 (approved by the owner 2026-11-23); 2025 to 2027 checked against the exchange's published schedule: `packages/ledger/trade_costs/test/calc/settlement_test.dart`, `packages/ledger/trade_costs/test/rules/taiwan_market_days_test.dart`, `test/core/ledger/trading_test.dart`, `test/features/entries/forms/investment_fields_test.dart` (a year in no table: weekends only, shown as 未含國定假日)
- ENT-16 (b, c): `test/features/entries/model/compose_draft_test.dart` (a draft left on today follows today); the trash retention is `packages/core/lib/constants/retention.dart`; (a) future dates left for a product decision
- F25: `test/core/ledger/repositories/holding_repository_test.dart`, `packages/design/test/display/date_test.dart`
- F75: `packages/design/test/display/date_test.dart` (本月 only for the current month)
- F86: `packages/design/test/display/date_test.dart` (ranges carry years)
- RPT-06 (date part): rule B3 has no entries left; `packages/design/test/display/date_test.dart`

## fixed in 2.1

The tests of these ids run in every test run now, no longer skipped.

- DAT-01 (p2_1_loading_test.dart, 3 tests): a row that cannot be read (not JSON, a newer `_v`, the wrong JSON type) is set aside and kept on disk; the other 100 entries load. More cases in test/core/ledger/persistence/quarantine_test.dart.
- DAT-05 (p2_1_loading_test.dart): a category made after an entry named it by name takes that entry over by id, so a rename reaches it on disk.
- DAT-02 (no known-defect test before): test/core/ledger/persistence/write_queue_test.dart, "a change made while the book is being read back brings another read" (fails before the fix).
- DAT-08 (no known-defect test before): notes of deletions older than the trash's 30 days are dropped when the book opens; test/core/ledger/persistence/quarantine_test.dart.
- DAT-09 (no known-defect test before): book version and migration steps (book_migrations_test.dart), unknown fields kept on rewrite (quarantine_test.dart), every kept book opens, is brought up and reads the same again (old_books_test.dart).
- DAT-12 (no known-defect test before): a book that was opened before is never given the starting accounts again; quarantine_test.dart.

## fixed in 1.5

Work package 1.5 (one decision and one wording per status). These findings had no known-defect test; the tests below run in the ordinary suite.

- F19: `test/features/overview/ui/sections/card_due_section_test.dart` (card page, account list and 總覽 say 已逾期 2 天); `packages/domain/test/credit_cards/card_rules_test.dart`
- F29: `test/design_system/display/status_test.dart`; the budget square keeps its colour and shows the 快用完/超支 badge only
- F07: `modules/budgets/test/calc/budget_status_test.dart` (over by amount, not rounded percent); the overview card says 本月超支 with the badge
- F44: `test/features/overview/model/home_widget_test.dart` (`state` written for the widget); `android/app/src/test/.../WidgetViewTest.kt`
- F84: `test/design_system/display/status_test.dart` (a let-go day says 已略過)
- INV-06: `test/core/ledger/repositories/holding_repository_test.dart` (sold-out not held); `packages/domain/test/investments/holding_rules_test.dart` — the sold-out part only; the stale-price mark and the neutral flat colour are not done
- REC-04: the total reads 本月合計 and a subscription row opens its item; the end-before-start check is 1.4's

## fixed in 3.5

Work package 3.5 (errors and diagnostics). These findings had no known-defect test; the tests below run in the ordinary suite.

- ARC-07: `test/core/diagnostics/error_log_test.dart` (the stack is kept, cleaned and bounded; an amount and a note never reach the file; nothing is written while recording, batches go in order, a repeated fault is counted, a full file is put aside); `test/core/diagnostics/unhandled_errors_test.dart` (faults nobody caught are kept, shown while developing, told once a minute at most in a release build; the log is written when the app is left). Quiet failures that used to pass unseen are kept now: `test/core/platform/preferences_test.dart`, `test/core/ledger/repositories/draft_repository_test.dart`, `test/app/android/market_cache_adapter_test.dart`. Not done: an opt-in crash report sent off the phone (the fix line's alternative, 一鍵回報, is the existing 診斷 › 複製／下載).
- F66: `test/app/android/scanner_adapter_test.dart` (a failed download is kept in the log with the phone's reason), `test/features/entries/forms/composer_pickers_test.dart` (each failure says what to do; the wait for the download is said), `test/core/messages/scan_messages_test.dart`, `android/app/src/test/.../ScanFaultTest.kt`. The download itself failing on the owner's phone (GMS 26.45.31) is Google Play services' side and is not reproduced here; the log now says why.
- F102: `test/app/about_section_test.dart` (group 檢查更新 always answers), `test/features/settings/model/app_update_test.dart` (group how the build stands), `test/core/messages/update_messages_test.dart`

## fixed in 3.3

Work package 3.3 (lifecycle and background work). ARC-05's test runs unskipped in `p3_3_lifecycle_test.dart`; the other findings had no known-defect test and are stated by the ordinary tests named.

- ARC-05: `p3_3_lifecycle_test.dart` (two prepare() at once write one backup); `test/core/platform/app_lifecycle_test.dart` (hidden and paused are one leave, a trip the app started is none), `test/core/platform/one_at_a_time_test.dart` (the leave's backups never run twice at once, a leave meanwhile runs them once more after)
- ARC-04: `test/app/bootstrap_test.dart` group "coming back with an item due (ARC-04)" (a lock done before resumed: nothing written to the closed ledger, it fails on the code before the fix with `寫入帳本: DataSourceException(Bad state: Store is closed.)`; back within the time the item is booked once), `test/core/platform/app_lifecycle_test.dart` (the gate decides first; a lock starting as the app comes back keeps the session from writing). Locking also waits for backups being written (the weekly backup had read a closed store).
- F65: `test/features/backup/model/encrypted_backup_manager_test.dart` group "two backups asked for at once (F65)" (fails on the code before the fix with the device's `PathNotFoundException ... (errno = 2)`), `android/app/src/test/.../BackupRulesTest.kt` (the rules of every Android version take `cloud/` only; only a backup to the Google account is noted)
- ARC-06: `test/features/lock/ui/lock_screen_test.dart` (a ledger without a password, and the fingerprint, open while the opening plays), `test/app/first_screen_test.dart` (each wait of `main()` made to fail)
- DAT-03: `infrastructure/storage/test/encrypted_database_test.dart` group "a write apart (DAT-03)", `test/core/ledger/persistence/sql_ledger_data_source_test.dart` (a change written apart keeps the same rows), `test/perf/batch_write_gate_test.dart` (20,000 entries renamed: the longest hold under 4.5% of the rename written at once; thresholds.md). A backup reads, seals and writes on a worker (`LedgerBackup.writeAll`, `EncryptedDatabase.readPaged`). A restore does every chunk's whole pipeline on a worker (open, unzip, decode, `accept`, write; review 155 R155-1): `infrastructure/vault/test/ledger_backup/ledger_backup_test.dart` (R155-1) and `test/perf/restore_gate_test.dart` (100,000 records: no check and no decode on the screen's isolate, one decode a record).
- AND-05: `android/app/src/test/.../BackgroundWorkTest.kt`, `UploadSessionTest.kt`, `test/app/android/market_cache_adapter_test.dart`, `test/app/lifecycle_services_test.dart` (the market job fetches only what the ledger needs), `test/features/backup/ui/backup_section_test.dart` and `test/core/platform/preferences_test.dart` (photos wait for Wi-Fi, the person's switch). Not done: an upload started by hand in the app is not resumed (its file is written for that upload and deleted after it).
- AND-07: `android/app/src/test/.../OffMainTest.kt`

## fixed in 3.4

Work package 3.4 (reminders and calendar). REM-05's test runs unskipped in `p3_4_reminders_test.dart`; the other findings had no known-defect test and are stated by the ordinary tests named (Kotlin tests run in both flavors).

- AND-02, REM-03, F48: `test/features/reminders/model/reminder_alerts_test.dart` (group F48: a day 3 days overdue is handed over, 8 days is past its grace; an overdue card; the nudge not told late; ids that stay; at most 160), `test/scenarios/reminders/reminder_dates_test.dart` (today's 9:00 still told at 10; the nudge over the 62 days), `test/features/reminders/model/reminder_rules_test.dart` (the table), `test/app/android/notification_adapter_test.dart` (what the phone is handed), `android/app/src/test/.../ReminderGraceTest.kt` (armed, posted at once within its grace, dropped beyond it, posted once)
- AND-03: `ReminderGraceTest.kt` (the broadcasts that re-arm, the exact-alarm permission among them, match the manifest)
- REM-01, REM-02: `test/app/ledger_session_test.dart` (group the inbox while the ledger stays open: coming back books, an item is taken out only once kept, a refused booking leaves it, a stop between the two books nothing twice, two reads at once), `test/core/ledger/persistence/write_queue_test.dart` (refusals counted)
- REM-05: `p3_4_reminders_test.dart`; `test/core/ledger/services/recurring_service_test.dart` (group unpostedDates), `test/features/reminders/model/calendar_sync_test.dart` and `test/features/reminders/ui/reminders_section_test.dart` (calendar access taken away still lets the link go)
- REM-04, F95: `calendar_sync_test.dart` (group calendarChanges; nothing changed writes nothing, a change keeps its event's id; no amounts unless turned on), `reminder_alerts_test.dart` (a closing price plans nothing again), `android/app/src/test/.../CalendarBridgeTest.kt`; the expedited sync request itself is Android's (not unit-testable)
- F81: `reminder_alerts_test.dart` (paying a card plans again at once), `test/features/reminders/model/coalesced_run_test.dart`
- F53, F45, F101, AND-11: `reminders_section_test.dart` (最多晚 1 小時 until alarms on the minute are allowed; a kind shown off while notifications are not allowed, and ticking it asks; budget reminders start off; the battery's 去開 says what to choose), `test/core/messages/reminder_messages_test.dart`, `reminder_rules_test.dart` and `notification_adapter_test.dart` (a channel per kind). AND-11's scanner without Play services is not built: it needs a camera permission and a QR decoding library, a new dependency; 3.5 already words the failure.

## fixed in decisions batch B

Owner decisions of 2026-11-23, no known-defect tests; the tests named cover them.

- D2: `.github/workflows/android.yml` job `sign` attests the signed APK's build provenance (`actions/attest-build-provenance` pinned by SHA; `id-token` and `attestations` on that job only)
- D15: `test/features/backup/model/old_key_backups_test.dart`, `drive_backup_test.dart` (backups marked with their key epoch), `test/core/messages/key_messages_test.dart`
- D18: `test/app/quarantine_notices_test.dart`
- D19: `test/core/ledger/persistence/book_migrations_test.dart` (group "a copy that cannot be kept holds the upgrade back"), `test/app/ledger_session_test.dart`, `test/app/upgrade_held_page_test.dart`
- D26: `infrastructure/vault/test/ledger_backup/backup_v5_test.dart`, `backup_v4_test.dart` (a version 4 fixture still restores), `test/scenarios/ledger/persistence/backup_book_version_test.dart`
- D29: `test/app/about_section_test.dart` (play flavor), `test/core/messages/update_messages_test.dart`
- D40: `android/app/src/test/.../BackgroundWorkTest.kt`
- D41: `infrastructure/storage/test/encrypted_database_test.dart` (group "a read apart"), `backup_v5_test.dart` (a write during the backup's read lands after it), `test/core/ledger/persistence/sql_ledger_data_source_test.dart`, host gate `test/perf/backup_read_gate_test.dart`
- D45: `android/app/src/test/.../ReminderAlarmsTest.kt`, device tests in `ReminderAlarmsDeviceTest.kt`

## fixed in FIX-R8

Findings of review round 8, no known-defect tests; the tests named cover them.

- D25/D71 (one as-of-today predicate): `test/scenarios/ledger/planned_entries_test.dart` (tags and a card leave 預定 out; an old book's trade dated later joins the holdings on its day), `test/core/ledger/services/report_service_test.dart`, `statement_service_test.dart`, `entry_query_service_test.dart`, `test/scenarios/cards/card_summary_test.dart`, `test/core/ledger/repositories/holding_repository_test.dart`; rule `test/rules/as_of_today_rules_test.dart`
- D86 (broker discount): `packages/ledger/trade_costs/test/calc/broker_discount_test.dart`, `packages/core/test/money/typed_text_test.dart`, `test/features/accounts/model/account_form_test.dart`, `test/core/messages/trade_messages_test.dart`
- Hard-coded rate and alert cap: `packages/ledger/trade_costs/test/calc/charges_test.dart`, `packages/design/test/display/amount_test.dart`, `test/app/android/notification_adapter_test.dart`, `android/app/src/test/.../ReminderAlarmsTest.kt`, device test in `ReminderAlarmsDeviceTest.kt`
- D56/D81 (wording): rule `test/rules/glossary_rules_test.dart`
- D41 (concurrency): `infrastructure/storage/test/encrypted_database_test.dart` (built with threads), `test/core/platform/store_threading_test.dart`, `test/core/ledger/persistence/sql_ledger_data_source_test.dart` (a backup starting the moment the last one ends), `test/features/backup/model/drive_backup_test.dart` (every page listed); the quarantine fingerprint was already cleared with its set, `test/app/quarantine_notices_test.dart`

## fixed in CORR-2

Work package CORR-2 (recurring items and state transitions). The two known-defect tests run unskipped in `p2_3_recurring_test.dart`; the other findings are stated by the ordinary tests named, among them the invariant tests of reviews 5 and 6 now in the suite.

- F82, R4: `p2_3_recurring_test.dart`; `test/features/recurring/model/recurring_form_test.dart` (CORR-2 group), `packages/ledger/entries/test/model/recurring_test.dart`, `test/core/ledger/commands/recurring_commands_test.dart` (days let go no longer fallen on are forgotten)
- LOG-09: `p2_3_recurring_test.dart`; `test/core/ledger/services/recurring_service_test.dart` (group "matching bookings to days")
- R1, R3, R5: `packages/ledger/entries/test/model/recurring_test.dart`, `test/features/recurring/model/recurring_form_test.dart`, `test/core/ledger/services/recurring_service_test.dart` (R3 yearly every three years; R5 a foreign day gone by), `test/core/ledger/commands/recurring_commands_test.dart`
- D66, D61, D68: `test/scenarios/recurring/recurring_invariants_test.dart` (review 5's Q1–Q6b, Q4 and Q6b now hold), `test/core/ledger/commands/recurring_commands_test.dart`, `test/scenarios/ledger/recurring_booking_test.dart`, `test/features/reminders/model/reminders_test.dart`, `test/core/messages/recurring_messages_test.dart`
- D75, D76: `test/scenarios/ledger/state/inverse_test.dart` (D1, D1o, D2, D3), `form_test.dart` (K1, K2), `persist_test.dart` (P1, P4: memory equals the book reopened), `test/core/ledger/repositories/entry_repository_test.dart`, `trash_repository_test.dart`, `infrastructure/storage/test/encrypted_database_test.dart` (a record moved and back keeps its place), `test/scenarios/ledger/trash_test.dart`
- D77: `test/scenarios/ledger/state/persist_test.dart` (T1), `test/scenarios/ledger/trash_test.dart`
- D78: `test/scenarios/ledger/state/persist_test.dart` (T2), `inverse_test.dart` (I2), `test/features/entries/ui/trash_section_test.dart`, `test/core/messages/trash_messages_test.dart`
- D79, D80: `test/scenarios/ledger/state/form_test.dart` (DR2, DR3), `packages/ledger/entries/test/model_test.dart`, `test/core/ledger/persistence/codec/record_json_test.dart`

## fixed in FIX-R17

Review round 17. No known-defect id: the findings are stated by ordinary tests. D78 (restore holds, all or nothing) and the let-go day a restored booking takes back: `test/core/ledger/commands/entry_commands_test.dart`; the listener scan over whole files: `test/rules/ledger_listeners_test.dart`; the seeded fuzzers of the review, run from `ledger_test.dart`, `recurring_service_test.dart`, `entry_query_service_test.dart` and `entry_repository_test.dart` (sources in `test/support/fuzz/`; `--dart-define=FUZZ_SEEDS=60` for more seeds).

## fixed in FIX-R20

Review round 20. No known-defect id: the findings are stated by ordinary tests. A restore told once, at rest (R20 #1), group members weighed with their root (#2) and an undo that leaves held entries in the trash (#3): `test/core/ledger/commands/entry_commands_test.dart` (groups "R20: …"), `test/core/messages/trash_messages_test.dart`; the trash's `letGo` read, every field written of each record kind read (#4): `test/core/ledger/persistence/codec/record_fields_test.dart`; the listener scan with comments and strings blanked out and the review's evasions (#5): `test/rules/ledger_listeners_test.dart`; closed accounts, refund pairs and restores with random answers in the fuzzers, with the book/trash partition and an unchanged refused restore after every step (#6): `test/support/fuzz/ledger_fuzz.dart`, `recurring_fuzz.dart`, `restore_invariants.dart`.

## fixed in FIX-R26

Review round 26. No known-defect id: the findings are stated by ordinary tests. Month and year steps held to the month's last day (#1): `test/scenarios/cards/card_summary_test.dart` (group "R26: a cycle that starts on a close held to the month end": closing day 29/30/31 after 28/29 Feb and 30 Apr/Jun/Sep/Nov), `test/scenarios/cards/card_page_test.dart` (第 5 / 31 天), `test/scenarios/investments/holding_price_chart_test.dart` (31 Mar, 31 Dec, 29 Feb), `test/scenarios/investments/returns_test.dart`, `test/features/recurring/forms/recurring_repeat_test.dart`, `packages/core/test/time/utc_days_test.dart` (`monthsAfter`), rule B4 `tooling/rules/test/rules_test.dart` (group "a step that keeps its day (R26)"); the folder copy kept when a run is stopped in the Drive stage (#2): `android/app/src/test/.../BackupPlanTest.kt` (`inTurn`); the store revision continued across a key reset and a salvage (FIX-R22 open item 4): `infrastructure/storage/test/encrypted_database_test.dart`, `infrastructure/vault/test/ledger_vault/reset_keys_test.dart`, `infrastructure/vault/test/ledger_vault/ledger_vault_test.dart`, `test/features/backup/model/encrypted_backup_manager_test.dart`.

## fixed in FIX-R27

Review round 27 (findings 1–4, 6) and D115. No known-defect id: the findings are stated by ordinary tests. A folder backup judged by the key epoch in its header, and one with no readable header and no written time kept (#1): `test/features/backup/model/old_key_backups_test.dart` ("review 27 finding 1"), `infrastructure/vault/test/ledger_backup/ledger_backup_test.dart` (`headerOf`), `android/app/src/test/.../FolderFilesTest.kt`; a Drive download capped at the size Drive gives (#2): `test/features/backup/model/drive_backup_test.dart`, `test/scenarios/backup/drive_http_test.dart`; only Accept, Accept-Encoding, User-Agent and Range carried to another origin (#3): `test/core/platform/bounded_https_test.dart`; caps and refused redirects said as refusals (#4): `test/scenarios/backup/drive_http_test.dart`, `test/features/settings/model/app_update_test.dart`; the price cache kept on a read error (#6): `test/features/investments/model/price_months_test.dart`; a restored book one revision past the ledger it replaces and its backup (D115): `infrastructure/vault/test/ledger_vault/ledger_vault_test.dart`, `infrastructure/vault/test/ledger_backup/ledger_backup_test.dart`, `test/features/backup/model/encrypted_backup_manager_test.dart`.

## fixed in FIX-R28

Review round 28 (findings 2, 3, 4, 5, 7, 8) and FIX-R27 open item 1. No known-defect id: the findings are stated by ordinary tests. A card's next close found from the cycle after the last one, two closes moved apart (#2): `test/scenarios/cards/card_summary_test.dart` ("R28: two closes moved apart…"), `test/scenarios/cards/card_page_test.dart` (第 21 / 42 天, the move picker on 22 Mar); a book not made again given up after `LedgerVault.salvageTries` in a launch and set aside, and `Salvaged` kept when its note cannot be let go of (#3): `infrastructure/vault/test/ledger_vault/ledger_vault_test.dart`, `test/core/platform/startup_test.dart` ("review 28"); a stop never replaced by a failure to write down, and `delivered.json` written only on a change (#4): `android/app/src/test/.../BackupPlanTest.kt` (`inTurn`), `android/app/src/androidTest/.../BackupWorkerDeviceTest.kt`; rule B4 on steps in brackets, with hours, local, by a year value and in `?:` (#5): `tooling/rules/test/rules_test.dart` (group "steps written another way (R28)"); a yearly month held from the start's day (#7): `test/features/recurring/model/recurring_form_test.dart`; `shiftMonth` below year 0 (#8): `packages/core/test/time/month_arithmetic_test.dart`; a restore from above every revision known delivered and the book it replaces (FIX-R27 open item 1): `test/features/backup/model/outbox_test.dart`, `test/core/platform/startup_keys.dart`, `test/features/lock/ui/lock_screen_test.dart`, `infrastructure/vault/test/ledger_vault/ledger_vault_test.dart`.

## fixed in FIX-R29

Review round 29 (findings 1–7). No known-defect id: the findings are stated by ordinary tests. A custom export compared by day, a picked start kept east and west of UTC (#1): `test/app/settings_page_test.dart` ("自訂 from a picked day"; CI runs it under TZ=Asia/Taipei and TZ=America/New_York too), rule B4 on a local midnight compared as a moment (`tooling/rules/test/rules_test.dart`, group "a local midnight compared (R29)"); 本週／近 30 天 stepped by calendar days across a change of the clocks (#2): `test/features/entries/ui/entries_filter_sheet_test.dart` (New York, 10 Mar 2026); a yearly month held from the day chosen, months tried one after another (#3): `test/features/recurring/model/recurring_form_test.dart` ("review 29"); a full phone not counted against `salvageTries`, the lock screen saying so (#4): `infrastructure/storage/test/no_space_test.dart`, `infrastructure/vault/test/ledger_vault/ledger_vault_test.dart`, `test/core/platform/startup_test.dart`, `test/features/lock/ui/lock_screen_test.dart` ("review 29"); a note that cannot be let go of on opening told to `noteFailed` (#5): `infrastructure/vault/test/ledger_vault/ledger_vault_test.dart`; a Drive download bounded by the listing's size (#6): `test/features/backup/model/drive_backup_test.dart`; the open gate's text (#7): `test/perf/thresholds.md`.

## fixed in PERF-2

Review round 32, performance findings 1.1, 1.2, 1.4 and 1.6. No known-defect id: the findings are stated by ordinary tests and host gates (`test/perf/thresholds.md`, "Review 32"). The investments' returns kept per change of the entries, the market and the day, each answer once, a stock from its own trades (#1.1): `test/scenarios/investments/returns_test.dart` (every answer equal to the old whole-book working, fuzzed), `test/scenarios/investments/investments_test.dart` (kept across 隱藏金額), `test/core/ledger/repositories/entry_repository_test.dart` (the stock index, fuzzed), gate `test/perf/returns_gate_test.dart`; the eight whole-book reads put together from counts kept a month at a time (#1.2): `test/core/ledger/services/month_tallies_test.dart` (equal to one pass over every entry through saves, edits, deletes and undo, batches and new days, fuzzed), gate `test/perf/whole_book_reads_gate_test.dart`; the integrity check at open without a set per entry (#1.4): `test/core/ledger/services/integrity_service_test.dart`, gate `test/perf/integrity_gate_test.dart`; an import's sales checked against their own stock (#1.6): `test/core/ledger/services/entry_validator_test.dart` (group "trades checked one after another", fuzzed against the whole replay), gate `test/perf/trade_run_gate_test.dart`.

## fixed in ONE-2

Review round 32 (findings 2.1–2.3, the NAT-1 row) and review 2 (K1–K4 in part). No known-defect id: the findings are stated by ordinary tests. The backups' keep, rhythms and names from one owner, handed to the background job in `ready.json` (2.1): `test/features/backup/model/backup_rules_test.dart`, `test/features/backup/model/outbox_test.dart`, `android/app/src/test/.../BackupPlanTest.kt`, `android/app/src/androidTest/.../BackupWorkerDeviceTest.kt`; the app's file and folder names from one owner, mirrored for Android (2.2): `test/core/platform/app_files_test.dart`, `test/rules/backup_rules_test.dart`; a new category's colour from one list (2.3): `packages/ledger/accounts/test/model/category_test.dart`, `test/scenarios/import_export/import_file_test.dart`; the Kotlin side's words, the calendar mark and the widget's days ahead handed over by the app, with fallbacks held to it (NAT-1, K1, K2): `test/core/messages/native_messages_test.dart`, `test/scenarios/app/widget_words_test.dart`, `test/features/overview/model/home_widget_test.dart`, `android/app/src/test/.../WidgetViewTest.kt`, `CalendarBridgeTest.kt`, `android/app/src/androidTest/.../RemindersDeviceTest.kt`; no Chinese text, app file name, backup ending or day in milliseconds in other Kotlin files: `test/rules/kotlin_literals_test.dart`; guards and plans in `owners.yaml`: `tooling/rules/test/owners_test.dart`.

## fixed in PRIV-1

Review 2 (S1, the Kotlin OffMain and receivers), review 32 (1.3, the PRIV and 3.3b rows) and review 33 (finding 4). No known-defect id: the findings are stated by ordinary tests. The Google account, the backup folder and its name and the budgets told of sealed by the Keystore, never in the plain settings file, an older file sealed when opened, a Keystore that will not seal keeping them as before (S1, PRIV): `test/core/platform/preferences_test.dart` (group "PRIV-1"); the background jobs handed only what they read, in `background.json`, the folder sealed and noted by an id (PRIV): `test/core/platform/preferences_test.dart` (group "the background jobs…"), `test/features/backup/model/backup_rules_test.dart` ("PRIV-1"), `test/core/platform/app_files_test.dart`, `android/app/src/androidTest/.../BackupWorkerDeviceTest.kt`; settings written off the UI thread, changes together in one write, renamed over whole (1.3, 3.3b): `test/core/platform/preferences_test.dart` (group "3.3b: kept off the UI thread…"); each change telling only its part, so a background backup plans no reminders and writes no widget (3.3b): `test/core/platform/preferences_test.dart` (group "3.3b: a change tells only…"), `test/rules/preference_listeners_test.dart`; the settings opened as a start step (`test/app/first_screen_test.dart`); OffMain on a bounded pool and the receivers through `goAsync` (review 2, PRIV): `android/app/src/test/.../OffMainTest.kt`, `ReceiverWorkTest.kt`; the exported diagnostics an allow-list, Drive's refusal its status and reason code (review 33 #4): `test/core/diagnostics/error_log_test.dart` (group "review 33"), `test/scenarios/backup/drive_http_test.dart`, `test/features/settings/model/app_update_test.dart`, `android/app/src/test/.../BackupPlanTest.kt` (`problemOf`).

## fixed in FIX-R35

Review round 34 (findings 2–6) and the PRIV-1 leftovers (the receivers' own threads, the budget notices' tag). No known-defect id: the findings are stated by ordinary tests. A budget undo (taken away, a tag renamed, a merge) leaves a budget set or taken away since (#2): `test/core/ledger/repositories/budget_repository_test.dart` ("R34: restore leaves…"), `test/core/ledger/commands/budget_commands_test.dart`, `category_commands_test.dart`, `entry_commands_test.dart` ("R34: a tag rename undo…"); an import undo takes back only the entries it added, unchanged and not refunded since, and says how many stayed (#3): `test/core/ledger/commands/entry_commands_test.dart` ("R34: an import undo…"), `test/core/messages/trash_messages_test.dart`; the Keystore asked twice at the start, a clear while the sealed part is unread never undone (#4): `test/core/platform/preferences_test.dart` ("R34: …"); the background job's failures under 背景備份 and the place, as an ASCII code (#5): `test/features/backup/model/outbox_test.dart` ("R34: …"), `android/app/src/test/.../BackupPlanTest.kt`, `BackupWorkerDeviceTest.kt`; a socket or TLS fault's errno, the own packages' exceptions keeping their words (#6): `test/core/diagnostics/error_log_test.dart` ("R34: …"); the receivers on threads of their own: `android/app/src/test/.../ReceiverWorkTest.kt`; a budget notice's tag an id: `test/scenarios/reminders/budget_alerts_test.dart`, `packages/core/test/foundation_values/identity_test.dart`.

## fixed in N4

Work package N4 (the import/export contract) and D100. No known-defect id was fixed here: IMP-02 was left for later, as an entries CSV carries no account's currency, opening balance or billing days (its groups came back). Its currency part was fixed in FIX-R46 and the rest decided by D138 (section "fixed in FIX-R46"); nothing is skipped. The rest is stated by ordinary tests. One column definition for the header, the writer and the reader: `packages/domain/test/data_exchange/columns_test.dart`, `cells_test.dart`; ids, refunds named by id, groups, recurring links, the day-trade flag (D6) and the mark (D52), a stable row order: `test/scenarios/import_export/columns_test.dart`; random books exported and imported as themselves: `test/scenarios/import_export/round_trip_test.dart`; Big5 and UTF-8 with or without a byte order mark: `packages/domain/test/data_exchange/file_text_test.dart`, `big5_table_test.dart`, `test/scenarios/backup/hand_over_test.dart`, `test/scenarios/import_export/file_text_test.dart`; one e-invoice reader for the ministry CSV and the M and D lines: `packages/domain/test/data_exchange/e_invoice_test.dart`; the loose CSV reader deleted (D100): `test/baseline/import_baseline_test.dart`.

## fixed in FIX-R39

Review round 37 (findings 1–3) and the notices' salt under a Keystore that never seals. No known-defect id: the findings are stated by ordinary tests. A refund goes back in the currency of its spending, card spending to the card, one rule for the composer and the import, an import's refund weighed against spending of the same file (#1): `packages/ledger/entries/test/rules/entry_rules_test.dart` ("a refund goes back in the currency…"), `test/scenarios/import_export/import_reader_test.dart` ("a refund naming its spending (review 37 1)"); a 群組 of the file never joins one of the book or its trash (#2): `import_reader_test.dart` ("a 群組 of the file (review 37 2)"); importing into a book already holding part of the file, some files forged (#3): `test/scenarios/import_export/round_trip_test.dart`; the salt kept plain while the Keystore will not seal, the same at every start: `test/core/platform/preferences_test.dart` ("review 37: …").

## fixed in FIX-R46

Review round 45. LOG-01 and REC-01 were already fixed (R5 holds a foreign day with no rate; D61 holds a resumed item with more than one day waiting): `p2_3_recurring_test.dart` runs both in the ordinary suite (LOG-01 updated to the `AutoBooking` result: nothing booked, one held). F14: `p2_3_recurring_test.dart` (a day of an auto item already entered by hand, unlinked, on its account with its kind, amount and category, is not booked again); `RecurringService.enteredByHand` in `test/core/ledger/services/recurring_service_test.dart` ("a day already entered by hand"). IMP-02 (the currency part): `p6_1_import_test.dart` (US$12.50 comes back as 1250 cents worth NT$400 in a US$ account; groups and an income's payer kept); an amount kept in a currency other than NT$ is written after its code (`USD 12.50`), an account the file makes is kept in the currency its amount names, an account of the book kept in another refuses the line: `packages/domain/test/data_exchange/cells_test.dart` ("IMP-02"), `test/scenarios/import_export/import_file_test.dart` ("IMP-02"), the property `test/scenarios/import_export/round_trip_test.dart` ("IMP-02: … a book with none of their accounts"). IMP-07, the rest of IMP-02's round trip (opening balances, card billing days): won't fix, by design (D138): accounts travel with the backup, the CSV carries entries only. BUD-01 (D128): `p2_2_budgets_test.dart` (raised on Dec 10, November keeps 10,000 and December is 15,000 plus November's 4,000 left); a budget keeps its earlier limits (`Budget.earlier`, each a `BudgetStep` until the month the next counted from), `BudgetService.allowance` reads the month's: `test/core/ledger/commands/budget_commands_test.dart` ("D128"), `test/core/ledger/persistence/codec/record_json_test.dart` ("D128": round trip, and a row kept before the history has its one limit in every month, so no book step is needed), `record_fields_test.dart`. PKG-02: `p2_5_market_test.dart` (JPY left off the second board keeps 0.2125); the stored board keeps a currency a later board left out, with the day of the board it is of (`days`, `Market.rateDays`), and the dated table puts it on that day: `test/core/ledger/persistence/codec/market_days_test.dart` ("PKG-02"). A row whose test passes when enabled is now caught: CI's 「Known defects still fail」 step, `tool/known_defects_still_fail.dart`, `test/tool/known_defects_still_fail_test.dart`.

## fixed in P4-1

- DEB-02 (D131, review 53 #1): 記一筆還款 opens on the month's principal with its interest as a fee under 利息; `modules/loans/test/feature/loan_page_test.dart` (probe P3's split), `test/scenarios/loans/loan_repayment_test.dart` (尚欠, the bank, 利息 spending, net worth, parity).

## fixed in FIX-R45

- LOG-06 (2.4): a purchase goes to the trash with its refunds and comes back with them; emptying a purchase from the trash for good empties its refunds there with it (D127, review 44 1, D141). `p2_4_accounts_test.dart`; `test/core/ledger/commands/entry_commands_test.dart` ("D127: …"); `test/features/entries/ui/trash_section_test.dart`.
- ENT-02 (4.2): spending split in NT$ moved to a foreign account ends its split, under its first part's category, so no split is shown that is saved as none (review 43 5). `p4_2_forms_test.dart`; `test/features/entries/model/compose_form_test.dart` ("R43 5: …").
- ACC-03 (2.4): a balance typed on an account with records is written as a 對帳調整 entry dated today, so its history, a card's closed statements and past net worth stay (D130 provisional, review 51 1); it still counts as 其他支出/其他收入 until ACC-01. `p2_4_accounts_test.dart` (two tests).
- ACC-02 (2.4): an account with records keeps its kind; one without changes only when asked first, its balance and rules starting over; a kind set any other way is not saved; a card is never offered to an account in another currency (D125, review 43 4). `p2_4_accounts_test.dart`; `test/features/accounts/model/account_form_test.dart` ("D125: …"), `test/features/accounts/forms/account_editor_state_test.dart`.

Review round 43 (findings 1, 3, 4 …) are stated by ordinary tests: `packages/ledger/entries/test/rules/refund_carry_test.dart`, `test/core/ledger/commands/entry_commands_test.dart` ("D126: …"), `test/features/entries/model/compose_form_test.dart` ("D126: …"), `test/features/accounts/model/account_form_test.dart` ("R43 3: …").

## not covered

The findings the first audit left without a test of their own, as reviewed again in the full audit: 121 then. Now 23 are stated by tests elsewhere (the test is named), 33 are not a test's to state (code organisation, the tests themselves, product or roadmap choices, repository settings), and 65 still have none.

### Stated by tests elsewhere

- PKG-01 (S2, 1.3): the discount is each account's own or the phone-wide 券商手續費折扣 (D7, `test/features/accounts/model/account_form_test.dart`); a day trade is kept and taxed at its rate (D6, `test/scenarios/ledger/commands/write_rules_test.dart`, group "D6: a day trade"); settlement skips Taiwan's market holidays (`test/core/ledger/trading_test.dart`, "settlement is T+2 on market days, holidays skipped (D24)"), and the fee's rounding and minimums are there too
- F24 (S2, 1.4): decided as a warning that does not block (`NegativeBalanceAfter`): `test/scenarios/ledger/commands/write_rules_test.dart` (group "the warning before a buy (F24)")
- F77 (S2, 2.2): the month's total budget over or near is told like a category's: `test/features/reminders/model/reminder_alerts_test.dart` ("review 51 4", "review 159 R159-8")
- F80 (S2, 2.2): decided by D128: a carry adds what the month before left, never less than nothing: `test/scenarios/ledger/planning_test.dart` ("a carried budget adds only last month's leftover", "…overspent last month allows its full limit"), `test/core/ledger/commands/budget_commands_test.dart` ("D128")
- F18 (S2, 4.4): `test/scenarios/app/ui_test.dart` ("every place opens": a card behind slides to the front, a second tap opens it)
- CAT-01 (S2, 5.4): a merge is undone in one step and the budgets are added together: `test/core/ledger/commands/category_commands_test.dart` (group "an undo (D82)"), `test/scenarios/reminders/shared_plan_property_test.dart`
- LOG-10 (S2, 5.4): a batch edit and a run of trades are checked one after another, held by the timing gates `test/perf/batch_write_gate_test.dart` and `trade_run_gate_test.dart` (PERF-2 #1.6)
- REC-03 (S3, 2.3): items worth NT$0 (no rate yet) are left out of 訂閱總覽, so there is no total of nothing to share: `modules/recurring/test/calc/subscriptions_test.dart` (FIX-R53)
- TST-03 (S2, 0.2): the timing gates of `test/perf` judge every host check (`thresholds.md`), and `scale_bench_test.dart` now checks what it reads back under loose ceilings
- LOG-03 (S2, 1.4): `test/scenarios/ledger/commands/write_rules_test.dart` (group "entries": a transfer to nowhere, split parts that do not add up, instalments off a card)
- LOG-07 (S2, 1.4): `test/scenarios/ledger/commands/write_rules_test.dart` (group "recurring items (LOG-07)"), `packages/ledger/entries/test/rules/record_rules_test.dart`
- REC-02 (S2, 2.3): 略過 a day due: `test/scenarios/recurring/recurring_page_test.dart` ("review 47 1"); moving a day off a holiday is feature work, not a defect
- LOG-04 (S2, 2.4): a card paid more than it owed counts as held in net worth, and both readings of net worth agree: `test/core/ledger/services/balance_service_test.dart` ("a card paid more than it owed…")
- SET-01 (S2, 4.1): every setting is one entry of `settingTopics`, from which the pages and search are made: `test/rules/settings_search_rules_test.dart`
- RPT-01 (S2, 5.4): 自訂 takes a run of days: `modules/reports/test/feature/reports_page_state_test.dart` ("自訂 picks a run of days")
- RPT-05 (S2, 5.4): held by `test/perf/year_report_gate_test.dart`
- DAT-04 (S2, 6.2): the book is opened on a worker (D51), held by `test/perf/open_gate_test.dart`
- DAT-11 (S3, 1.4): `test/scenarios/ledger/commands/write_rules_test.dart` ("replaceAll refuses a date that is not a UTC midnight (DAT-11)")
- DAT-13 (S3, 1.4): `test/core/ledger/persistence/sql_ledger_data_source_test.dart` ("a malformed backup row is a FormatException naming it (DAT-13)")
- F56 (S3, 1.4): `test/scenarios/ledger/commands/write_rules_test.dart` ("save refuses a split part of nothing (F56)"), `test/features/entries/model/compose_form_test.dart`
- F68 (S3, 1.4): `test/scenarios/ledger/commands/write_rules_test.dart` ("addAccount refuses a blank name"), `test/features/accounts/model/account_form_test.dart`
- LOG-11 (S3, 1.4): `test/scenarios/ledger/commands/write_rules_test.dart` (group "accounts (LOG-11, F68)": closing day 0, a close moved more than a week)
- INV-05 (S3, 5.4): the returns are kept per change and a stock read from its own trades, held by `test/perf/returns_gate_test.dart` (PERF-2 #1.1)

### Not a test's to state

- DSN-04 (S2, 5.2): feature request (more of the platform pickers' abilities)
- IMP-03 (S2, 6.1): feature request (column mapping); Big5 and a byte order mark are read since N4
- TST-01 (S2, 0.1): about the tests themselves (how evenly they cover the app); the full audit's test review follows it, not a test
- TST-05 (S2, 0.2): the storage package's own test harness (`infrastructure/storage`), not app behaviour
- BUD-03 (S2, 2.2): the forecast's method is a product choice
- BUD-04 (S2, 2.2): feature request (budgets over other periods); roadmap
- INV-07 (S2, 2.5): a product choice (the market's colours)
- ARC-02 (S2, 4.1): code organisation (how state is handed down), not behaviour
- DAT-06 (S2, 4.1): how pages listen; its cost is held by `test/perf/rebuild_gate_test.dart`
- DSN-02 (S2, 4.1): how the theme is switched; code organisation
- ARC-01 (S2, 4.3): code organisation; the layer and size rules are in `tooling/`
- ARC-08 (S2, 4.3): code organisation; `tooling/architecture_checks` holds the folder rules
- DSN-06 (S2, 5.3): no localisation layer: a product decision (the app is Traditional Chinese only, `test/scenarios/app/phone_language_test.dart`)
- DSN-07 (S2, 5.5): a product choice (portrait only or wide layouts)
- CI-01 (S2, 6.3): owner: move the signing secrets into a protected GitHub Environment (repository Settings › Environments), a setting no test can make
- TST-04 (S3, 0.1): about the tests themselves (fixtures from the demo book), not app behaviour
- TST-06 (S3, 0.1): about the tests themselves (weak assertions); the full audit's test review takes them one by one
- TST-02 (S3, 0.2): coverage tooling (`tooling/architecture_checks`), not app behaviour
- PKG-08 (S3, 1.3): stopped in 1.3: the 2027 and 2028 rows of the rate table are the end dates the law in force sets (bond-ETF exemption, day-trade halving), not forecasts, and `test/baseline/fees_and_tax_baseline_test.dart` pins the 2027 bond-ETF tax
- ENT-12 (S3, 1.4): code organisation; what every save path must refuse is in the write rules, which the commands enforce (`test/scenarios/ledger/commands/write_rules_test.dart`)
- LOG-13 (S3, 2.4): feature request (revolving interest, minimum due); roadmap
- DAT-07 (S3, 4.1): how caches are let go; a correctness check is `test/scenarios/ledger/ledger_cache_consistency_test.dart`, the rest is cost
- DAT-10 (S3, 4.1): code organisation of `Ledger`, not behaviour
- OVR-01 (S3, 4.1): cost, not correctness; `test/perf/rebuild_gate_test.dart` holds it
- ENT-13 (S3, 4.2): code organisation of the composer
- ENT-14 (S3, 4.2): a product choice (keyboard opened at once, last account)
- AND-08 (S3, 4.5): the channel contract is a tooling check (`tooling/architecture_checks/test/channel_contract_test.dart`); per-adapter tests are kept beside each adapter in `test/app/android`
- DSN-09 (S3, 5.5): build assets (font size, glyph generation), not app behaviour
- IMP-06 (S3, 6.1): feature request (other export formats); roadmap
- AND-10 (S3, 6.3): build configuration (SDK versions, release signing), not app behaviour
- CI-02 (S3, 6.3): release policy of the repository (keeping old releases, attestation), not app behaviour
- CI-03 (S3, 6.3): repository settings (Dependabot for Gradle), not app behaviour
- CI-04 (S3, 6.3): repository governance files, not app behaviour

### Still without a test

Most were observed on a device (layout, gestures, what TalkBack reads) or were found by reading code with no reproduction; each keeps the reason it had.

- F20 (S2, 2.4): design intent open: whether the first instalment belongs to the current statement
- F30 (S2, 2.4): observed on a device; UI, visual or platform behaviour with no deterministic unit or widget assertion
- ENT-07 (S2, 2.5): needs rates with dates (new data model in 2.5)
- F61 (S2, 2.5): the wrong input is the fetched previous close; the fix needs adjusted closes (new market data)
- F04 (S2, 4.2): observed on a device; UI, visual or platform behaviour with no deterministic unit or widget assertion
- F17 (S2, 4.2): observed on a device; UI, visual or platform behaviour with no deterministic unit or widget assertion
- F49 (S2, 4.2): observed on a device; UI, visual or platform behaviour with no deterministic unit or widget assertion
- F11 (S2, 4.4): observed on a device; UI, visual or platform behaviour with no deterministic unit or widget assertion
- F15 (S2, 4.4): observed on a device; UI, visual or platform behaviour with no deterministic unit or widget assertion
- F108 (S2, 5.1): observed on a device; UI, visual or platform behaviour with no deterministic unit or widget assertion
- F109 (S2, 5.1): observed on a device; UI, visual or platform behaviour with no deterministic unit or widget assertion
- F104 (S2, 5.2): observed on a device; UI, visual or platform behaviour with no deterministic unit or widget assertion
- F32 (S2, 5.4): observed on a device; UI, visual or platform behaviour with no deterministic unit or widget assertion
- F87 (S2, 5.4): observed on a device; UI, visual or platform behaviour with no deterministic unit or widget assertion
- RPT-02 (S2, 5.4): needs a new period-aware tag count API
- ACC-04 (S3, 2.4): the fix is a prompt at archive time; the correct end state is not one assertion
- F16 (S3, 2.4): observed on a device; UI, visual or platform behaviour with no deterministic unit or widget assertion
- LOG-05 (S2, 2.5): no executed reproduction; not turned into a test
- F59 (S2, 4.2): no executed reproduction; not turned into a test
- ARC-03 (S2, 4.4): no executed reproduction; not turned into a test
- ENT-10 (S2, 4.4): no executed reproduction; not turned into a test
- DSN-03 (S2, 5.1): no executed reproduction; not turned into a test
- F47 (S2, 5.1): no executed reproduction; not turned into a test
- F50 (S2, 5.1): no executed reproduction; not turned into a test
- DSN-05 (S2, 5.2): no executed reproduction; not turned into a test
- F09 (S2, 5.2): no executed reproduction; not turned into a test
- F100 (S2, 5.2): no executed reproduction; not turned into a test
- F13 (S2, 5.2): no executed reproduction; not turned into a test
- F35 (S2, 5.2): no executed reproduction; not turned into a test
- F57 (S2, 5.2): no executed reproduction; not turned into a test
- F93 (S2, 5.2): no executed reproduction; not turned into a test
- RPT-03 (S2, 5.4): no executed reproduction; not turned into a test
- RPT-04 (S2, 5.4): no executed reproduction; not turned into a test
- IMP-05 (S2, 6.1): no executed reproduction; not turned into a test
- F70 (S3, 1.5): no executed reproduction; not turned into a test
- F33 (S3, 2.3): no executed reproduction; not turned into a test
- F94 (S3, 2.3): no executed reproduction; not turned into a test
- F31 (S3, 2.4): no executed reproduction; not turned into a test
- F55 (S3, 2.4): no executed reproduction; not turned into a test
- F27 (S3, 2.5): no executed reproduction; not turned into a test
- F28 (S3, 2.5): no executed reproduction; not turned into a test
- F60 (S3, 2.5): no executed reproduction; not turned into a test
- F62 (S3, 2.5): no executed reproduction; not turned into a test
- PKG-03 (S3, 2.5): no executed reproduction; not turned into a test
- PKG-06 (S3, 2.5): no executed reproduction; not turned into a test
- F23 (S3, 4.2): no executed reproduction; not turned into a test
- F58 (S3, 4.2): no executed reproduction; not turned into a test
- F10 (S3, 4.4): no executed reproduction; not turned into a test
- F12 (S3, 4.4): no executed reproduction; not turned into a test
- F54 (S3, 4.4): no executed reproduction; not turned into a test
- AND-09 (S3, 4.5): no executed reproduction; not turned into a test
- ARC-10 (S3, 5.2): no executed reproduction; not turned into a test
- DSN-08 (S3, 5.2): no executed reproduction; not turned into a test
- F01 (S3, 5.2): no executed reproduction; not turned into a test
- F64 (S3, 5.2): no executed reproduction; not turned into a test
- F74 (S3, 5.2): no executed reproduction; not turned into a test
- CAT-02 (S3, 5.4): no executed reproduction; not turned into a test
- ENT-11 (S3, 5.4): no executed reproduction; not turned into a test
- ENT-15 (S3, 5.4): no executed reproduction; not turned into a test
- F36 (S3, 5.4): no executed reproduction; not turned into a test
- F37 (S3, 5.4): no executed reproduction; not turned into a test
- F88 (S3, 5.4): no executed reproduction; not turned into a test
- F89 (S3, 5.4): no executed reproduction; not turned into a test
- INV-04 (S3, 5.4): no executed reproduction; not turned into a test
- AND-04 (S3, 6.3): no executed reproduction; not turned into a test
