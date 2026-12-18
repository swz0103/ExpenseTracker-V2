# storage

> 加密的單一 SQLite 檔（SQLCipher）：App 的每一筆資料都是一列 JSON，依「架」（shelf）分開。

## 做什麼

- 打開時檢查函式庫是 SQLCipher（否則 `notEncrypted`）、金鑰正確（否則 `wrongKey`，訊息不含金鑰）、檔案不比程式新（否則 `newerSchema`）、同時只有一個連線（否則 `inUse`）。
- 一個檔案、WAL、`synchronous=FULL`（0.21.0 起）：存檔回來時資料已經寫進磁碟，App 當掉或存完瞬間斷電都不會少。
  - 模擬器實測（`apps/expense_tracker/integration_test/bench_test.dart` 的 `keep_one`，2026-11-21）：每存一筆 NORMAL 約 0.15 ms、FULL 約 0.45～1.1 ms；最慢的 5% NORMAL 約 1 ms、FULL 約 1.0～1.3 ms。
  - 都遠低於一格畫面的 16.7 ms，所以寫入留在畫面的執行緒上。
- `write` 是一個交易：全部寫入，或丟例外時全部不寫；每次寫入 `revision` 加一，備份用它判斷有沒有變動。
- 重新做出的帳本用 `RowWriter.continueRevision` 接著原本的 `revision` 算，不從 1 重來：
  - 重設金鑰再加一（同一本帳、新的金鑰，之前的備份都比它舊）；
  - 從紀錄重建則停在原值；
  - 還原的帳本先停在備份的 `revision`，再從它與被取代帳本已知的 `revision` 較大者加一。
- 一筆資料改內容時保留原本的順序（`seq`）。

**在背景 isolate 用同一個連線做事**（SQLite 編譯為 `THREADSAFE=1`，連線可以交給另一條執行緒；一次只有一個 worker，其他的丟 `StateError`，`idle` 在做完時完成）：

- `writeApart`：大批寫入（改商家名、合併分類、匯入、還原、重設金鑰）寫成一個交易，畫面不停頓。寫入期間 `revision` 回答開始前的值，其他讀寫丟 `StateError`，`close` 等它寫完。
- `writingApart`、`workApart`：在 worker 上做會寫入的工作（`ApartStore` 是 `RowStore`，讀寫與這裡相同）：寫記錄的規則與 `write` 相同，帳本 `freeze` 時拒絕、寫完通知 `written`（`writingApart` 一開始就拒絕並一定通知；`workApart` 在 worker 寫入時才拒絕，有寫才通知；只讀的 work 沒有寫入，所以不通知）。舊版帳本的升級步驟在大帳本時就在這裡跑成一個交易，任何一步丟出例外就整個回滾；開帳的分錄重放也在這裡。
- `readApart`：以一個讀取交易讀出全部資料、`revision`、帳本版本（`bookVersionKey`）與 layout（`StoreSnapshot`），再在那個 isolate 上接著做事，資料不回到畫面的執行緒。讀取期間這裡仍可讀、不可寫。
- `readPaged`：備份用的分頁讀取，每次一頁、讀的期間不鎖住資料庫，存檔照常寫入；讀到的仍是開始那一刻的帳本。做法見 [vault 的 README](../vault/README.md)。

**分錄的資料表**（`createJournalTables`）：

- **不升版面版本**（[D49](../../docs/decisions.md#d49)）：舊版 App 仍能開同一本帳；舊版寫了紀錄，`revision` 就和分錄的 `mark` 對不上，新版下次開帳整本重放。
- 在同一個檔案裡加上 `account`、`account_key`（帳戶的整數代號）、`intent_index`（整數代號、id、種類、日期、順序；內容仍在 `rows`，不重複）、`intent_stream`、`posting`、`month_sum`（與分錄在同一個交易內維護）。
- 分錄與每月合計以整數代號指帳戶與意圖（[D51](../../docs/decisions.md#d51)）；股數完全精確（[D87](../../docs/decisions.md#d87)），存成整數股與 10^-12 股兩欄、各自加總後再合起來。舊形狀的分錄表開檔時丟掉重建。
- 這些表都是**衍生**的：可以整批丟掉重建（`clear`，連 `mark` 一起清），備份不帶（備份只讀 `rows`），被隔離的紀錄沒有分錄。
- `journal` 是 kernel 的 `PostingStore`；它記下自己由哪一版規則、紀錄的哪一個 `revision` 算出（`mark`，存在 `meta`，不算一次變動）。

**整本重放**（`postApart`，[D51](../../docs/decisions.md#d51)）：

- 在 worker isolate 讀紀錄、交給 App 的工作記成分錄，再用一個交易寫入（`JournalFill`：先拆索引、多列 INSERT、索引最後重建、每月合計最後算一次、`mark` 最後寫）。
- 只在這個交易裡放寬 `synchronous`，`rows` 不受影響。
- 和其他 worker 共用同一個「一次只有一個」的守門；中途中斷就整個回滾，分錄維持原狀。

## 對外入口

| 入口 | 內容 |
| --- | --- |
| `storage.dart`：資料庫 | `EncryptedDatabase`（`open`、`write`、`writeApart`、`writingApart`、`workApart`、`readApart`、`readPaged`、`idle`、`busyApart`、`revision`、`schema`、`bookVersionKey`、`journal`、`postApart`）、`PagedSnapshot`、`StorageKey`、`StorageUnavailable` |
| `storage.dart`：讀寫列 | `RowStore`（`rows`、`row`、`meta`、`journal`、`writeWith`：`EncryptedDatabase` 與 `ApartStore` 都是）、`RowWriter`（`put`、`drop`、`setMeta`、`continueRevision`）、`RowChange`、`StoredRow`、`StoreSnapshot`；`rowsByShelf`：小帳本開帳時一頁一頁讀出全部列、依架分開，頁與頁之間讓畫面畫一次（頁大小由 App 給） |
| `storage.dart`：分錄 | `SqlPostingStore`、`JournalFill`、`KeptRow`、`PostedApart` |
| `files.dart` | 整個換掉的檔案：先寫在旁邊、寫進磁碟再改名蓋上，讀的人不會看到半個；改名後在 Android、Linux、macOS 也把資料夾寫進磁碟（`syncFolder`，經 libc 的 `fsync`，做不到就略過），斷電後不會回到舊檔；開機時清掉中斷留下的暫存檔（App 與 vault 共用，不碰資料庫） |
| `bin/crash_worker.dart` | 「寫到一半被強制結束」的測試用，CI 會先編譯它 |

## 不做什麼

- 不懂資料內容（JSON 由 App 解讀）；不懂分錄的意思（規則在 `packages/ledger/postings`）；不管金鑰（在 `vault`）。
