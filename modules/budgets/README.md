# ledger_budgets

> 預算模組（Flutter 套件）：預算是什麼、哪些支出算進去、這個月走到哪裡、月底會到哪裡，以及「預算管理」頁和它在「更多」上的按鈕。依賴 `core`、`design`、`kernel`、`shell`、`ledger_entries`、`ledger_accounts`，不依賴其他模組。

## 做什麼

- `calc/`：一個月的預算 `BudgetMonth`（總預算、各分類與標籤的預算 `BudgetLine`，範圍 `BudgetScope`，分類一律含子分類，[D54](../../docs/decisions.md#d54)）；`BudgetService` 算已花、每天可以花、月底預估（只依本月實際的速度、下限 0，[D64](../../docs/decisions.md#d64)、[D96](../../docs/decisions.md#d96)）；狀態 `budgetStatus`（未超、接近提醒比例、超支，以金額判斷不以取整後的百分比）。
- `model/`：`BudgetBook` 是頁面讀寫帳本的窄介面（可設預算的分類與標籤、設定或移除預算），由 App 實作；`BudgetWords` 是模組的全部用詞。
- `feature/`：預算管理頁、月份選擇、預算表單（`editBudget`）、進度卡；`BudgetsModule.install` 把頁面與「更多」的按鈕加到 `ShellPoints`。

## 對外入口

程式都在 `lib/src/`（`calc/`、`model/`、`feature/`）；模組外只 import 下面的入口檔（[ADR-0016](../../docs/adr/0016-module-entry-files.md)），由 `package_dependencies_test` 守住。

| 入口 | 給誰 | 匯出（`lib/src/` 下） |
| --- | --- | --- |
| `lib/ledger_budgets.dart` | App 的 `lib` | `calc/budget_service.dart`、`calc/budget_status.dart`、`model/budget_book.dart`、`model/words.dart` |
| `lib/feature.dart` | App 的組裝點 `app/modules.dart` | `feature/budgets_book.dart`、`feature/budgets_module.dart` |
| `lib/testing.dart` | 模組外的測試（App 的 `lib` 不用） | `calc/budget_month.dart` |

## 不做什麼

- 不保存預算：`Budget` 型別在 `ledger_entries`，寫入走 App 的指令；額度改變只影響當月起（[D128](../../docs/decisions.md#d128)）。
