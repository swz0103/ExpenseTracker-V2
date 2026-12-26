# market

> 收盤價與匯率：證交所、櫃買中心收盤價與每天的外幣匯率，以及走 dart:io 的傳輸。

## 做什麼

- 每種資料用免費、免帳號的來源；價格是十進位文字，不經過 `double`。
- 代號只收一般股票（4 碼，可帶一個英文字，如特別股）與 ETF（00 開頭）。
- 上市：證交所 `STOCK_DAY_ALL`；當天總表沒有時改查 `STOCK_DAY` 本月或上個月最後一個收盤。上櫃：櫃買中心每日收盤。
- 收盤價的備援：證交所基本市況報導（`mis.twse.com.tw`，證交所自己網頁用的報價，沒有正式文件）。只在每日總表與月報都沒有、或只有舊價時才問，一檔一個請求、上市上櫃一起問；當天收盤（台北 14:30）前的價格是盤中價，不當收盤價。
- 走勢圖：上市讀 `STOCK_DAY`、上櫃讀 `tradingStock`，一檔一個月；上市股票較早的年份讀證交所 `FMSRFK`，一檔一年一個請求（每月的最高、最低與加權平均價，只畫圖、不進淨值）。
- 匯率：Frankfurter 整理的各國央行每日匯率（`ratesUri`），以歐元為底、一次問全部支援的幣別，換算成台幣取六位有效數字。抓不到或讀不懂時改用期交所每日外幣參考匯率（`spareRatesUri`，沒有韓元、加幣、新加坡幣、瑞士法郎、泰銖），除非手上那份舊的不比它舊。只有一個中間價；日期照來源寫的，不晚於台北的今天。
- 每天的匯率：`rateDays` 用同一個網站要從某一天到今天的匯率（`daysUri`），給「匯率」頁看一週的漲跌和一年的走勢。只用當天有台幣的那些天；讀不到時用上一次的，標為 `stale`。這些數字只給人看，不進帳本。
- 結果是 `available`、`stale`、`missing`、`unsupported`、`failed` 之一。缺值不變成 0；收盤日超過 4 天，或更新失敗而沿用上一份，都標為 `stale`。
- 同一份快照 20 分鐘內共用，同時的查詢只發一次請求；失敗後 1 分鐘內不重試。回 200 但讀不懂的頁面（例如維護頁）算失敗，不蓋掉上一份好的快照。月報、年報整筆回應等 30 秒，其他（每日總表、匯率）等 2 分鐘。數 MiB 的 JSON 每份只解析一次，`decodeJson` 可換成在別的 isolate 解析（App 用 `Isolate.run`）。

## 對外入口

| 入口 | 內容 |
| --- | --- |
| `market_data.dart` | `MarketDataGateway`：`stockClose`、`listedHistoryClose`、`misClose`、`monthCloses`、`yearFigures`、`rates`、`rateDays`；結果 `MarketResult` 與 `StockClose`、`DayClose`、`MonthFigure`、`DayRates`、`RateDay`。只依賴 `core` 的 `foundation_values` |
| `market_adapters.dart` | dart:io 傳輸：只連 TWSE（含基本市況報導）、TPEx、Frankfurter、期交所的 HTTPS，不跟隨轉址，每階段 10 秒逾時、整筆 2 分鐘，回應有大小上限（UTF-8 位元組） |

## 不做什麼

- 不做盤中行情（正式來源要付費簽約）；不保存價格（App 把收盤價存在帳本的行情列，走勢的月份以帳本金鑰封存在 `prices.sealed`）。
