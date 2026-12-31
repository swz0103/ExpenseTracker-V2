# ledger_goals

> 存錢目標模組（Flutter 套件）：每個目標這個月該存多少、跟不跟得上、走到第幾個里程碑，以及「存錢目標」清單、單一目標頁、表單和它在「更多」上的按鈕。依賴 `core`、`design`、`kernel`、`shell`、`ledger_entries`，不依賴其他模組。

## 做什麼

- `calc/`：`GoalPlan` 把一個目標照某一天算出來：每月要存、本月還差、最近平均、照這個速度哪個月存到、25／50／75／100% 四個里程碑、狀態 `GoalStanding`。`GoalsMonth` 把全部目標合起來。
- `model/`：`GoalsBook` 是讀寫帳本的窄介面（撥入、刪一筆、結束、刪除，各自交回復原），由 App 實作；`GoalWords` 是用詞和可以選的圖示。
- `feature/`：清單 `GoalsPage`、單一目標 `GoalPage`、表單 `editGoal`。

## 規則

- 每月要存＝剩下的除以剩幾個月（這個月也算），無條件進位；最近平均是最近三個整月。
- 判斷落後只看**到上個月底為止**：這個月還沒存的，月底以前都不算落後。
- 目標裡的錢和現金、銀行、電子支付的合計比，多了只提醒、不擋。
- 只有新台幣。

## 不做什麼

- 不動帳戶餘額、不寫紀錄：目標只是把帳戶裡的錢分開記。
- 不保存目標：`Goal`、`GoalPut` 型別與寫入規則 `goalIssues` 在 `ledger_entries`，寫入走 App 的 `GoalCommands`。
