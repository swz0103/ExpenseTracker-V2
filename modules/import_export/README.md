# ledger_import_export

> 匯入匯出模組（Flutter 套件）：讀檔案的每一行（欄位、「支出」的正負號習慣、重複判斷）、財政部電子發票與發票 QR Code、匯出的順序與格式，以及「匯入與匯出」頁。依賴 `core`、`design`、`domain`、`kernel`、`shell`、`ledger_entries`、`ledger_accounts`，不依賴其他模組。

## 做什麼

- 匯出：`exportEntries`、`exportOf`、`writeExport`、`toCsv`（Excel 以 UTF-8 打開；帶帳戶編號，再匯入時認得同名帳戶）；範圍 `ExportSpan`（本月、今年、全部、自訂）。
- 匯入：`importCsv`／`importCsvApart` 讀成 `Import`（預覽用，可 `readOtherWay` 換一種解讀）；帳戶的對應與要問的題目 `ImportAccounts`；日期的西元與民國年（[D93](../../docs/decisions.md#d93)）；正負號判斷 `SpendingSigns`（[D139](../../docs/decisions.md#d139)、[D140](../../docs/decisions.md#d140)、[D147](../../docs/decisions.md#d147)、[D148](../../docs/decisions.md#d148)、[D155](../../docs/decisions.md#d155)）；重複判斷 `SameEntries`（每月建一次索引）。
- 電子發票：財政部 CSV `importInvoices`／`importInvoicesApart`（長檔在背景 isolate 讀）、紙本發票左右兩個 QR Code `InvoiceQr`（右邊讀不到時用左邊，[D30](../../docs/decisions.md#d30)）、商家的預設分類 `guessCategory`。
- `model/`：`ImportBook`、`ImportReads`、`ImportWrites`、`ImportFiles` 是模組讀寫帳本與檔案的窄介面，由 App 實作；`words.dart` 是用詞。
- `feature/`：匯入頁三步（選檔案、核對、匯入，`ImportSteps`）、設定裡的「匯入與匯出」卡；`ImportExportModule.install` 加到 `ShellPoints.settings`。

## 對外入口

程式都在 `lib/src/`（`calc/`、`model/`、`feature/`）；模組外只 import 下面的入口檔（[ADR-0016](../../docs/adr/0016-module-entry-files.md)），由 `package_dependencies_test` 守住。

| 入口 | 給誰 | 匯出（`lib/src/` 下） |
| --- | --- | --- |
| `lib/ledger_import_export.dart` | App 的 `lib` | `calc/export_file.dart`、`calc/import_file.dart`、`calc/invoice_qr.dart`、`calc/invoices.dart`、`model/import_book.dart`、`model/import_reads.dart`、`model/words.dart` |
| `lib/feature.dart` | App 的組裝點 `app/modules.dart` | `feature/import_export_module.dart`、`feature/import_looks.dart` |
| `lib/testing.dart` | 模組外的測試（App 的 `lib` 不用） | `calc/import.dart`、`feature/import_account_choices.dart` |

## 不做什麼

- 不直接寫帳本：匯入的紀錄交給 App 的寫入指令驗證後才存；帳戶的期初與卡片結帳日不在 CSV 裡，屬於備份（[D138](../../docs/decisions.md#d138)）。
