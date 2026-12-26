# 資料、金鑰與備份

> 帳本的每一列怎麼存、怎麼升級，帳本設定放在哪裡；加密、備份與保留的做法；收盤價與匯率從哪裡來。總覽在 [architecture.md](../architecture.md)，Android 那一側在 [android.md](../android.md)。

## 資料格式與升級

- 每列 JSON 帶 `_v`（`core/ledger/persistence/record_version.dart`）；新欄位一律選填、有預設值。
- 改存法時寫升級函式，開帳時在**一個交易**裡完成（`book_migrations.dart`），失敗整個還原。新版寫的列這一版讀不懂時，開帳把它放到一邊（`quarantine.dart`），含這種列的備份不還原。
- 版本 2 起紀錄、預算、定期、最近刪除、拆帳以**分類 id** 存放，分類改名只寫一列（`codec/category_refs.dart`）。
- 每個次版號留一份它寫出的帳本與備份，每次變更都用密碼打開、還原、比對（[ADR-0010](../adr/0010-data-that-lasts.md)）。

**存錢目標**放在自己的 `goal` 架（[ADR-0017](../adr/0017-new-data-for-the-redesign.md)），一個目標一列，撥入與拿出的每一筆都在那一列裡。舊版 App 不認得這個架，開帳時放到一邊、備份時原樣帶著，所以換回新版還在。

**讀到的刷卡**放在自己的 `capture` 架，一筆消費一列：金額、時間、店名、卡號末四碼、從哪裡讀到的，以及現在的狀態（等著、入帳了、略過了）。讀不懂的另外留原文。入帳寫出的紀錄 id 由這一列的 id 算出，所以同一筆不會入帳兩次。入帳或略過後那一列還在，同一則通知再出現才認得出來。

