# ledger_recurring

> 定期交易模組（Flutter 套件）：一個定期項目哪幾天到期、每一期的狀態、固定支出一年與一個月合計多少，以及「定期交易」的各頁。依賴 `core`、`design`、`kernel`、`shell`、`ledger_entries`，不依賴其他模組。

## 做什麼

- `calc/recurring_schedule.dart`：某個月每一天有哪些項目到期（`monthPlan`、`Due`）、接下來的日期 `nextTimes`。
- `calc/period_status.dart`：每一期的狀態（已入帳、已略過、到期、未到、暫停）只在這裡判斷。
- `calc/recurring_totals.dart`、`calc/subscriptions.dart`：畫面上的合計（外幣依今天的匯率換成新台幣）、訂閱總覽每月折算 `perMonth`。
- `model/`：`RecurringReads`、`RecurringBook` 是讀寫帳本的窄介面（項目、對應的入帳、入帳、略過、恢復），由 App 實作；`RecurringWords` 是用詞。
- `feature/`：定期交易頁、月曆、清單與暫停中的項目；`RecurringModule.install` 加頁面與「更多」的按鈕。

## 對外入口

| 入口 | 內容 |
| --- | --- |
| `feature/recurring_module.dart` | `RecurringModule.install`、`RecurringPages` |
| `calc/recurring_schedule.dart`、`calc/period_status.dart` | 到期日與狀態（App 的定期項目表單也讀） |

## 不做什麼

- 不保存項目：`Recurring` 型別在 `ledger_entries`；自動入帳、提醒排程、首月的固定（[D152](../../docs/decisions.md#d152)）在 App。
