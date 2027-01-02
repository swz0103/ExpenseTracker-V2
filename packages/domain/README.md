# domain

> 記帳規則，純 Dart、不碰平台。App 直接呼叫這些函式，同一條規則只寫在這裡。

## 做什麼

- 賣出成本：FIFO 部分賣出按比例、無條件捨去；平均成本只捨去一次，餘數給最後一批；全部賣出時成本全部帶走。
- 配股、減資、分割：各批按比例增減股數、保留成本與日期；整股市場把零股從最新的批次扣掉；退還股款超過成本的部分是已實現獲利。
- 股數以 10^-12 股為單位，成本以最小貨幣單位。
- 信用卡：結帳日與繳款日（1–31 日，月份沒有那天就是當月最後一天；繳款日在結帳日之後的卡，短月兩天撞在一起時仍在結帳後相同天數到期）、結帳日變更歷史、單期調整（前後最多 7 天）；帳單在結帳日當天結束時關閉。
- 分期：整除後餘數放第一期，從購買日所在期的結帳日起算，之後每月結帳日（月底自動調整）。
- CSV（RFC 4180）：以 `= + - @`、tab 開頭的文字匯出時加 `'`，試算表打開不當成公式；讀回時拿掉。
- PDF 頁面上的字（`linesOf`）：一行一行、每個字在哪裡；有密碼的用 RC4 或 AES 打開。只讀字，不讀圖、不執行任何內容。整份檔案共用一份工作量（`PdfWork`），超過就當讀不出來：小檔案也能讓手機一直讀下去。
- ETF 分割與個股變更面額：`taiwanSplitsOf` 查兩個交易所公布過的。
- 匯入的儲存格：金額前寫的幣別代碼與帳戶幣別不同就拒絕（`AmountProblem.otherCurrency`），數量不收負數；帶時區（`Z`、`+08:00`）的時間換成裝置所在地的日期，沒寫時區的照寫的日期。

## 對外入口

| 入口 | 內容 |
| --- | --- |
| `investments.dart` | 賣出與增減股數：`sellFromLots`、`reratioLots`、`reratioUnits`、`unitsPerShare`；持股 `Holding`、`Lot` 與持有中或已賣光 `holdingStatus`；一檔的收盤價線 `PriceLine`（把分割前的價格換算過來，帳上沒有的分割列在 `splits`）；抓回來的價格可不可信 `takesFetched` |
| `credit_cards.dart` | `CardSchedule`（`cycleFor`、`lastCloseOn`、`datesOf`）、`CardScheduleChange`、`CardCycleOverride`、`installmentShares`、`installmentCloses`、`installmentBillingDays`、`refundedInstalments`；帳單的狀態 `cardBillStatus`（還沒出帳、該繳、今天繳、逾期、已繳清） |
| `data_exchange.dart` | `readCsv`、`writeCsv`、匯入的儲存格與欄名、文字編碼、日期怎麼讀；`parseEInvoices`（財政部電子發票「消費明細」CSV）；店名 `shopName`（拿掉公司字尾與分公司）與兩個店名是不是同一家 `ShopMatch` |
| `pdf.dart` | 讀 PDF 上的字：`PdfFile`、`linesOf`、`PdfWords`；密碼不對丟 `WrongPassword`。解壓縮由呼叫的人給（`Inflate`） |
| `testing.dart` | 只給測試：`writtenPdf` 寫一份假的 PDF |

手續費、證交稅、二代健保、交割金額與交割日在 `packages/ledger/trade_costs`；貸款月付在 `modules/loans`。

## 不做什麼

- 不保存狀態、不讀寫檔案：需要帳本內容的計算由 App 的 `Ledger` 帶資料進來。
