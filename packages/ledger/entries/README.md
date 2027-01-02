# ledger_entries

> 一筆紀錄是什麼、能不能寫進帳本：「資料是否合法」唯一的出處。純 Dart，只依賴 `core` 與 `ledger_trade_costs`（`Entry.settlement` 用它算交易的錢）。

## 做什麼

- `Entry`（一筆紀錄）、`EntryType`、`AccountKind` 與帳本固定的分類名稱（轉帳、投資、股息收入、其他支出）；App 自己會記的名稱 `bookedNames`，與把它們歸到代替分類的 `Entry.filed`。
- 帳本保存的預算與定期交易（`Budget`、`BudgetStep`、總預算與投資買進的名稱 `allSpending`、`allInvesting`；`Recurring`、`RepeatUnit`）與預算讀帳本的窄介面 `BudgetSpending`：App 的帳本保存與寫入，預算、定期模組讀它們算數字，所以 App 的 core 不必 import 模組。
- 寫入規則，全部是純函式：輸入紀錄本身和少數事實（帳戶的種類與幣別、帳戶在不在、持股、可退金額、扣款後餘額），輸出問題清單。
- 問題分兩種嚴重度：`error` 拒絕寫入；`warning` 儲存前提醒、仍可儲存（目前只有「買股票後扣款帳戶餘額為負」）。
- 紀錄：金額大於 0 且不超過 App 唯一的上限（`core` 的 `maxMinorUnits`：新台幣 999,999,999、美元 999,999,999.99）、日期是 UTC 午夜、轉帳要有另一個存在的轉入帳戶、外幣收支要有台幣金額、拆分每項大於 0 且合計等於總額、分期只限信用卡支出且 0–60 期，投資、退款、卡費各有自己的規則。
- 定期交易：金額大於 0、間隔至少 1、日期 1–31、結束不早於開始。改過日子或週期的，之前到期的日子一天一天留著（`earlierDays`），新的排程從 `scheduledFrom` 算起。
- 讀到、等著入帳的刷卡：金額大於 0、不超過上限（`captureIssues`）。
- 存錢目標 `Goal` 與撥進、拿出的每一筆 `GoalPut`：金額、期限與「拿出來的不能超過存進去的」（`goalIssues`）。
- 未來日期的紀錄是「預定」：`countsOn`、`isPlanned` 是全 App 唯一的判斷，最多排到 `maxDaysAhead` 天後。
- 分類的上下層怎麼算（`lineOf`、`isUnder`、`topOf`、`spendingUnder`）與一筆代墊還沒收回的錢怎麼一筆一筆抵（`owedSums`），紀錄頁、報表、預算與代墊頁都用這裡的。
- 帳戶：名稱不可空白、結帳日與繳款日 1–31、信用額度不為負。預算：額度不為負、提醒比例 1–100%。
- 從備份讀回的紀錄另有一組「形狀」規則（`entryShapeIssues` 等）：只拒絕任何版本都不會寫出、也無法計算的資料，舊帳本照樣能還原。

## 對外入口

| 入口 | 內容 |
| --- | --- |
| `model.dart` | `Entry`、`EntryType`、`AccountKind`、`AccountFacts`、`homeCode`、`transferCategory` 等 |
| `model/budget.dart` | `Budget`、`BudgetStep`、`allSpending` |
| `model/budget_reads.dart` | `BudgetSpending`：預算、某月支出與紀錄、分類的上層 |
| `model/recurring.dart` | `Recurring`、`RepeatUnit` |
| `model/goal.dart` | `Goal`、`GoalPut` |
| `model/planned.dart` | `maxDaysAhead`、`countsOn`、`isPlanned` |
| `model/entry_reads.dart` | `EntryReads`：數日期與金額被讀了幾次，只在測試裡數，給效能關卡用 |
| `model/transfer_drafts.dart` | `TransferDrafts`：畫面先填好的轉帳與 App 自己寫的轉帳（繳卡費、還款、幫人付、收回）只在這裡組 |
| `model/capture.dart` | `Capture`（讀到、還沒入帳的一筆刷卡）、`CaptureSource`、`CaptureState`；兩則訊息是不是同一筆的規則 `sameAs` |
| `rules/category_rules.dart`、`rules/owed_sums.dart` | 分類的上下層、代墊還剩多少 |
| `rules.dart` | `entryIssues`、`EntryFacts`、`RefundFacts`、`entryShapeIssues`、`recurringIssues`、`accountIssues`、`budgetIssues`（及各自的 shape 版本）、`RecordIssue` 與各問題、`Severity` |

## 不做什麼

- 不讀帳本、不保存狀態：事實由 App 的 `EntryValidator` 查好傳進來；強制執行在 App 的寫入指令。
- 不含文字：問題是值，給人看的字在 App 的 `core/messages`。
