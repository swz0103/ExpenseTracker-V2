# ledger_goals

> 存錢目標模組（Flutter 套件）：每個目標這個月該存多少、跟不跟得上、走到第幾個里程碑，以及「存錢目標」清單、單一目標頁、表單和它在「更多」上的按鈕。依賴 `core`、`design`、`kernel`、`shell`、`ledger_entries`，不依賴其他模組。

## 做什麼

- `calc/`：`GoalPlan` 把一個目標照某一天算出來：每月要存（剩下的除以剩幾個月，這個月也算，無條件進位）、本月還差、最近三個整月的平均、照這個速度哪個月存到、25／50／75／100% 四個里程碑、狀態 `GoalStanding`（跟得上、落後、過了期限、不設期限、已存到、已結束）。`GoalsMonth` 把全部目標合起來：本月要存、已撥、還差、排列順序。
- `model/`：`GoalsBook` 是頁面讀寫帳本的窄介面（撥入、刪一筆、結束、刪除，各自交回復原），由 App 實作；`GoalWords` 是模組的全部用詞和可以選的圖示。
- `feature/`：清單 `GoalsPage`、單一目標 `GoalPage`、表單 `editGoal`；`GoalsModule.install` 把兩頁與「更多」的按鈕加到 `ShellPoints`。

判斷落後只看**到上個月底為止**：這個月還沒存的，月底以前都不算落後。

## 對外入口

程式都在 `lib/src/`（`calc/`、`model/`、`feature/`）；模組外只 import 下面的入口檔（[ADR-0016](../../docs/adr/0016-module-entry-files.md)），由 `package_dependencies_test` 守住。

| 入口 | 給誰 | 匯出（`lib/src/` 下） |
| --- | --- | --- |
| `lib/ledger_goals.dart` | App 的 `lib` | `calc/goal_plan.dart`、`calc/goals_month.dart`、`model/goals_book.dart`、`model/words.dart` |
| `lib/feature.dart` | App 的組裝點 `app/modules.dart` | `feature/goals_looks.dart`、`feature/goals_module.dart` |

## 不做什麼

- 不動帳戶餘額、不寫紀錄：目標只是把帳戶裡的錢分開記。目標裡的錢比帳戶裡的多時，頁面會提醒，不會擋。
- 不保存目標：`Goal`、`GoalPut` 型別與寫入規則 `goalIssues` 在 `ledger_entries`，寫入走 App 的 `GoalCommands`。
- 只有新台幣。
