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
- `writingApart`、`workApart`：在 worker 上做會寫入的工作（`ApartStore` 是 `RowStore`，讀寫與這裡相同）：寫記錄的規則與 `write` 相同，帳本 `freeze` 時拒絕、寫完通知 `written`（`writingApart` 一開始就拒絕並一定通知；`workApart` 在 worker 寫入時才拒絕，有寫才通知；只讀的 work 沒有寫入，所以不通知）。舊版帳本的升級步驟在大帳本時就在這裡跑成一個交易，任何一步丟出例外就整個回滾；大帳本的開帳與清掉舊版分錄也在這裡。
- `readApart`：以一個讀取交易讀出全部資料、`revision`、帳本版本（`bookVersionKey`）與 layout（`StoreSnapshot`），再在那個 isolate 上接著做事，資料不回到畫面的執行緒。讀取期間這裡仍可讀、不可寫。
- `readPaged`：備份用的分頁讀取，每次一頁、讀的期間不鎖住資料庫，存檔照常寫入；讀到的仍是開始那一刻的帳本。做法見 [vault 的 README](../vault/README.md)。

**舊版留下的分錄**（`journal_let_go.dart`）：

- App 曾在同一個檔案裡記一份由紀錄算出的分錄（`account`、`account_key`、`intent_index`、`intent_stream`、`posting`、`month_sum`、`journal_owed` 七個表與 `journal.*` meta，[ADR-0014](../../docs/adr/0014-journal-beside-records.md)）。分錄已整個移除，打開帳本不再建這些表。
- `holdsJournal`：看一眼還有沒有這些表或 meta（每表一列，任何大小都很快）。
- `letGoJournalApart`（在 worker 上的 `letGoJournal`）：有內容時一個交易刪掉各表內容與 `journal.*` meta，記下 `journal.dropped`；沒有逐頁讀取、帳本也沒凍結時，再用一個交易拿掉各表（`DROP TABLE`），`VACUUM` 與 `wal_checkpoint(TRUNCATE)` 把空間還給手機，成功才拿掉記號；否則記號留著，下次再試。回傳 `JournalLetGo`（`cleared`、`compacted`）。冪等。
- 測試用 `package:storage/old_journal.dart` 的 `keepOldJournal` 做出舊版留下的表與資料；它不從 `storage.dart` 匯出。

## 對外入口

| 入口 | 內容 |
| --- | --- |
| `storage.dart`：資料庫 | `EncryptedDatabase`（`open`、`write`、`writeApart`、`writingApart`、`workApart`、`readApart`、`readPaged`、`idle`、`busyApart`、`revision`、`schema`、`bookVersionKey`、`holdsJournal`、`letGoJournalApart`）、`PagedSnapshot`、`StorageKey`、`StorageUnavailable` |
| `storage.dart`：讀寫列 | `RowStore`（`rows`、`row`、`meta`、`writeWith`：`EncryptedDatabase` 與 `ApartStore` 都是）、`RowWriter`（`put`、`drop`、`setMeta`、`continueRevision`）、`RowChange`、`StoredRow`、`StoreSnapshot`；`rowsByShelf`：小帳本開帳時一頁一頁讀出全部列、依架分開，頁與頁之間讓畫面畫一次（頁大小由 App 給） |
| `storage.dart`：舊版分錄 | `JournalLetGo`、`journalDroppedKey` |
| `old_journal.dart`（只給測試） | `keepOldJournal`：做出舊版留下的分錄表與資料 |
| `files.dart` | 整個換掉的檔案：先寫在旁邊、寫進磁碟再改名蓋上，讀的人不會看到半個；改名後在 Android、Linux、macOS 也把資料夾寫進磁碟（`syncFolder`，經 libc 的 `fsync`，做不到就略過），斷電後不會回到舊檔；開機時清掉中斷留下的暫存檔（App 與 vault 共用，不碰資料庫） |
| `bin/crash_worker.dart` | 「寫到一半被強制結束」的測試用，CI 會先編譯它 |

## 不做什麼

- 不懂資料內容（JSON 由 App 解讀）；不管金鑰（在 `vault`）。
