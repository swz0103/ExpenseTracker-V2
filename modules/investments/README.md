# ledger_investments

> 投資模組（Flutter 套件）：股票賺了多少（資金加權報酬率、未來十二個月的預計配息）與「投資與股息」頁、單一持股頁和它的走勢圖。依賴 `core`、`design`、`domain`、`kernel`、`shell`、`ledger_entries`，不依賴其他模組。

## 做什麼

- `calc/returns.dart`：`xirr` 與 `Returns`（年化報酬、預計股息 `expectedDividends`、下次配息 `nextDividend`）；`calc/dividend_outlook.dart`：從本月起 13 格的預計配息（[D156](../../docs/decisions.md#d156)）；`calc/short_names.dart`：投資頁上的簡稱（`shortNameOf`，自己改過的優先，[D212](../../docs/decisions.md#d212)）。
- `model/`：`InvestmentsBook`（持股、批次、報價與更新，以及把頁面接住的錯誤記進 App 的錯誤紀錄）與 `TradeReads`（交易紀錄、某天持有的股數）是模組讀帳本的窄介面，由 App 實作；`InvestWords` 是用詞。
- `feature/`：投資與股息頁、持股頁、股息卡、走勢圖（近 3 個月每日收盤，更早用月資料先畫，[D137b](../../docs/decisions.md#d137b)）；漲跌用台股的紅漲綠跌加 ▲▼（[D165](../../docs/decisions.md#d165)）；隱藏金額時不透露賺賠（[D164](../../docs/decisions.md#d164)、[D172](../../docs/decisions.md#d172)）。`InvestmentsModule.install` 加頁面與「更多」的按鈕。

## 對外入口

程式都在 `lib/src/`（`calc/`、`model/`、`feature/`）；模組外只 import 下面的入口檔（[ADR-0016](../../docs/adr/0016-module-entry-files.md)），由 `package_dependencies_test` 守住。

| 入口 | 給誰 | 匯出（`lib/src/` 下） |
| --- | --- | --- |
| `lib/ledger_investments.dart` | App 的 `lib` | `calc/returns.dart`、`calc/short_names.dart` 的 `shortNameOf`、`model/investments_book.dart`、`model/trade_reads.dart` |
| `lib/feature.dart` | App 的組裝點 `app/modules.dart` | `feature/investments_module.dart` |
| `lib/testing.dart` | 模組外的測試（App 的 `lib` 不用） | `calc/dividend_outlook.dart`、`feature/holding_price_reading.dart` |

## 不做什麼

- 記一筆買賣、重放持股與成本、抓收盤價都在 App 與 `infrastructure/market`；手續費與交割在 `ledger_trade_costs`。
