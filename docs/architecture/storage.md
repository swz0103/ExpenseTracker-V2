# 資料與外部來源

> 帳本怎麼存、怎麼升級、設定放在哪裡，以及收盤價與匯率從哪裡來。資料庫的程式在 [storage](../../infrastructure/storage/README.md)，金鑰在 [vault](../../infrastructure/vault/README.md)，備份見[備份與還原](backup.md)。

## 存在哪裡

| 資料 | 放在 | 隨備份走 |
| --- | --- | --- |
| 紀錄、帳戶、分類、預算、定期項目、存錢目標、讀到的刷卡、行情 | 帳本 `ledger.db`（SQLCipher），一筆一列 JSON，依「架」（shelf）分開 | 是 |
| 帳本自己的設定：券商折扣與最低手續費 `broker`、股票簡稱 `stockNames`、自動修正過什麼 `autoFixes` | 帳本的 `setting` 架 | 是 |
| 收據照片 | `receipts/`，用帳本的金鑰逐張加密 | 是 |
| 走勢圖讀過的月份 | `prices.sealed`，用帳本的金鑰封存；金鑰不符就刪掉重抓 | 否 |
| 這支手機的選擇：外觀、提醒、備份到哪裡、中獎號碼、匯率頁的地方、有沒有開自動帶入；以及當天問過收盤價的股票（封存） | 手機偏好與 `settings/` | 否 |

資料庫的金鑰由密碼（Argon2id）、救援碼、指紋或臉部各自包裝；不設密碼時由 Android Keystore 封存在帳本旁（`quick-open.sealed`）。

券商條件在手機偏好裡另留一份副本：帳本沒有自己的條件時（第一次開帳、還原很舊的備份）取手機的，帳本改了就抄回手機（`app/phone_broker.dart`）。

**讀到的刷卡**一筆一列，入帳或略過後那一列還在，同一則通知再出現才認得出來。入帳寫出的紀錄 id 由這一列的 id 算出，所以同一筆不會入帳兩次。

## 格式與升級

- 每列 JSON 帶 `_v`（`core/ledger/persistence/record_version.dart`）。新欄位一律選填、有預設值。
- 改存法時寫升級函式，開帳時在**一個交易**裡完成（`book_migrations.dart`），失敗就整個還原。
- 新版寫的列這一版讀不懂時，開帳把它放到一邊、備份時原樣帶著（`quarantine.dart`），換回新版還在。
- 分類以 **id** 存放，改名只寫一列（`codec/category_refs.dart`）。
- 記帳一記就是很多年，所以**讀法只增不減**：讀得懂的備份版本永不移出，以前用過的密碼參數（`PasswordKdf.retired`）不能刪。0.17.0 起寫出的帳本與備份都保證打得開。
- 每個次版號留一份它寫出的帳本與備份（`apps/expense_tracker/test/fixtures/books`），不再改動；`old_books_test` 每次都打開、還原、比對。怎麼產生見[發布一版](../release.md#發布一版)。

## 外部資料

每種資料一個免費、免帳號的來源。查不到就說查不到，舊值標示日期。不做盤中行情：正式來源要付費簽約。

| 資料 | 來源 |
| --- | --- |
| 上市收盤 | 證交所 `STOCK_DAY_ALL`，缺時查 `STOCK_DAY` 月報 |
| 上櫃收盤 | 櫃買中心每日收盤 |
| 收盤價的備援 | 上面都沒有，或還沒有最後一個交易日的收盤價時，查證交所基本市況報導（只取 14:30 之後的價格；問到那天的收盤價就不再問，沒有的話同一個交易日最多再問兩次，至少隔一小時）；再沒有時用持股頁手動輸入的，抓到收盤價就換掉 |
| 走勢圖 | 證交所、櫃買中心月報；上市股票較早的月份查證交所年報 |
| 匯率 | Frankfurter 整理的各國央行每日匯率，抓不到時用期交所每日外幣參考匯率。只有一個中間價，適合估值；實際換匯照自己記的金額 |
| 「匯率」頁的即時匯率 | 即匯站 RTER.info 的全球即時匯率（CC BY-SA 3.0 台灣，畫面上標示出處），抓不到時用上一列的。只給人看，不進帳本 |
| 休市日 | 證交所每年公布的休市表 |
| ETF 的分割 | 證交所「ETF 分割（反分割）恢復買賣參考價格」，抄成 `packages/domain` 的 `taiwan_splits.dart`；發版前對一次有沒有新的 |
| 發票中獎號碼 | 財政部的中獎號碼檔 |

- 來源怎麼讀、什麼時候重試在 [market](../../infrastructure/market/README.md)；抓來後比對、寫進行情列的是 `MarketSync`（`core/ledger/persistence/market_sync.dart`）。
- 「最後一個交易日」照 `AppHolidays` 的休市表算，App、手機裡留著的清單（`market_cache_adapter.dart`）與背景工作（`MarketWorker.kt`）用同一個規則：清單是最後一個交易日的就一直用到下次收盤，比較舊的一小時後再下載。
- 臺灣銀行的牌價對程式回驗證頁，不繞過它，所以不用。
- 每次請求帶了什麼、不帶什麼寫在[隱私權政策](../privacy.md#哪些功能會連網送出什麼)。

**換算**：算式只在 `packages/core/lib/fx/conversion.dart`，一律用整數、最後才取位；用哪一天的匯率由 `MarketDataReader` 決定（`toHomeOn`、`valueAtHomeOn`、`convertOn`）。淨資產、帳戶估值與定期收支的合計因此用同一個匯率。
