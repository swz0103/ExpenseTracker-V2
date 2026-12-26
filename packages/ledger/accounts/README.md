# ledger_accounts

> 帳戶是什麼（[D142b](../../../docs/decisions.md#d142b)）：App 保存的帳戶紀錄、分類與新帳本的起始分類、信用卡怎麼出帳，以及貸款條件。純 Dart，依賴 `core`、`domain`、`ledger_entries`，App 與各模組共用同一份。

## 做什麼

- `Account`：名稱、種類、幣別、期初、結帳日與繳款日、額度、卡號末四碼（只存四碼）、券商折扣等帳戶欄位；`copyWith` 的 `cleared`（`AccountOptional`）把選填欄位清回空的。
- `Category`：分類的名稱、圖示記號、顏色與上下層；新帳本的起始分類 `starterCategories`（範例帳本也用它）；貸款利息記在哪個支出分類（`interestCategoryNames`、`loanInterestAmong`，[D131](../../../docs/decisions.md#d131)）。
- `BillingPolicy`、`BillingDays`：信用卡的結帳日與繳款日、某一天落在哪一期、分期已出帳幾期；帳單、信用卡頁與帳戶頁都讀這一個規則。`ScheduleBilling` 是照帳戶的結帳日與繳款日算的那一個，`installmentAmounts` 是分期每一期多少。
- 帳戶怎麼排：「帳戶」頁的順序 `walletOrder`（自己拖過的照位置，其他依類型）、依類型重新排 `accountsByKind`、依餘額 `accountsByWorth`、依最近使用 `accountsByLastUse`。
- 貸款條件 `LoanTerms`（還款方式 `LoanRepay`、還款 `LoanPayment`、提前還款的選擇 `LoanPrepayChoice`、使用者填的已繳期數 `LoanAnchor`、每筆還款記的期數 `LoanMark`）與 `LoanStanding`：不放在帳戶上，由 App 依帳戶 id 保存、借貸模組讀取（[D142](../../../docs/decisions.md#d142)、[D144](../../../docs/decisions.md#d144)、[D145](../../../docs/decisions.md#d145)）。

## 對外入口

| 入口 | 內容 |
| --- | --- |
| `model.dart` | `Account`、`Category`、起始分類、`LoanTerms` 與相關型別、`LoanStanding` |
| `billing.dart` | `BillingPolicy`、`BillingDays` |
| `model/card_cycle.dart` | `ScheduleBilling`、`installmentAmounts` |
| `model/account_order.dart` | 帳戶的排列順序 |

## 不做什麼

- 不算餘額、不讀寫檔案；帳戶與分類的驗證在 `ledger_entries` 的 `accountIssues`。
