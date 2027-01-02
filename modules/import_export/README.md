# ledger_import_export

> 匯入匯出模組（Flutter 套件）：讀檔案的每一行（欄位、「支出」的正負號習慣、重複判斷）、財政部電子發票與發票 QR Code、匯出的順序與格式，以及「匯入與匯出」頁。依賴 `core`、`design`、`domain`、`kernel`、`shell`、`ledger_entries`、`ledger_accounts`，不依賴其他模組。

## 做什麼

- 匯出：`exportEntries`、`exportOf`、`writeExport`、`toCsv`；範圍 `ExportSpan`（本月、今年、全部、自訂）。
- 匯入：`importCsv` 讀成預覽用的 `Import`，長檔用 `importCsvApart` 在背景 isolate 讀。
- 電子發票：財政部 CSV `importInvoices`、紙本發票的兩個 QR Code `InvoiceQr`、商家的預設分類 `guessCategory`。
- `model/`：`ImportBook`、`ImportReads`、`ImportWrites`、`ImportFiles` 是讀寫帳本與檔案的窄介面，由 App 實作；`words.dart` 是用詞。
- `feature/`：匯入頁三步 `ImportSteps`（選檔案、核對、匯入）與設定裡的「匯入與匯出」卡。

## 規則

- 匯出帶帳戶編號，再匯入時認得同名帳戶；貸款還到第幾期、對方還的是哪一筆、手續費的分類、股票的成交價，以及名稱看不出的帳戶種類，有用到才寫成欄位；檔案以 UTF-8 寫，Excel 打得開。
- 日期讀得懂西元與民國年；「支出」是正是負由 `SpendingSigns` 判斷，預覽時可以換一種讀法。
- 對不上的帳戶會問（`ImportAccounts`）；像是記過的由 `SameEntries` 標出來。
- 紙本發票右邊的 QR Code 讀不到時用左邊。買方有統編的寫進備註，對獎時不列（營業人不能領獎）。
- 帳戶的期初、卡片結帳日與貸款條件不在 CSV 裡，屬於備份。

## 不做什麼

- 不直接寫帳本：匯入的紀錄交給 App 的寫入指令驗證後才存。
