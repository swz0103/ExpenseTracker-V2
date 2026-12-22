# ledger_recurring

> 定期交易模組（Flutter 套件）：一個定期項目哪幾天到期、每一期的狀態、固定支出一年與一個月合計多少，以及「定期交易」頁。依賴 `core`、`design`、`kernel`、`shell`、`ledger_entries`，不依賴其他模組。

## 做什麼

- `calc/recurring_schedule.dart`：某個月每一天有哪些項目到期（`monthPlan`、`Due`）、那個月還要入帳與處理好的（`MonthAgenda`，含哪幾筆現在可以入帳）、接下來的日期 `nextTimes`。
- `calc/period_status.dart`：每一期的狀態（已入帳、已略過、到期、未到、暫停）只在這裡判斷。
- `calc/recurring_totals.dart`、`calc/subscriptions.dart`：畫面上的合計（外幣依今天的匯率換成新台幣）、一年折成每月 `perMonth`。
- `model/`：`RecurringReads`、`RecurringBook` 是讀寫帳本的窄介面（項目、對應的入帳、入帳、略過、恢復），由 App 實作；`RecurringWords` 是用詞。
- `feature/`：定期交易一頁（`RecurringPage`），三個分頁：本月（`RecurringMonth`、`RecurringSettled`）、全部項目與已暫停（`recurring_items.dart`）；`RecurringModule.install` 加頁面（原本子頁的 key 開到對應的分頁）與「更多」的按鈕。

## 對外入口

程式都在 `lib/src/`（`calc/`、`model/`、`feature/`）；模組外只 import 下面的入口檔（[ADR-0016](../../docs/adr/0016-module-entry-files.md)），由 `package_dependencies_test` 守住。

| 入口 | 給誰 | 匯出（`lib/src/` 下） |
| --- | --- | --- |
| `lib/ledger_recurring.dart` | App 的 `lib` | `calc/recurring_schedule.dart`、`model/recurring_reads.dart`、`model/words.dart` |
| `lib/feature.dart` | App 的組裝點 `app/modules.dart` | `feature/recurring_looks.dart`、`feature/recurring_module.dart` |
| `lib/testing.dart` | 模組外的測試（App 的 `lib` 不用） | `calc/period_status.dart`、`calc/recurring_totals.dart`、`calc/subscriptions.dart` |

## 不做什麼

- 不保存項目：`Recurring` 型別在 `ledger_entries`；自動入帳、提醒排程、首月的固定（[D152](../../docs/decisions.md#d152)）在 App。