**帳本自己的設定**放在 `setting` 架上：`broker` 是券商折扣與最低手續費（[D146](../decisions.md#d146)），`stockNames` 是投資頁改過的簡稱（[D212](../decisions.md#d212)），`autoFixes` 是開帳時自動修正過什麼（[D153](../decisions.md#d153)）。券商條件：

- 跟紀錄一樣帶 `_v`、保留新版 App 寫的欄位，所以隨備份走。
- 手機偏好裡留一份副本，從不清除。帳本沒有自己的條件時（第一次開帳、或還原 [D146](../decisions.md#d146) 之前的備份）就取手機的；帳本改了就抄回手機，並記下「這份是帳本的」。
- 舊版 App 重寫偏好時會丟掉這個記號。所以記號不見而副本又和帳本不同，表示是在舊版裡改的：取較新的那份、不另外詢問。
- 每次載入、重讀與還原後都會再對一次（`app/phone_broker.dart`）。

## 金鑰與備份

| 項目 | 做法 |
| --- | --- |
| 加密 | SQLCipher；資料金鑰由密碼（Argon2id）、救援碼、生物辨識金鑰分別包裝，或免密碼存在私有資料夾 |
| 備份格式 | 分塊、gzip、AES-256-GCM，AAD 綁定標頭雜湊與塊序；還原前先寫暫存庫檢查（`infrastructure/vault/README.md`） |
| Android 系統備份 | 只帶 `files/cloud/` 的加密帳本，給換手機時還原（[ADR-0005](../adr/0005-backup-choices.md)） |
| 雲端硬碟 | `drive.file` 權限，有變就每天一份；收據照片另外開 |
| 手機資料夾 | 使用者選的資料夾，每天或每週 |
| 保留 | 見下方「保留哪幾份」 |
| 到期 | 上次備份時間比現在晚（手機時鐘曾被調快）時視為立即到期，寫完就把紀錄改回正確時間；設定頁也標示為過期 |
| 背景 | 離開時把加密備份放進 `outbox/`，`BackupWorker` 不需金鑰就能送出 |
| 讀帳本 | 每次讀一頁、寫一頁，讀的期間不鎖資料庫；見下方「備份怎麼讀帳本」 |

### 保留哪幾份

每個位置（App 自己的每週備份、手機資料夾、雲端）一樣分層（`BackupKeeping`；背景工作 `BackupPlan.beyond` 用 App 交給它的同一組數字）：

- 有備份的最近 7 天各留最新一份、最近 4 週各一份、最近 6 個月各一份。只算有備份的日、週、月，沒有依日期的期限：帳本很少變動時，留下的最舊一份可能早於 6 個月前。
- 每份備份帶帳本的歷史（lineage）：帳本 meta `lineage` 的 48 位元亂數，建帳時產生，每次還原換新，重設金鑰與救回（`salvage`）沿用。寫在標頭 `backupId` 後面的 `~<36 進位>`，標頭欄位不變，舊版照讀。
- 依歷史分組，同一組裡新舊看帳本 revision（雲端看 Drive 自己的時間），不看手機時鐘。
- **每段歷史各自分層**，最新的一份一定留下，不同歷史互不影響：哪支手機整理、別段有幾份、時鐘怎麼調都一樣。所以連續還原兩次、或兩支手機寫同一個資料夾，都不會讓一支手機刪掉另一支的備份。
- 沒有歷史的舊版備份與這次讀不出標頭的備份都不刪：分不出屬於哪段歷史，不拿來讓位；舊版升級後不再增加。
- 每段最多約 17 份，每還原一次多一段。
- App 自己的每週備份只有這支手機寫入，另外只留 3 段歷史（`BackupKeeping.ownLineages`）：剛寫好那份所在的一段，加上最新一份最晚寫的兩段；更早的整段刪除，最多約 51 份。手機資料夾與雲端可能有別支手機寫入，不設段數上限。
- 剛寫好的那份一定留下；刪舊份前先把它讀回來確認完整（帳本 revision 與歷史都對），讀回不對就刪掉剛寫的那份。

### 備份怎麼讀帳本

細節與測試在 `infrastructure/vault/README.md`；這裡是 App 那一側要知道的：

- 備份每次讀一頁、寫一頁（`EncryptedDatabase.readPaged`、`LedgerBackup.writeAll`），同時只有一頁在記憶體。
- 讀的期間從不鎖資料庫，存檔不必等。讀取開始後被改到或刪掉、還沒讀到的記錄，由連線上的 temp trigger 先把舊內容留在記憶體，讀到時用舊的；之後新增的不讀。所以一份備份一定是開始那一刻的同一個 revision。
- 旁邊有交易還開著（還原、匯入寫到一半）時，這一頁先等它結束再讀；讀的途中有新交易改了東西就整頁重讀。所以一個後來被 rollback 的寫入永遠不會被讀進備份。
- 只有途中改了超過 2,000 筆還沒讀到的記錄（匯入、還原）才從頭重寫。
- 讀完最後一頁就放開資料庫，照片之後才封存。讀的途中 App 上鎖（`close`），讀取在下一頁停下，檔案立刻放開，下次解鎖不會遇到「使用中」。
- 離開 App 時雲端副本、outbox 的備份（含照片）與給雲端硬碟的副本（不含照片）一起從同一次讀取寫出（`keepOnLeaving`），不再讀三次。
- 格式不變，舊版照讀。

同一條連線由多個執行緒共用，所以有幾條寫程式時要守的規則：

- 程式不讀整條連線共用的「上一個語句改了幾列／最後插入的 rowid」（`changes()`、`last_insert_rowid()`），一律用語句自己的結果（先 SELECT、或 `RETURNING`）。
- SQLite 的錯誤訊息也可能是別的執行緒的，錯誤紀錄只留錯誤碼。
- 讀取的 worker 只讀不寫：跑的每個語句都先確認是查詢（`SELECT`／`WITH` 開頭）且 `sqlite3_stmt_readonly`（`pagedSelect`）；`BEGIN`、`SAVEPOINT`、`ATTACH`、改設定的 `PRAGMA` 雖然 SQLite 也算唯讀，一樣擋下。
- 讀取的登記、trigger 的建立與丟掉、釋放 native 記憶體，都不在交易裡做：在寫入的 callback 裡要求讀取，會等交易結束才開始；讀完的忘記與釋放也延到交易結束。
- 「旁邊沒有 worker 在寫、也沒有交易開著」的檢查與讀取的登記在**同一輪**同步做完（`_untilQuiet` 直接呼叫登記），中間不 `await`。以前檢查完要隔一個 microtask 才登記，這空檔裡開始的 worker 寫入（呼叫端同一輪接著存一批、或先排進佇列的存檔）會讓登記落進它的交易：交易前半改的讀成新的、後半讀成舊的，revision 卻是交易前的，備份成了帳本從沒出現過的狀態（`paged_read_in_write_test.dart`「a work apart started just after a paged read is asked for」）。
- 重設金鑰讀出要複製的紀錄與 `freeze()` 在**同一步**同步做完（`rowsToCopy`）。以前是 `await` 讀完再在呼叫端 `freeze()`：讀取那一刻帳本本來就空閒時，呼叫端要到下一個 microtask 才續行，同一輪已排進的存檔會插進來寫進舊帳本，不在複製裡也沒被拒絕（`rows_to_copy_test.dart`）。
- 凍結與「已寫入」通知（D102）對**每一條**寫記錄的路都成立：`write`、`writeApart`、`writingApart`，以及任何 `workApart` 裡經 `ApartStore.writeWith`／`write` 的寫入（開帳刪到期的「最近刪除」就是這條）。`workApart` 開始時帳本已凍結，worker 上的寫入丟 `StateError`；有寫入成功就通知一次，之後 work 失敗也照樣通知；只讀的 work 沒有寫入，所以不通知。
- 清掉舊版留下的分錄（`letGoJournalApart`，[D174](../decisions.md#d174)；分錄已整個移除，開帳不再建它的表）在 `workApart` 裡跑：刪除內容在自己的交易裡；拿掉表（`DROP TABLE`）與 `VACUUM` 不能和逐頁讀取的 worker 同時跑（`VACUUM` 也不能在交易裡），所以只在沒有逐頁讀取（`_paging == 0`）、帳本沒被凍結時做，否則留著 `journal.dropped` 等下次。`temp_store = MEMORY`，壓縮時暫存的整本副本在記憶體裡（加密檔不寫明文暫存檔），10 萬筆的帳本約幾十 MB、只有一次。

## 外部資料

每種資料一個免費、免帳號的來源；查不到就說查不到，舊值標示日期。不做盤中行情：正式來源要付費簽約；基本市況報導只拿來補收盤價（[D210](../decisions.md#d210)）。

| 資料 | 來源 |
| --- | --- |
| 上市收盤 | 證交所 `STOCK_DAY_ALL`，缺時 `STOCK_DAY` 月報 |
| 上櫃收盤 | 櫃買中心每日收盤 |
| 收盤價的備援 | 上面都沒有或只有超過 4 天的舊價時，證交所基本市況報導 `mis.twse.com.tw`（請求帶股票代號；只取台北 14:30 之後的價格）；再沒有時用持股頁手動輸入的價格，抓到收盤價就換掉（存在自己的 `typed` 架，[ADR-0017](../adr/0017-new-data-for-the-redesign.md)） |
| 走勢圖 | 證交所、櫃買月報；上市股票較早的月份也查證交所年報（請求帶股票代號，[D137b](../decisions.md#d137b)）。讀過的月份以帳本金鑰封存在 `prices.sealed`（`PriceMonths`），金鑰不符（還原、重設金鑰後）就刪掉重抓 |
| 匯率 | Frankfurter（各國央行每天公布的匯率，以歐元為底換算成台幣），抓不到時用期交所每日外幣參考匯率；讀成 `FxRate`（整數比例）。只有一個中間價，沒有買賣價 |

匯率怎麼存、怎麼換算：

- 行情列存 double，每次換算先取回 1/1,000,000 的整數步（`scaledRate`），之後全用整數、最後才取位。
- 換算後取六位有效數字，六位小數以內的匯率經 double 存放一點不差（`packages/core/test/fx/fixed_point_test.dart`）。
- 換算的算式只在 `packages/core/lib/fx/conversion.dart`；App 的 `MarketDataRepository` 只決定用哪一天的牌價。
- `MarketDataReader` 只提供帶日期的換算（`toHomeOn`、`valueAtHomeOn`、`convertOn`，都經 `rateOn`）；淨資產、帳戶估值與定期收支的合計用同一個匯率（[D58](../decisions.md#d58)）。

抓收盤價與牌告、比對後寫進行情列的是 App 的 `MarketSync`（`core/ledger/persistence/market_sync.dart`）；來源的讀法在 `infrastructure/market`。
