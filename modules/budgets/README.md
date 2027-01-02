# ledger_budgets

> 預算模組（Flutter 套件）：預算是什麼、哪些支出算進去、這個月走到哪裡、月底會到哪裡，以及「預算管理」頁和它在「更多」上的按鈕。依賴 `core`、`design`、`kernel`、`shell`、`ledger_entries`、`ledger_accounts`，不依賴其他模組。

## 做什麼

- `calc/`：`BudgetMonth` 是一個月的預算（總預算，與分類、標籤、投資買進各自的 `BudgetLine`）；`BudgetService` 算已花、結轉、每天可以花、月底預估；`budgetStatus` 說未超、接近提醒比例或超支。
- `model/`：`BudgetBook` 是頁面讀寫帳本的窄介面，由 App 實作；`BudgetWords` 是用詞。
- `feature/`：預算管理頁、月份選擇、預算表單（`editBudget`）、進度卡。

## 規則

- 預算只有一種算法：預算頁、首頁、提醒、桌面小工具都讀 `BudgetService`。
- 總預算可以不算某些分類（`Category.outsideBudget`，連同子分類），例如投資；它們自己的額度照樣算。改了以後每個月都照新的算，支出與報表不變。封存的分類照樣不算，編輯裡列在「已封存」，可以加回來。
- 「投資買進」（`allInvesting`）算當月買進的錢加手續費（`Entry.invested`）；賣出不扣回，過往投資不算。總預算預設不算它，`Budget.investing` 打開才算；月底預估不按天數放大買進。
- 各項額度加起來比總預算多多少看 `BudgetService.overAllotted`：上層分類有額度時子分類不重複算，標籤與不算進總預算的不算。
- 分類的預算含子分類；轉帳手續費算支出；對帳調整、買賣股票與它的手續費不算支出。
- 超支以金額判斷，不以取整後的百分比；退款不會觸發超支提醒。
- 月底預估只照本月實際的速度，最低是 0。額度改變只影響當月起。

## 不做什麼

- 不保存預算：`Budget` 型別在 `ledger_entries`，寫入走 App 的指令。
