# ADR-0015：帳本的資料層（persistence）哪些搬出 App、何時搬

- 狀態：採用（2026-12-16，ARC-03；第一步已做；第三步以刪除了結：2026-12-18 分錄整組移除，見 [ADR-0014](0014-journal-beside-records.md)）
- 相關：ADR-0003（分層規則）、ADR-0012（帳本留在 App）、ADR-0014（分錄的期限）；現況在 [帳本](../architecture/ledger.md#分層)

## 背景

第四版審查 ARC-03 指出 App 本體仍占全部 `lib` 的六成，資料層最大的檔 `sql_ledger_data_source.dart` 同時負責讀寫、升級與抓行情。抓行情已在審查後搬到 `market_sync.dart`；剩下的問題是：`core/ledger/persistence` 裡哪些該搬到 `infrastructure/`（或新套件），哪些留在 App，以及那個 1,043 行、靠例外清單才過 600 行上限的檔怎麼拆。

ADR-0012 決定 `Ledger`（`ChangeNotifier`、所有畫面的狀態）留在 App；它的重新評估條件（帳本相關測試超過 60 秒）2026-12-16 量到 148 秒，但要在沒有負載的機器上重量才算數。本篇只決定資料層，不取代 ADR-0012 對 `Ledger` 本身的決定。

## 量測（2026-12-16，cfbe90d）

`core/ledger/persistence` 當天是 31 個檔、7,456 行（含 `codec/` 7 個檔 1,594 行；數字是當天的，之後不再更新）。用的判準和既有原則一樣（ADR-0001 的分層、ADR-0003 的依賴只往下、`infrastructure/storage/README.md` 的「不懂資料內容」）：

1. 依賴方向：infrastructure 不能依賴 App。檔案用到 App 的哪些東西，就是搬出去前要先解開的。
2. 有沒有用到 Flutter：infrastructure 是純 Dart。
3. 是不是只是儲存細節：storage 不懂 JSON 的內容。知道紀錄長什麼樣子的程式，就算搬出去，也不屬於 storage。

| 檔（或一組） | 用到的 App 部分 | Flutter | 性質 | 決定 |
| --- | --- | --- | --- | --- |
| 開帳的分頁讀（原 `SqlLedgerDataSource._shelves`） | 無 | 無 | 儲存細節：一次讀一頁、頁與頁之間讓出事件迴圈 | **本輪搬**到 `infrastructure/storage`（`rowsByShelf`） |
| `sql_ledger_data_source.dart` | `Ledger`、`LedgerDataSource`、`ErrorLog`、`PerformanceMonitor`、`ModuleRegistry` | 無 | 組出 `Ledger` 的地方 | **留**；本輪拆檔（見下） |
| 帳本格式：`record_version`、`codec/*`、`book_migrations`、`book_apart`、`old_shapes_step`、`book_opening`、`market_rows`、`quarantine`、`upgrade_backup`、`write_batch`、`unit_of_work`，與本輪拆出的 `batch_rows`、`category_names`、`restore_check`、`opening_apart` | App 自己的模型 `Trashed`、`BrokerSettings`、`AutoFix`；`ErrorLog.instance`／`ErrorSteps`；`AppFault`；`book_opening` 另用 `trash_clock`、`holding_repository`；`old_shapes_step` 另用 `journal/` 與 `market_data_repository` | 無 | 知道紀錄 JSON 的形狀與升級：不是儲存細節 | **留**，將來整組搬到新套件（第二步） |
| 「最近刪除」的計時：`trash_clock_kept.dart` | `TrashClock`、`WriteBatch`、`TrashExpiry`、`ErrorLog` | `visibleForTesting` | 保留期限的規則（COR-03）與它存在 meta 的方式 | **留**，和帳本格式同一步搬 |
| 分錄守護：`journal_keeper`、`journal_rebuild`、`journal_faults`、`journal_compared`、`records_before`、`write_scope` | `Ledger`、`journal/`、`AppFault`、`ErrorLog`；`journal_compared` 只用 kernel | 無 | 分錄跟著紀錄 | 已刪除（2026-12-18）：ADR-0014 收起後（[D174](../decisions.md#d174)）提早照選項 C 整組移除；`opening_apart.dart` 留下大帳本在 worker 上讀的部分，`journal_let_go` 留在 storage |
| 行情：`market_sync`、`rate_board_note` | 模型、`ErrorLog` | `mapEquals` | 抓、比對、寫進行情列 | **留**；`owners.yaml` 的 `market-refresh` 已定目標在 App 的 `features/investments/model/` |
| `write_queue`、`ledger_data_source`、`damage_report` | `Ledger`、`ValueNotifier`、App 的錯誤處理 | `ValueNotifier` | 畫面與資料層之間的佇列與通知 | **留**（ADR-0012） |

結論：除了分頁讀，沒有一個檔能「只換 import」搬出去。擋住的東西集中在三樣：

- App 自己的三個模型（共 239 行）；
- 全域的 `ErrorLog.instance`；
- `AppFault` 這個標記介面。

## 決策

1. **本輪（2026-12-16）只搬依賴最單純的，並拆檔。**
   - 開帳的分頁讀搬進 storage，成為 `rowsByShelf(store, page:)`；頁大小仍由 App 傳入（`readPage`），storage 不另留一個。
   - `sql_ledger_data_source.dart` 依「做什麼」拆成五個檔，從 1,043 行降到 600 行以下，並從 `layers_test` 的例外清單移除：
     - `batch_rows.dart`：一次變更寫成哪些列；
     - `category_names.dart`：哪些紀錄以名稱指分類；
     - `restore_check.dart`：備份的列在還原前怎麼檢查；
     - `opening_apart.dart`：大帳本在 worker 上讀；
     - 原檔：組出帳本、寫入交易、等 worker 讓出資料庫。
   - 對外介面全部不變：`SqlLedgerDataSource.check`、`checkRestored`、`shelvesRead`、`keepsJournal`、建構子參數都照舊，只是轉呼叫新檔。
2. **帳本格式整組搬到一個新套件，不放進 storage。** storage 的界線是「不懂資料內容」；帳本格式懂，硬塞進去會讓 storage 依賴 `ledger_entries`、`ledger_accounts`。新套件依賴 storage 與 `packages/ledger/*`，App 依賴它。名稱與位置（`infrastructure/` 下）在第二步開始時定。
3. **分錄守護等 ADR-0014。** 分錄若在期限內被畫面採用，journal_compared.dart（只用 kernel 的 `PostingStore`）搬到 `packages/kernel`，其餘依賴 `Ledger` 的留在 App。分錄若收到功能開關後，這組不搬，正式版關掉後再看要不要刪。在那之前搬，可能是白搬。
4. **行情不搬進 `infrastructure/market`。** market 只管「來源怎麼讀」，不碰資料庫；把 `MarketSync` 放進去會讓 market 依賴 storage。照 `owners.yaml` 的計畫留在 App。

## 何時、怎麼搬（後續步驟）

| 步驟 | 何時 | 怎麼做 |
| --- | --- | --- |
| 二、帳本格式成套件 | 符合任一項：帳本格式要給 App 以外的程式用（例如電腦版匯入工具），或 ADR-0012 在無負載機器重量後決定搬出帳本 | 先解開三個依賴，再整組搬（見下方） |
| 三、分錄守護 | 已刪除（2026-12-18）：ADR-0014 收起（D174）後提早照選項 C 整組移除，沒有搬 | 照上方決策第 3 點 |
| 不排 | — | `sql_ledger_data_source.dart`、`write_queue`、`ledger_data_source`、`damage_report` 留在 App，跟著 `Ledger`（ADR-0012） |

第二步的做法：先在 App 內解開三個依賴，每項一個 PR、行為不變；三項都完成後才用 `git mv` 整組搬，測試跟著搬，改成 `dart test`。

- (a) `Trashed`、`BrokerSettings`、`AutoFix` 與 `TrashClock` 搬進 `packages/ledger/entries`／`accounts`。
- (b) 資料層的錯誤紀錄改成建構時注入，和 infrastructure 現有的 `failed` 回呼同一種做法；App 在組合時接上 `ErrorLog`。
- (c) `RowSetAside` 等改實作套件自己的標記，App 判斷 `AppFault` 時一併認它。

搬檔時：App 內用 `apps/expense_tracker/tool/move.py`（會改好 import）；搬出 App 的 import 要改寫成 `package:`，在同一個 commit 裡改完。架構規則的基線只降不升。

## 後果

- 資料層最大的檔回到 600 行以下，例外清單少一項。拆出的四個檔只在 persistence 內使用。它們的成員雖然公開，但 `ledger.dart` 不匯出，規則 A3 也不准功能層 import persistence。
- App 的總行數這一輪沒有變少：拆檔多了類別與註解，約 +190 行，分頁讀約 −16 行移到 storage。真正變少要等第二步。
- storage 多一個公開函式 `rowsByShelf`，有自己的測試（`infrastructure/storage/test/shelves_read_test.dart`）。
