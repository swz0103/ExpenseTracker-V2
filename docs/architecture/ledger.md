# 帳本

> App 的帳本（`apps/expense_tracker/lib/src/core/ledger`）怎麼分層、一筆寫入與一次讀取怎麼走、怎麼打開、在記憶體裡多大，以及「最近刪除」怎麼計時。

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

| 層 | 是什麼 |
| --- | --- |
| `models/` | 不可變的資料型別；`models.dart` 一起轉出共用套件的 `Account`、`Entry`、`Budget`、`Holding` 等 |
| `repositories/` | 唯一擁有一種紀錄的狀態，對外只給 `*Reader` |
| `services/` | 只讀、跨 Repository 的計算（餘額、帳單、報表、搜尋、定期、檢查…），經 `QueryCache` 記住答案 |
| `review/` | 認出舊資料形狀、需要使用者檢視的紀錄 |
| `commands/` | 寫入；跨 Repository 的修改用 `UnitOfWork` 一次交出 |
| `cache/` | `Topic`（資料主題）、`TopicNotifier`、`QueryCache` |
| `persistence/` | `WriteQueue`、`SqlLedgerDataSource`、`MarketSync`、版本升級與 JSON 的編碼（`codec/`） |
| `ledger.dart` | 組合與通知 |

- 依賴只往下：models ← cache ← repositories ← services ← review ← commands ← persistence 與 `ledger.dart`。順序寫在 `test/support/layout.dart` 的 `ledgerLayers`，`layers_test` 照它檢查。
- 帳本留在 App 而不是另一個套件，因為 `Ledger` 是 `ChangeNotifier`，所有畫面靠它更新。它只能用 Flutter 的 `foundation`。

## 一筆寫入怎麼走

1. `entryCommands.add(e)` → `entries.add` → `holdings.replay`（股數不夠就還原並丟出）。
2. `CommandContext` 通知 `Topic.entries` 等主題，交出 `WriteBatch`。
3. `WriteQueue` 依序寫成資料庫的一個交易。

畫面先生效。寫入失敗時 `problem` 變成 `KeepFailed`，佇列清空後整本重讀，畫面回到實際存下的狀態。

## 一次讀取怎麼走

`balanceService.balance(id)` 先查 `QueryCache`。沒有時才計算，計算中讀過的 `Reader` 自動回報主題（`entries`、`accounts`），之後只有這些主題變動才重算：改預算不會讓餘額重算。

## 過往投資

開始記帳以前的股票交易也是 `Entry`，記在內建的帳戶 `pastInvestmentsId`（`Entry.isPast`）。這個帳戶不寫進帳本、不列出來，所以：

- 持股、成本、損益與總資產照一般交易算；餘額、收支、報表與紀錄頁都不會碰到它。月份索引把它另放在 `pastMonth`。
- 不記得日期的買進標 `EntryMark.undated`，股數就是現在的股數；日期放在這一檔最後一次分割之後，沒分割過就放在整本帳之前（`undatedDay`）。有這種買進的那一檔不算年化。
- 分割由 `domain` 的 `taiwanSplitsOf` 查表，App 在旁邊記一筆補上的股數（`splitsKept`）。打開帳本時重算一次（`LedgerPastTrades.catchUp`），表有更新就跟著補。
- 個股變更面額（`StockSplit.parChange`）只替新寫的過往投資補。帳本裡本來就有變更前的交易、又沒補過的，股數可能早就照新的寫了，所以不動它。
- 收盤價看得出分割、帳上卻沒有時（`unsaidSplit`），持股頁在走勢圖下面問，按了「補上分割」才寫。買進價接近那天收盤價的才問：已經照新股數寫的不會被問到。

## 直接成員

除了 Reader、Service 與 Commands，`Ledger` 自己的成員不超過 24 個，都屬於接線。新的先放進它所屬的 Reader、Service 或 Commands，真的屬於接線才加進這張表（`test/rules/ledger_members_test.dart` 逐一比對）。

| 角色 | 成員 |
| --- | --- |
| 帳本的生命週期 | `dispose`、`resetTo`、`checkDay`、`settled`、`keptAll`、`dataSource` |
| 變動通知與查詢快取 | `revision`、`revisionOf`、`watch`、`notifyListeners`、`remember` |
| 整個 App 共用的語彙 | `today`、`newId`、`account`、`category`、`holding`、`loanOf` |
| 各畫面共用、沒有 Repository 擁有的狀態 | `problem`、`amounts`、`billing`、`transferDrafts` |
| 要用到時鐘或待檢查索引的讀取 | `trashDaysLeft`、`recordsNeedingReview`、`prepareReview` |

## 打開一本帳

- 大帳本在背景 isolate 上讀（`opening_apart.dart`），一次一頁，解碼完就放掉原文；後半由第二個 worker 讀。畫面只等待。
- 打開的帳本整本放在記憶體。一般支出 96 B；10 萬筆的帳本，每千筆約 380 KB。少見的欄位（股票、退款、分期…）收在旁邊的 `_More`，有值才建立。由 `test/perf/heap_gate_test.dart` 守住。
- 一些開發版曾在紀錄旁另記一份分錄；打開這種帳本後在背景清掉（[storage 的 README](../../infrastructure/storage/README.md#舊版留下的分錄)），失敗不擋開帳，下次再試。

## 最近刪除的計時

刪除的紀錄在「最近刪除」留 30 天。手機時鐘可以被調快，所以不照時鐘算，而是照帳本裡一個只增不減的計時 `TrashClock`（`core/ledger/trash_clock.dart`，理由與證明寫在檔頭）。

- 打開帳本、回到 App、刪除時各看一次時間，加上自上次以來經過的量，一律不超過手機時鐘前進的量。
- 同一次開機內，加的是開機後經過的時間（`elapsedRealtime`，調時鐘不影響）。中間重開過機時，加重開機以來的時間，至少 1 天。讀不到開機次數時，App 的每次執行當作一次開機。
- 每筆刪除記下當時的計時，計時多過 30 天才清。購買會等它的退款也到期再一起清。

**保證**：任何一筆被清掉時，實際經過的時間 ≥ 30 天 − 1 天 × 其間的開機次數。代價是很少打開 App 又常重開機時，會留得比 30 天久很多：每週打開、每週重開機約 118 天。

還原的、從舊版升級的紀錄沒有這個計時的章，開帳時重新蓋章，從那時起留滿 30 天。由 `trash_clock_test.dart` 與 `trash_clock_oracle_test.dart`（亂數對手）檢查。
