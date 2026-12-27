# 帳本

> App 的帳本（`apps/expense_tracker/lib/src/core/ledger`）怎麼分層、一筆寫入與一次讀取怎麼走、舊形狀紀錄的檢查與舊版分錄的清除、整本帳在記憶體裡的樣子，以及「最近刪除」怎麼計時。總覽在 [architecture.md](../architecture.md)。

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
| `repositories/` | 唯一擁有一種紀錄的狀態；對外只給 `*Reader` | entries accounts categories holdings budgets recurring goals captures（讀到、等著入帳的刷卡）trash marketData receipts drafts bookSettings（帳本自己的設定：券商手續費折扣與最低手續費） |
| `services/` | 只讀、跨 Repository 的計算，經 `QueryCache` 記住答案 | balance statement report entryQuery search（搜尋）name（商家與標籤用在哪、清掉前會動到幾筆）recurring integrity · entryValidator；它們用的 runningBalance、datedWorth、worthTrend（淨資產走勢）、monthTallies（每月的常用項目分組與標籤專案加總在 monthGroups）、交給預算模組的 ledgerBudgetSpending、記下讀了哪些主題的 trackedReaders |
| `review/` | 舊資料形狀：每筆紀錄是哪些舊形狀（`OldShapes`、`OldShape`）、需要使用者檢視的舊形狀紀錄（`recordsNeedingReview`、逐筆維護的 `ReviewIndex`） | models、repositories |
| `commands/` | 寫入；跨 Repository 的修改用 `UnitOfWork` 一次交出 | entry account category budget recurring holding goal capture（聽到、入帳、略過）attachment bookSettings trash |
| `cache/` | `Topic`（資料主題）、`TopicNotifier`、`QueryCache`（讀了哪些主題自動追蹤，主題變了才作廢） | — |
| `persistence/` | `WriteBatch`、`UnitOfWork`、`WriteQueue`、`SqlLedgerDataSource`（只負責讀寫；一次變更寫成哪些列在 `BatchRows`，以名稱指分類的紀錄在 `NamedByName`，還原前的檢查在 `restore_check.dart`）、`MarketSync`（抓收盤價與牌告、比對後寫進行情列）、紀錄版本與升級、JSON 的編碼（`codec/`）；開帳後清掉舊版留下的分錄（`_letJournalGo`） | commands 以外全部（組合帳本）；commands 只用其中只依賴 models 的 `WriteBatch` 與 `UnitOfWork` |
| `ledger.dart` | 只做組合與通知：`today` `newId` `watch(topics)` `settled` `problem` `amounts`；直接成員見下方「直接成員」 | — |

- 依賴只往下：models ← cache ← repositories ← services ← review ← commands ← persistence 與 `ledger.dart`。
- commands 只用 persistence 的 `WriteBatch`、`UnitOfWork`；不用 `part`。
- 各層的順序寫在 `test/support/layout.dart` 的 `ledgerLayers`，`layers_test` 照它檢查。

## 一筆寫入怎麼走

1. `entryCommands.add(e)` → `entries.add` → `holdings.replay`（股數不夠就還原並丟出）。
2. `CommandContext` 通知 `Topic.entries` 等主題，交出 `WriteBatch`。
3. `WriteQueue` 依序 `keep` 成資料庫的一個交易。

畫面先生效；寫入失敗時 `problem` 變成 `KeepFailed`，佇列清空後整本重讀，畫面回到實際存下的狀態。

## 一次讀取怎麼走

`balanceService.balance(id)` 先查 `QueryCache`；沒有時計算，計算中讀過的 `Reader` 自動回報主題（`entries`、`accounts`）。之後只有這些主題變動才重算：改預算不會讓餘額重算。

## 直接成員

除了 Reader、Service 與 Commands，`Ledger` 自己的成員不超過 25 個，都屬於接線；新的一個放進它所屬的 Reader、Service 或 Commands，真的屬於接線才加進這張表（`test/rules/ledger_members_test.dart` 逐一比對）。

| 角色 | 成員 |
| --- | --- |
| 帳本的生命週期 | `dispose`、`resetTo`、`checkDay`、`settled`、`keptAll`、`dataSource` |
| 變動通知與查詢快取 | `revision`、`revisionOf`、`watch`、`notifyListeners`、`remember` |
| 整個 App 共用的語彙 | `today`、`newId`、`account`、`category`、`holding`、`loanOf` |
| 各畫面共用、沒有 Repository 擁有的狀態 | `problem`、`amounts`、`billing`、`transferDrafts` |
| 要用到時鐘或待檢查索引的讀取 | `trashDaysLeft`、`recordsNeedingReview`、`recordsMovedAside`、`prepareReview` |

## 為什麼帳本留在 App

