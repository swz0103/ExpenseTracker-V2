# ledger_reports

> 報表模組（Flutter 套件）：一段期間的收入、各分類支出、各段走勢、淨資產、習慣與預定紀錄，兩段期間並排比較，以及「財務報表」頁和它在「更多」上的按鈕。依賴 `core`、`design`、`kernel`、`shell`、`ledger_entries`，不依賴其他模組。

## 做什麼

- `calc/`：`ReportPeriod` 是期間（月、季、年、自訂）與圖上的每一段；`Report` 是一段期間的報表，每個分類一份 `ReportShare`；`compare` 逐分類比較兩段期間。
- `model/`：`ReportSource`、`ReportReads` 是讀帳本的窄介面，由 App 實作；`ReportWords` 是用詞。
- `feature/`：報表頁的四個分頁：收支（長條圖）、分類（泡泡，大小照金額）、比較、習慣。

## 規則

- 期間由每月的合計 `PeriodTally` 加總而成，存一筆只重算那個月。
- 「其他」有自己的身分，不與名為「其他」的分類混在一起。
- 預定紀錄到日期才計入。

## 不做什麼

- 不算每月的合計與淨資產：由 App 的帳本算好交過來。
