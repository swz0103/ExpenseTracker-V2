# ADR-0014：分錄是紀錄算出的索引，畫面切換前有期限

- 狀態：已移除（2026-12-18，選項 C 提早做完）：分錄的程式、測試、效能關卡與開關 `KEEP_JOURNAL` 整個拆掉，見文末「移除（2026-12-18）」；舊帳本既有的分錄照舊在開帳後清掉。先前為收起（2026-12-17，[D174](../decisions.md#d174)，第 4 點的結論：正式版不記分錄、程式與開關保留），再之前為採用（2026-12-10；期限照第 4 點，[D169](../decisions.md#d169)）
- 相關：ADR-0001 第 2 節（單一模型）、ADR-0008（帳本聚合）、ADR-0012（帳本留在 App）；現況在 [帳本](../architecture/ledger.md#分錄已移除)

## 背景

工作包 2.0 起，App 每次存檔後在背景把動到的紀錄記成分錄（`packages/kernel`、packages/ledger/postings、`infrastructure/storage` 的 journal_store.dart、App 的 core/ledger/journal/ 與 `JournalKeeper`），再拿分錄算出的數字和畫面上的數字比對（`checkParity`），不同就寫進診斷紀錄。開帳時分錄若不是這一版規則、這一個 `revision` 算的，就在 worker isolate 整本重放（[D49](../decisions.md#d49)、[D51](../decisions.md#d51)）。

這些決定散在 [D47](../decisions.md#d47)、[D49](../decisions.md#d49)、[D51](../decisions.md#d51)、[D87](../decisions.md#d87)、[D88](../decisions.md#d88) 等決策，repo 裡沒有一份寫「為什麼要有分錄、什麼時候畫面改讀它、做不到時怎麼辦」。2026-12 的檢查量到：

| 項目 | 量測（2026-12，eb7bd9d） |
| --- | --- |
| 只為分錄存在的程式 | 約 7,100 行（kernel 1,868、ledger_postings 1,431、journal_store 913、App 的 journal 1,551、keeper／重放／開帳 1,347） |
| 讀分錄的畫面 | 0（features、core/widgets、modules 的 lib 都沒有用 `BookReader`） |
| 正式版每次存檔多做的事 | 記成分錄；背景比對動到的帳戶、月份與股票（`scopeOfWrite`，PRF-01），在畫面 isolate 上分段跑、每段不超過 `workSlice`（PRF-02） |
| 開帳多做的事 | 標記不符時整本重放（worker isolate）；只差幾筆時補記，最多 `catchUpMost` 筆（PRF-08） |

ADR-0001 在 2026-10-21 拿掉雙模型，原因是「兩套各自計算、彼此不一致」。分錄看起來像把它加回來，所以要寫清楚它和當時的雙模型哪裡不同、成本換到什麼、什麼時候收尾。

## 決策

1. **紀錄仍是唯一真相，分錄只是索引。** 寫入只寫紀錄；分錄由紀錄算出、可整批重建，存在同一個加密檔的衍生資料表，不進備份。分錄和紀錄不一致時，以紀錄為準、重放分錄，不會反過來。ADR-0001「帳本只有一份」指的是真相只有一份，這點不變；和 2026-10-21 拿掉的雙模型不同的地方是：那套事件日誌是寫入的目的地，分錄不是。
2. **比對在正式版照開。** 使用者寄來的診斷紀錄是分錄在真實帳本上算對的唯一證據（App 不回傳任何資料），所以比對留在正式版。
   - 成本的控制：只比對這次動到的部分、分段跑、不擋畫面；空間不足時停掉。
   - 不改成只在 debug 或抽樣：抽樣會讓「從沒看到過不一致」這個切換條件失去意義。
   - 開帳時，若上一次整本比對一致後紀錄（`revision`）、規則（`journalRules`）、App build 與日子都沒變，就不再整本比對：再比一次不會有新證據，所以不是抽樣；任何一項變了照舊整本比對。
   - 行情不在這四項裡：同一天報價更新（`market_sync` 寫入不推進 `revision`）後再開帳不會重比。這是刻意的：比對裡會隨行情變的數字（淨資產、資產負債列）兩邊都用 App 自己的估值函式（`appValuer`，同一份收盤價與匯率）算；行情底下的數量（每檔股數、成本、各帳戶以原幣計的餘額）則是不看行情的獨立比對項，紀錄沒變它們就不會變。
   - 新報價唯一可能多露出的，是原本價格為 0 時被乘掉的數量差，而那種差在股數比對已經看得到；最晚隔天（日子變了）也會整本重比。
3. **畫面改讀分錄的條件**（全部成立才切）：
   - 每種紀錄（一般收支、轉帳、投資、配股減資、分期、貸款、代墊、外幣）都有比對的情境測試與性質測試，parity_scope_property_test 涵蓋全部；
   - 連續兩個次版號，收到的診斷紀錄裡沒有「分錄比對」（`ErrorSteps.journalParity`）的不一致；
   - 先切一個讀起來最貴的地方（建議：資產負債與淨資產，`balance-net-worth`，正好也是 owners.yaml 裡最該收斂的一項），新舊兩路在同一份帳本測試裡數字相同後，再刪舊的 Service。
4. **期限。** 到 0.25.0（或 2027-03-31，先到者）還沒有任何畫面讀分錄，就重新評估：要嘛照上面的條件排進下一個次版號，要嘛把分錄收到功能開關後、正式版預設關閉並停掉開帳重放，不再讓使用者付成本。結論寫回這份 ADR 的狀態行。

## 後果

- 新增一種紀錄或改一種紀錄的算法時，同一個 PR 要改它的分錄規則（packages/ledger/postings）與比對；`journalRules` 加一，開帳時整本重放一次。
- 效能關卡（save_parity_gate_test、save_scale_gate_test）量的是含分錄的存檔；分錄拿掉時這些數字會變好，不是退步。
- 期限到之前，[帳本](../architecture/ledger.md#分錄已移除)的「畫面還沒有讀分錄」與 roadmap 都要照實寫；切換或收起來時改這份 ADR 的狀態行。

## 結論（2026-12-17，D174）

擁有者選 B（提案見 WP10-E）：期限前沒有任何畫面讀分錄，照第 4 點收到開關後、正式版關閉。

以下是當時的做法；開關與分錄的程式已在 2026-12-18 移除，見下一節。

- **正式版**：`app/lifecycle_services.dart` 的 `keepsJournalInApp`（`bool.fromEnvironment('KEEP_JOURNAL')`，預設 false）傳給 `SqlLedgerDataSource.keepsJournal`。關著時存檔不記分錄、不記 `journal_owed`、不做背景比對（`journalParity` 不會出現）、開帳不重放也不補記、不做整本比對；`JournalKeeper` 不建立，「分錄空間不足」的提示（`QuietStep.journalFull`）也不會出現。
- **舊分錄**：開帳後（不在開帳的路上）先在畫面 isolate 看一眼各分錄表有沒有資料（每表一列，任何大小都很快）；有，就在 worker（`EncryptedDatabase.letGoJournalApart`）用一個交易刪掉七個分錄表的內容、標記與比對紀錄，記下 `journal.dropped`，再 `VACUUM` 與 `wal_checkpoint(TRUNCATE)` 把空間還給手機，成功後拿掉記號。刪除失敗整個交易退回；`VACUUM` 失敗（手機空間不足）不改任何資料，記號留著，下次開帳再試；備份正在逐頁讀（`readPaged`）或帳本正在被複製（`frozen`）時先不壓縮。錯誤寫診斷紀錄「分錄清除」（`ErrorSteps.journalLetGo`）；讀到損毀頁照 [D102](../decisions.md#d102) 由紀錄重建帳本。資料表本身留著（每次打開都會照 D49 建好空表）。
- **重開**：建置時加 `--dart-define=KEEP_JOURNAL=true`。清掉後沒有標記，App 照 [D49](../decisions.md#d49) 在 worker 整本重放一次（`journal_let_go_test`）。
- **備份與降版**：備份本來就不含分錄，還原不受影響。降回 0.22.0 以前的版本：舊版打開時同樣建好空表、看到沒有標記就整本重放，不會讀錯。
- **仍在的開發成本**：分錄程式、測試、效能關卡與「改紀錄要同一個 PR 改分錄規則」都還在（量的是開關打開的路）；要不要拆，2027-03-31 決定。

## 移除（2026-12-18）

收起後一天就照選項 C 整個移除，不等 2027-03-31：正式版已不跑分錄，留著的程式只剩維護成本（改紀錄要同 PR 改分錄規則、約 7,100 行與它的測試和效能關卡）。

- **拆掉的**：
  - 套件與核心：packages/ledger/postings 整個套件；`packages/kernel` 的分錄核心（帳戶與數量、`BookReader` 與資產負債表、`valuers`、`sheetClaims`），只留模組的擴充點（`Contributions`、`OwnerId`、`ModuleHost`）；storage 的 journal_store.dart。
  - App：core/ledger/journal/、JournalKeeper、重放、比對、write_scope、records_before、journal_faults；開關 `keepsJournal`／`keepsJournalInApp`／`KEEP_JOURNAL`。
  - 只量分錄的效能關卡與門檻：journal_bench、journal_rebuild_gate、journal_writes_gate、save_parity_gate、save_scale_gate、parity_hold_gate，與模擬器基準的 journal_rebuild_* 與 reopen_compares。
- **留下的**：舊資料形狀的檢查（[D47](../decisions.md#d47)、D153）原本由分錄的對應順便算出，改成 App 的 `core/ledger/review/` 自己讀（`OldShapes`），每筆紀錄的形狀與先前相同；大帳本在 worker 上讀（`opening_apart.dart`，[D51](../decisions.md#d51)）。
- **舊分錄**：開帳後照舊清掉（`letGoJournal`），而且現在連表一起拿掉（`DROP TABLE`），開帳也不再建空表。測試用 `package:storage/old_journal.dart` 做出舊版留下的表與資料。
- **降版**：降回仍記分錄的版本時，它照 D49 建表並整本重放一次，不會讀錯。