`Ledger` 是 `ChangeNotifier`，所有畫面都靠它更新；移成純 Dart 套件要另寫一套通知介面，換來的只有單跑一個測試檔時快一點。邊界改由 `layers_test` 守住：帳本只能用 Flutter 的 `foundation`。帳本要給 App 以外的程式用，或開始需要別的 Flutter 程式庫時，再重新評估。

## 舊版留下的分錄

0.22.0 以前的版本在紀錄旁記一份由紀錄算出的分錄（`posting`、`month_sum`…）。現在紀錄是唯一的一份；打開這種帳本時，開帳回傳後才清掉它（`_letJournalGo`），不在開帳的路上。

- 先在畫面 isolate 看一眼有沒有分錄表或 `journal.*` meta（`EncryptedDatabase.holdsJournal`）；有就在 worker 上清掉（`letGoJournalApart` → `letGoJournal`）。
- 表裡有東西時，一個交易刪掉各表內容與 `journal.*` meta 並記下 `journal.dropped`；接著另一個交易 `DROP` 掉各表，再 `VACUUM` 與 `wal_checkpoint(TRUNCATE)` 把空間還給手機，成功才拿掉記號。
- 失敗不擋開帳也不動紀錄：交易整個退回；`VACUUM` 失敗（手機空間不足）記號留著，下次開帳再試；有備份正在逐頁讀、或帳本正被複製時先只刪內容。錯誤寫診斷紀錄「分錄清除」；讀到損毀頁由紀錄重建帳本。
- 清理進行中存檔會等它做完（同一條連線一次一個 worker），只發生在升級後第一次開帳。
- 測試：`infrastructure/storage/test/journal_let_go_test.dart`、App 的 `test/scenarios/ledger/journal/journal_let_go_test.dart`。
- 降回仍記分錄的舊版 App：它在開帳時建表並整本重放一次。

## 開帳時怎麼讀

大帳本在 worker isolate 上讀（`opening_apart.dart`、`EncryptedDatabase.workApart`），畫面所在的 isolate 只等待；紀錄每次讀一頁、解碼完就放掉原文（`ApartStore.pagedOn`）；帳戶、分類等少量的架整架讀；大帳本的後半由第二個 worker 經同一條連線自己分頁讀。

## 帳本在記憶體裡

打開的帳本整本放在記憶體。

- 每筆 `Entry` 只把多數紀錄都有的欄位（日期、類型、金額、帳戶、分類、備註、轉入帳戶、商家、標籤）放在自己身上，其餘十八個（股票、手續費、退款、分期、群組、標記…）收在旁邊一個 `_More`，只有其中一個有值才建立。
- 欄位照舊由 getter 讀，金額、JSON、比較方式都不變（`entry_layout_test.dart`）。
- 一般支出 96 B；10 萬筆帳本開好後，GC 後的 heap 每千筆約 380 KB。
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
- 購買會等最近刪除裡它的退款也到期再一起清（`dueOfTrash`，開帳與回到 App 同一條規則）。

**不變式**：任何一筆被清掉時，實際經過的時間 ≥ 30 天 − 1 天 ×（其間的開機次數；讀不到經過時間時是 App 冷啟動次數）。理由：

- 每次加的時間不超過實際經過，或 1 天（只在可能重開機的那一步）。
- 刪除項只和蓋章當時或更新的計時寫在同一個交易（`SqlLedgerDataSource.keep`、`_writeApart` 先寫計時）。
- 帳本開著時只有一個計時（重讀沿用 `going`），每次寫入的都是當下的計時，所以存下來的計時一定是蓋章那一刻的後代。

**換了計時的項目**：

- 計時名稱是隨機數，備份不帶 meta。還原的、從舊版升級的、別的計時蓋章或沒有蓋章的項目，計時不會清它們；開帳時（`decodeBook` 的 `StampAnew`）改蓋這個計時當下的章並寫回，從那時起留滿 30 天。
- 救回與重設金鑰沿用計時（`trashClockKeys`）。
- 刪除紀錄的備註（`gone` 架，給之後的同步用）也記下當時的計時（`clock`、`counted`），照計時滿 30 天才丟（`noteGoneAt`），不看手機時鐘。沒有記或別的計時的（例如舊版寫的 `{at}`），開帳時補上這個計時當下的值並寫回，所以不會在計時已過 30 天的帳本一打開就全丟。

**誠實使用時多久清**（模擬的中位數）：每週打開、每週重開機約 118 天；每月打開、每月重開機約 95 天；每次打開之間都重開機時約「打開間隔 × 30」天。

**測試**：`trash_clock_test.dart`、`trash_clock_oracle_test.dart`（亂數對手與誠實使用的 oracle，`test/support/trash_world.dart`）、`trash_clock_regression_test.dart`、`trash_waits_for_refund_test.dart` 與 `trash_notes_test.dart`。
