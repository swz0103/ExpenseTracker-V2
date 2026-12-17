# 帳本

> App 的帳本（`apps/expense_tracker/lib/src/core/ledger`）怎麼分層、一筆寫入與一次讀取怎麼走、分錄怎麼跟著紀錄、整本帳在記憶體裡的樣子，以及「最近刪除」怎麼計時。總覽在 [architecture.md](../architecture.md)。

## 分層

```mermaid
flowchart LR
  page[頁面 / 表單] -- 讀 --> readers["*Reader"] & services["*Service"]
  page -- 寫 --> commands["*Commands"]
  services --> cache[QueryCache] --> readers
  commands --> repos["*Repository：唯一擁有狀態"]
  readers -.介面.-> repos
  commands --> ctx[CommandContext] --> queue[WriteQueue] --> ds[SqlLedgerDataSource] --> db[(EncryptedDatabase)]
  ctx -- Topic --> notify[TopicNotifier] --> page
```

| 層 | 是什麼 | 成員 |
| --- | --- | --- |
| `models/` | 不可變的資料型別，一型別一檔 | App 自己的 `Trashed`、`BrokerSettings`、`AutoFix`；`models.dart` 一起轉出共用套件的型別：`Account`、`Category`、`LoanTerms`（`ledger_accounts`），`Entry`、`Budget`、`Recurring`（`ledger_entries`），`Holding`（`domain`） |
| `repositories/` | 唯一擁有一種紀錄的狀態；對外只給 `*Reader` | entries accounts categories holdings budgets recurring trash marketData receipts drafts bookSettings（帳本自己的設定：券商手續費折扣與最低手續費，[D146](../decisions.md#d146)） |
| `services/` | 只讀、跨 Repository 的計算，經 `QueryCache` 記住答案 | balance statement report entryQuery recurring integrity · entryValidator；它們用的 runningBalance、datedWorth、monthTallies（每月的常用項目分組與標籤專案加總在 monthGroups）、交給預算模組的 ledgerBudgetSpending、記下讀了哪些主題的 trackedReaders |
| `journal/` | 分錄：紀錄對應成意圖（`BookMapping`，舊資料形狀 `OldShape`）、整本重放（`replayBook`）、與現行數字比對（`checkParity`）、需要使用者檢視的舊形狀紀錄（`recordsNeedingReview`，[D47](../decisions.md#d47)） | models、cache、repositories、services |
| `commands/` | 寫入；跨 Repository 的修改用 `UnitOfWork` 一次交出 | entry account category budget recurring holding attachment bookSettings trash |
| `cache/` | `Topic`（資料主題）、`TopicNotifier`、`QueryCache`（讀了哪些主題自動追蹤，主題變了才作廢） | — |
| `persistence/` | `WriteBatch`、`UnitOfWork`、`WriteQueue`、`SqlLedgerDataSource`（只負責讀寫；一次變更寫成哪些列在 `BatchRows`，以名稱指分類的紀錄在 `NamedByName`，還原前的檢查在 `restore_check.dart`，[ADR-0015](../adr/0015-persistence-what-leaves-the-app.md)）、`MarketSync`（抓收盤價與牌告、比對後寫進行情列）、紀錄版本與升級、JSON 的編碼（`codec/`）；`JournalKeeper` 讓分錄跟著紀錄 | commands 以外全部（組合帳本）；commands 只用其中只依賴 models 的 `WriteBatch` 與 `UnitOfWork` |
| `ledger.dart` | 只做組合與通知：`today` `newId` `watch(topics)` `settled` `problem` `amounts`；直接成員的清單在 [ADR-0008](../adr/0008-ledger-aggregates.md) | — |

- 依賴只往下：models ← cache ← repositories ← services ← journal ← commands ← persistence 與 `ledger.dart`。
- commands 只用 persistence 的 `WriteBatch`、`UnitOfWork`；不用 `part`。
- 各層的順序寫在 `test/support/layout.dart` 的 `ledgerLayers`，`layers_test` 照它檢查。

## 一筆寫入怎麼走

1. `entryCommands.add(e)` → `entries.add` → `holdings.replay`（股數不夠就還原並丟出）。
2. `CommandContext` 通知 `Topic.entries` 等主題，交出 `WriteBatch`。
3. `WriteQueue` 依序 `keep` 成資料庫的一個交易。

畫面先生效；寫入失敗時 `problem` 變成 `KeepFailed`，佇列清空後整本重讀，畫面回到實際存下的狀態。

## 一次讀取怎麼走

`balanceService.balance(id)` 先查 `QueryCache`；沒有時計算，計算中讀過的 `Reader` 自動回報主題（`entries`、`accounts`）。之後只有這些主題變動才重算：改預算不會讓餘額重算。

## 分錄跟著紀錄

紀錄仍是唯一真相，寫入仍走上面那條路。分錄是由紀錄算出、可整批重建的索引，存在同一個加密檔的衍生資料表（`posting`、`month_sum`…），不進備份。沒有畫面讀分錄。

**正式版不記分錄**（2026-12-17，[D174](../decisions.md#d174)，[ADR-0014](../adr/0014-journal-beside-records.md) 收起）：`app/lifecycle_services.dart` 的 `keepsJournalInApp`（預設 false）傳給 `SqlLedgerDataSource.keepsJournal`。關著時下面這一節都不跑：存檔不記分錄也不記 `journal_owed`、不比對、開帳不重放不補記、不整本比對，`JournalKeeper` 不建立。

- **舊帳本的分錄**：開帳回傳後才做，不在開帳的路上（`_letJournalGo`）。先在畫面 isolate 看一眼七個分錄表與 `journal.*` meta 有沒有東西（`EncryptedDatabase.holdsJournal`，每表一列）；有就在 worker 上清掉（`letGoJournalApart` → `letGoJournal`）：一個交易刪掉各表內容、標記與比對紀錄並記下 `journal.dropped`，再 `VACUUM` 與 `wal_checkpoint(TRUNCATE)` 把空間還給手機，成功才拿掉記號。
- 失敗不擋開帳也不動紀錄：交易整個退回；`VACUUM` 失敗（手機空間不足）不改資料、記號留著，下次開帳再試；有備份正在逐頁讀、或帳本正被複製時先不壓縮。錯誤寫診斷紀錄「分錄清除」；讀到損毀頁照 [D102](../decisions.md#d102) 由紀錄重建帳本。重複執行找不到事做（冪等）。清理進行中存檔會等它做完（同一條連線一次一個 worker），只發生在升級後第一次開帳。
- 資料表本身留著：每次打開都會照 [D49](../decisions.md#d49) 建好空表，舊版 App 也一樣。
- **重開**：`--dart-define=KEEP_JOURNAL=true`。清掉後沒有標記，開帳照 D49 在 worker 整本重放一次；降回舊版 App 也是同一條路。測試照舊用 `keepsJournal: true` 跑下面整節（`journal_let_go_test`）。

以下是開關打開時（測試、或 `KEEP_JOURNAL=true` 的建置）的行為；為什麼留著程式、何時決定拆，見 [ADR-0014](../adr/0014-journal-beside-records.md)。

**開帳時**：

- 分錄若不是由這一版規則、這一個 `revision` 算出（例如舊版 App 寫過紀錄，[D49](../decisions.md#d49)），就在 worker isolate 上整本重放，與讀帳同一趟（`book_opening.dart`、`journal_rebuild.dart`、`EncryptedDatabase.workApart`，[D51](../decisions.md#d51)）。畫面所在的 isolate 只等待。
- 讀帳時紀錄每次讀一頁、解碼完就放掉原文（`ApartStore.pagedOn`）；帳戶、分類等少量的架整架讀；大帳本的後半由第二個 worker 經同一條連線自己分頁讀。
- 只差在儲存之後、分錄更新之前 App 被關掉的那幾筆時，開帳只補記那幾筆，不整本重放。條件：每次寫入在同一個交易裡把動到的紀錄記進 `journal_owed`（`oweJournal`）；從標記到現在每個 `revision` 都有記、只動到紀錄（帳戶與分類沒變）、不超過 `catchUpMost` 筆。
- 補記失敗時改整本重放一次；標記比 `revision` 新時不採信。開帳清掉到期的最近刪除也記一筆「不動分錄」。
- 分類帳戶以分類代號為準（[D88](../decisions.md#d88)），股數與 App 同精度（[D87](../decisions.md#d87)）。

**每次儲存後**：`JournalKeeper` 把變動的紀錄記成分錄，再在背景比對畫面上的數字（餘額、每月收支與分類、持股、卡費、各幣別為零）。不同就寫進診斷紀錄，只寫哪種數字，不寫金額。

- 只比對這次動到的（`scopeOfWrite`）：動到的帳戶從最早那天起的每日餘額、動到的月份與股票，含紀錄改前所在的帳戶、日子與股票（股息、已實現損益的股票代號，與 `RecordsBefore` 記得的舊股票）。
- 帳戶從那天起兩邊都沒有變動時仍比那一天；超過 `scopeReadsUpTo` 筆已記過的紀錄時比對整本；各幣別為零照比。所以比對的量不隨帳本變大。
- 比對在畫面的 isolate 上分段跑，每段不超過 `workSlice`；冷的帳戶餘額也分段算（`BalanceService.prepareRunning`）。

**開帳後的整本比對**：

- 上一次整本比對一致時，把四個鍵記在分錄的 meta（`JournalCompared`、`PostingStore.checked`，`journal.checked.*`）：同一個 `revision`、同一版分錄規則 `journalRules`、同一個 App build `APP_BUILD`、同一天。四個鍵一次 `SELECT` 讀出。
- 下次開帳四項都相同就不再比。這不是抽樣：沒有改動就沒有新證據。分錄標記一動就清掉；手動或測試建置的 build 0 每次都比。
- 行情不在鍵裡，理由見 ADR-0014 第 2 點。

**空間不足**：手機空間不足讓分錄重放失敗時（`JournalFaults`），這次執行不再重放、之後的變動也不記，分錄的標記不動，下次打開 App 再整本重放；同時用背景失敗的提示（`QuietStep.journalFull`）請使用者清出空間。

## 帳本在記憶體裡

打開的帳本整本放在記憶體（[D171](../decisions.md#d171)）。

- 每筆 `Entry` 只把多數紀錄都有的欄位（日期、類型、金額、帳戶、分類、備註、轉入帳戶、商家、標籤）放在自己身上，其餘十八個（股票、手續費、退款、分期、群組、標記…）收在旁邊一個 `_More`，只有其中一個有值才建立。
- 欄位照舊由 getter 讀，金額、JSON、比較方式都不變（`entry_layout_test.dart` 以改版前的答案逐批比對）。
- 量測：一般支出從 240 B 降到 96 B；10 萬筆帳本開好後（分錄、搜尋字都算好）GC 後的 heap 從每千筆 516 KB 降到 377 KB（30 萬筆 506 → 367 KB）。
- 由 `test/perf/heap_gate_test.dart` 守住：用 VM service 讀 GC 後的 heap，結果穩定。RSS 同一本帳兩次能差數百 MB，只列為參考，見 `test/perf/thresholds.md`「What an open book keeps」。

## 最近刪除的計時

刪除的紀錄在「最近刪除」留 30 天。手機時鐘可以被調快，所以 30 天不照手機時鐘算，而是照一個只增不減的計時：`TrashClock`（`core/ledger/trash_clock.dart`）。

**計時記什麼**：帳本 meta 記「計入時間」和上次觀察（`trash_clock_kept.dart` 的 `trashClockKeys`）：

- 手機時鐘、開機名字、開機後經過時間，以及這兩者是不是手機自己給的（`told`）。
- `told` 編進開機名字那個鍵：手機給的存成 `-1 - 名字`，同一次寫入。降版後再升版也不會讀到別的版本留下的鍵而多算；舊鍵一律寫 0。

**開機名字與經過時間**由 `TrashUptime.phone`（一個 `PhoneUptime`）讀：

- `main.dart` 接上 `core/platform` 的 `AppUptime`（`refresh` 是 `read`、`now` 是 `told`）：Android 的 `BOOT_COUNT` 當名字、`SystemClock.elapsedRealtime` 當經過時間，開帳與回到 App 時重讀，中間用 `Stopwatch` 補，只會少算。
- 讀不到時以這次 App 執行當作一次開機，`told` 為否。
- 沒接上時（只有測試）是 `PhoneUptime.still`：經過時間不動，什麼都不清。

**什麼時候加多少**：打開帳本、回到 App（`Ledger.checkDay`）、刪除時各觀察一次並加上 `credit`，一律不超過手機時鐘前進的量（時鐘倒退加 0）：

- 同一次開機、經過時間沒有倒退：加經過時間前進的量。
- 兩次都是手機給的（`told`）但不是同一次開機：經過時間倒退表示上次觀察之後重開過機，至少過了現在的經過時間；經過時間前進（換了名字，或只是 `BOOT_COUNT` 被改）至少過了前進的量。取這個量與 `startAllowance`（1 天）較大的。
- 其他情況（App 執行代替開機、沒有上次觀察）：最多 1 天。
- 刪除時的觀察不另外寫一次計時，由同一筆寫入的 `keepWith` 寫。
- 手機的經過時間在同一次開機內不會倒退，帳本只在畫面所在的 isolate 觀察，所以「倒退＝重開過機」成立；App 執行與手機的觀察即使數字相同也不算同一次開機。

**什麼時候清**：

- 每筆刪除記 `Trashed.since =（計時名稱, 當時的計入時間）`，計入時間超過 30 天才清（`TrashClock.goneAt`，開帳時在 worker 上判斷）。
- 購買會等最近刪除裡它的退款也到期再一起清（`dueOfTrash`，開帳與回到 App 同一條規則，[D141](../decisions.md#d141)）。

**不變式**：任何一筆被清掉時，實際經過的時間 ≥ 30 天 − 1 天 ×（其間的開機次數；讀不到經過時間時是 App 冷啟動次數）。理由：

- 每次加的時間不超過實際經過，或 1 天（只在可能重開機的那一步）。
- 刪除項只和蓋章當時或更新的計時寫在同一個交易（`SqlLedgerDataSource.keep`、`_writeApart` 先寫計時）。
- 帳本開著時只有一個計時（重讀沿用 `going`），每次寫入的都是當下的計時，所以存下來的計時一定是蓋章那一刻的後代。

**換了計時的項目**：

- 計時名稱是隨機數，備份不帶 meta。還原的、從舊版升級的、別的計時蓋章或沒有蓋章的項目，計時不會清它們；開帳時（`decodeBook` 的 `_StampAnew`）改蓋這個計時當下的章並寫回，從那時起留滿 30 天。
- 救回與重設金鑰沿用計時（`trashClockKeys`）。
- 刪除紀錄的備註（`gone` 架，給之後的同步用）也記下當時的計時（`clock`、`counted`），照計時滿 30 天才丟（`noteGoneAt`），不看手機時鐘。沒有記或別的計時的（例如舊版寫的 `{at}`），開帳時補上這個計時當下的值並寫回，所以不會在計時已過 30 天的帳本一打開就全丟。

**誠實使用時多久清**（模擬的中位數）：每週打開、每週重開機約 118 天；每月打開、每月重開機約 95 天；每次打開之間都重開機時約「打開間隔 × 30」天。

**測試**：`trash_clock_test.dart`、`trash_clock_oracle_test.dart`（亂數對手與誠實使用的 oracle，`test/support/trash_world.dart`）、`trash_clock_regression_test.dart`、`trash_review_139_test.dart` 與 `trash_review_142_test.dart`。
