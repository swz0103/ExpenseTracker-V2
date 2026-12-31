# ledger_investments

> 投資模組（Flutter 套件）：股票賺了多少（資金加權報酬率、未來十二個月的預計配息）與「投資與股息」頁、單一持股頁和它的走勢圖。依賴 `core`、`design`、`domain`、`kernel`、`shell`、`ledger_entries`，不依賴其他模組。

## 做什麼

- `calc/`：`returns.dart` 算年化報酬、預計股息與下次配息；`dividend_outlook.dart` 是之後每個月的預計配息；`short_names.dart` 是投資頁上的簡稱（`shortNameOf`，自己改過的優先）。
- `model/`：`InvestmentsBook`（持股、批次、報價與更新）與 `TradeReads`（交易紀錄、某天持有的股數）是讀帳本的窄介面，由 App 實作；`InvestWords` 是用詞。
- `feature/`：投資與股息頁、持股頁、股息卡、走勢圖。

## 報酬怎麼算

- 年化是資金加權報酬率（`xirr`），從各檔的交易算；沒寫股票代號的買賣與股息不算在內。
- 現金流不滿 30 天不給年化（`shortestYearly`）。
- 帳本沒有除息日，以入帳前 30 天的股數當除息日的股數（`exDateLead`）。
- 預計配息依去年推估：今年的一筆和去年隔 300 到 430 天、最接近一年的那筆配對（`repeatWindow`）；從本月起算 13 個月。
- 走勢圖近 3 個月是每日收盤，更早的先用月資料畫。

## 不做什麼

- 記一筆買賣、重放持股與成本在 App；抓收盤價在 `infrastructure/market`；手續費與交割在 `ledger_trade_costs`。
