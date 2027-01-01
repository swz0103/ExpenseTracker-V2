# market

> 收盤價與匯率從哪裡讀、讀不到時怎麼辦。只負責抓與解讀：不保存價格（在帳本裡），也不做盤中行情。

## 來源

| 資料 | 先問 | 讀不到時 |
| --- | --- | --- |
| 上市收盤 | 證交所 `STOCK_DAY_ALL`，全市場一份 | `STOCK_DAY`：那一檔本月或上個月最後一個收盤 |
| 上櫃收盤 | 櫃買中心每日收盤，全市場一份 | 見下一列 |
| 上面都沒有，或只有舊價 | 證交所基本市況報導 `mis.twse.com.tw`，一檔一個請求 | 沒有就是沒有。台北 14:30 收盤前的是盤中價，不採用 |
| 走勢圖 | 上市 `STOCK_DAY`、上櫃 `tradingStock`，一檔一個月 | 上市較早的年份用證交所 `FMSRFK`，一檔一年（只畫圖） |
| 股票名稱 | 同上市、上櫃收盤的那兩份清單（`listedNames`） | 讀得到哪一份就用哪一份 |
| 匯率 | Frankfurter 整理的各國央行每日匯率，一次問全部幣別（`ratesUri`） | 期交所每日外幣參考匯率（`spareRatesUri`），除非手上的舊匯率不比它舊；它沒有韓元、加幣、新加坡幣、瑞士法郎、泰銖 |
| 「匯率」頁的每一天 | 同一個網站，某一天到今天（`rateDays`） | 用上一次的，標為 `stale`。只給人看，不進帳本 |
| 「匯率」頁的現在 | 即匯站 `tw.rter.info`，全部幣別一次（`ratesNow`） | 同上。超過 4 天沒有成交的幣別不給 |

- 來源都免費、免帳號。即匯站開放給任何程式用，條件是標示出處（CC BY-SA）。`mis.twse.com.tw` 是證交所自己網頁用的報價，沒有正式文件。
- 代號只收一般股票（4 碼，可帶一個英文字，如特別股）與 ETF（00 開頭）。

## 規則

- 價格是十進位文字，不經過 `double`；匯率以歐元為底，換算成台幣取六位有效數字，日期照來源寫的。
- 結果是 `available`、`stale`、`missing`、`unsupported`、`failed` 之一。缺值不變成 0；收盤日超過 4 天，或更新失敗而沿用上一份，都是 `stale`。
- 同一份快照 20 分鐘內共用（即時匯率 2 分鐘），同時的查詢只發一次請求；失敗後 1 分鐘內不重試。
- 回 200 但讀不懂的頁面（例如維護頁）算失敗，不蓋掉上一份好的。
- 數 MiB 的 JSON 每份只解析一次，`decodeJson` 可換成在別的 isolate 解析。
- 傳輸只連上表的主機、只走 HTTPS、不跟隨轉址；每階段 10 秒逾時，每日總表與匯率整筆最多 2 分鐘，月報與年報 30 秒，回應有大小上限。

## 對外入口

| 入口 | 內容 |
| --- | --- |
| `market_data.dart` | `MarketDataGateway`：`stockClose`、`listedHistoryClose`、`misClose`、`listedNames`、`monthCloses`、`yearFigures`、`rates`、`rateDays`、`ratesNow`；結果 `MarketResult` |
| `market_adapters.dart` | 走 dart:io 的傳輸 `IoMarketTransport` |
