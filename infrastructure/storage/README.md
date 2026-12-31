# storage

> 加密的單一 SQLite 檔（SQLCipher）：App 的每一筆資料是一列 JSON，依「架」（shelf）分開。這裡不懂資料的內容，也不管金鑰（在 [vault](../vault/README.md)）。

## 打開與寫入

- 打開時檢查四件事，不符就丟 `StorageUnavailable`：函式庫是 SQLCipher（`notEncrypted`）、金鑰正確（`wrongKey`，訊息不含金鑰）、檔案不比程式新（`newerSchema`）、同時只有一個連線（`inUse`）。
- WAL 加 `synchronous=FULL`：存檔回來時資料已經寫進磁碟，存完瞬間斷電也不會少。在模擬器上每存一筆約 0.45～1.1 ms，遠低於一格畫面的 16.7 ms，所以寫入留在畫面的執行緒。
- `write` 是一個交易：全部寫入，或丟例外時全部不寫。資料改內容時保留原本的順序（`seq`）。
- 每次寫入 `revision` 加一，備份用它判斷新舊。重新做出的帳本用 `RowWriter.continueRevision` 接著算：重設金鑰再加一；從紀錄重建停在原值；還原取備份與被取代帳本較大的那個再加一。

## 在背景做事

SQLite 編譯為 `THREADSAFE=1`，連線可以交給背景 isolate。一次只有一個 worker，其他的丟 `StateError`；`idle` 在做完時完成。

| 入口 | 做什麼 | 這時主執行緒 |
| --- | --- | --- |
| `writeApart` | 大批寫入（改商家名、匯入、還原、重設金鑰），一個交易 | 不能讀寫；`revision` 回答開始前的值 |
| `writingApart`、`workApart` | 在 worker 上做會寫入的工作：升級舊帳本、打開大帳本、清掉舊版留下的表 | 同上；`workApart` 只讀時不通知變動 |
| `readApart` | 以一個讀取交易讀出全部資料，在那個 isolate 上接著做事 | 可讀、不可寫 |
| `readPaged` | 備份用，一次一頁 | 照常讀寫 |

## 邊存檔邊備份

`readPaged` 每次讀一頁（250 筆），從不鎖住資料庫，讀到的仍是開始那一刻的帳本：

- 開始時記下 `revision` 與最後一筆的 `seq`，之後新增的不讀。
- 還沒讀到的記錄被改或刪時，連線上的 temp trigger 先把舊內容留在記憶體的 temp 表，讀到那一頁時用舊內容；已經讀過的不留。
- 一頁只在旁邊沒有交易開著時讀，中間剛好有寫入（`total_changes()` 變了）就重讀那一頁，所以之後被 rollback 的寫入不會進備份。
- 留下的舊記錄超過 2,000 筆（例如備份途中匯入整本帳）就放棄這次，等寫入做完再從頭讀；最後一次不設上限。

同一條連線上有兩條執行緒時：不讀 `changes()`、worker 只跑唯讀語句、登記不在交易裡做。

## 舊版留下的分錄

一些開發版曾在同一個檔案裡另記一份由紀錄算出的分錄（`journal_let_go.dart` 列出那些表）。現在不建這些表，打開舊帳本時清掉：`holdsJournal` 看一眼還有沒有，`letGoJournalApart` 在背景刪掉內容、拿掉表、把空間還給手機。中途停掉時留下記號 `journal.dropped`，下次再試。

## 對外入口

| 入口 | 內容 |
| --- | --- |
| `storage.dart` | `EncryptedDatabase` 與 `ApartStore`（都是 `RowStore`）、`RowWriter`、`PagedSnapshot`、`StoreSnapshot`、`StorageKey`、`StorageUnavailable`；`rowsByShelf` 一頁一頁讀出全部列，頁與頁之間讓畫面畫一次 |
| `files.dart` | 整個換掉一個檔案：先寫在旁邊、寫進磁碟再改名蓋上，並把資料夾也寫進磁碟（`syncFolder`），斷電後不會回到舊檔；開機時清掉中斷留下的暫存檔 |
| `old_journal.dart` | 只給測試：`keepOldJournal` 做出舊版留下的表 |
| `bin/crash_worker.dart` | 只給測試：寫到一半被強制結束 |
