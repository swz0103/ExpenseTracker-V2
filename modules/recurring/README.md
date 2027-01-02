# ledger_recurring

> 定期交易模組（Flutter 套件）：一筆定期交易哪幾天到期、每一期的狀態、固定支出一年與一個月合計多少，以及「定期交易」頁。依賴 `core`、`design`、`kernel`、`shell`、`ledger_entries`，不依賴其他模組。

## 做什麼

- `calc/`：`monthPlan` 是某個月每一天有哪些項目到期，`MonthAgenda` 是那個月還要入帳與處理好的，`nextTimes` 是接下來的日期；`recurring_totals.dart`、`subscriptions.dart` 是畫面上的合計。
- `model/`：`RecurringReads`、`RecurringBook` 是讀寫帳本的窄介面（項目、入帳、略過、恢復），由 App 實作；`RecurringWords` 是用詞。
- `feature/`：定期交易頁 `RecurringPage` 的三個分頁：本月、全部項目、已暫停，各有自己的頁面代號。

## 規則

- 一期的狀態（已入帳、已略過、到期、未到、暫停）只在 `period_status.dart` 判斷。
- 哪幾天到期只問 `Recurring.datesIn`：改過日子或週期的項目，改之前的日子記在 `earlierDays`，新的從 `scheduledFrom` 算起，所以過去的月份照舊。
- 合計裡的外幣依今天的匯率換成新台幣；一年的折成每月用 `perMonth`。

## 不做什麼

- 不保存項目：`Recurring` 型別在 `ledger_entries`；自動入帳、提醒排程與項目的表單在 App。
