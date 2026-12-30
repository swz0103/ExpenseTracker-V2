# ledger_loans

> 借貸模組（Flutter 套件）：貸款的每月付款與利息、利率怎麼讀、代墊給別人的錢走到哪裡，以及「代墊與借貸」、已結清的人、單一對象、單一貸款四種頁面。依賴 `core`、`design`、`kernel`、`shell`、`ledger_entries`、`ledger_accounts`，不依賴其他模組。

## 做什麼

- `calc/`：`loan_plan.dart` 是攤還表（本息平均、本金平均、只繳利息）；`loan_count.dart` 與 `loan_progress.dart` 算已繳期數、還欠多少、下次哪一天還；`advance.dart` 是代墊的狀態（未還、部分還、已結清）與等了幾天。
- `model/`：`readRate` 讀利率；`DebtsReads` 是讀帳本的窄介面，由 App 實作；`LoansWords` 是用詞。
- `feature/`：代墊與借貸頁、已結清的人、對象頁、貸款頁，後兩者是應收與貸款帳戶的專屬頁。貸款的每一行字都由 `LoanReading` 寫。

## 規則

- 每期利息各自四捨五入。已繳期數與預繳只有一條規則（`loan_count.dart`）。
- 還沒填已繳期數時，每月約多少照原借金額算，也不預填第幾期。
- 提前還本金後，可以縮短年限或降低月付金。
- 利率讀不懂、為負或超過 100% 就拒絕。

## 不做什麼

- 不保存貸款條件：型別 `LoanTerms` 在 `ledger_accounts`，App 依帳戶 id 保存；記還款在 App 的記一筆。
