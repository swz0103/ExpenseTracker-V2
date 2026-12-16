# ledger_reports

> 報表模組（Flutter 套件）：一段期間的收入、各分類支出、各段走勢、淨資產、習慣與預定紀錄，兩段期間並排比較，以及「財務報表」頁和它在「更多」上的按鈕。依賴 `core`、`design`、`kernel`、`shell`、`ledger_entries`，不依賴其他模組。

## 做什麼

- `calc/report_period.dart`：期間 `ReportPeriod`（月、季、年、自訂）與圖上的每一段。
- `calc/report.dart`、`calc/period_tally.dart`：`Report` 由 App 每月記住的合計 `PeriodTally` 加總而成（存一筆只重算那個月）；分類方塊 `ReportShare`，「其他」有自己的身分，不與名為「其他」的分類混在一起（[D53](../../docs/decisions.md#d53)）。
- `calc/comparison.dart`：兩段期間逐分類比較 `compare`。
- `model/`：`ReportSource`、`ReportReads` 是報表讀帳本的窄介面，由 App 實作；`ReportWords` 是用詞。
- `feature/`：報表頁、收支長條圖、分類方塊、比較、習慣；`ReportsModule.install` 加頁面與「更多」的按鈕。

## 對外入口

| 入口 | 內容 |
| --- | --- |
| `feature/reports_module.dart` | `ReportsModule.install`、`ReportsPages.reports` |
| `calc/report.dart`、`calc/comparison.dart` | 報表與比較的數字 |

## 不做什麼

- 預定紀錄（未來日期）到日期才計入（[D25](../../docs/decisions.md#d25)、[D71](../../docs/decisions.md#d71)），判斷在 App；淨資產的算法在 App 的帳本，報表只讀結果。
