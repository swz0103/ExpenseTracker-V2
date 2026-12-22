# ledger_loans

> 借貸模組（Flutter 套件）：貸款的每月付款與利息、利率怎麼讀、代墊給別人的錢走到哪裡，以及「代墊與借貸」、已結清的人、單一對象、單一貸款四種頁面。依賴 `core`、`design`、`kernel`、`shell`、`ledger_entries`、`ledger_accounts`，不依賴其他模組。

## 做什麼

- `calc/loan_plan.dart`：攤還表 `loanSchedule`、`loanPlan`（本息平均、本金平均、只繳利息；每期利息各自四捨五入，[D4](../../docs/decisions.md#d4)）。
- `calc/loan_count.dart`、`calc/loan_progress.dart`：已繳期數與預繳（[D151](../../docs/decisions.md#d151) 的一條規則）、還欠多少、下次哪一天還（`nextPaymentDay`）、之後每月約多少（還沒填已繳期數時，照原借金額的月付計，不知道期數就不預填第幾期）、提前還本金後縮短年限或降低月付金（[D145](../../docs/decisions.md#d145)）。
- `calc/advance.dart`：代墊的狀態（未還、部分還、已結清）與等了幾天。
- `model/rate.dart`：`readRate` 讀利率，讀不懂或超過 100% 拒絕、不可為負（[D116](../../docs/decisions.md#d116)、[D118](../../docs/decisions.md#d118)）；`DebtsReads` 是頁面讀帳本的窄介面，由 App 實作；`LoansWords` 是用詞。
- `feature/`：代墊與借貸頁（一人一列，直接「收回」；「＋幫某人付錢」）、已結清的人、對象頁、貸款頁；貸款卡與貸款頁的每一行字（每月約、已繳期數、下次還款）都由 `LoanReading` 寫；`LoansLooks` 是 App 給的樣子與動作（帳戶的操作按鈕、新增對象）；`LoansModule.install` 加頁面、「更多」的按鈕、貸款與應收帳戶的專屬頁，以及資產負債表的兩列（`sheetClaims`：貸款、代墊）。

## 對外入口

程式都在 `lib/src/`（`calc/`、`model/`、`feature/`）；模組外只 import 下面的入口檔（[ADR-0016](../../docs/adr/0016-module-entry-files.md)），由 `package_dependencies_test` 守住。

| 入口 | 給誰 | 匯出（`lib/src/` 下） |
| --- | --- | --- |
| `lib/ledger_loans.dart` | App 的 `lib` | `calc/loan_plan.dart`、`calc/loan_progress.dart`、`model/debts_reads.dart`、`model/rate.dart`、`model/words.dart` |
| `lib/feature.dart` | App 的組裝點 `app/modules.dart` | `feature/loans_module.dart`、`feature/loans_looks.dart` |
| `lib/testing.dart` | 模組外的測試（App 的 `lib` 不用） | `feature/loan_reading.dart` |

## 不做什麼

- 貸款條件的型別在 `ledger_accounts`（App 依帳戶 id 保存）；記還款在 App 的記一筆。
