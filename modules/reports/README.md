# ledger_reports

> 報表模組（Flutter 套件）：一段期間的收入、各分類支出、各段走勢、淨資產、習慣與預定紀錄，兩段期間並排比較，以及「財務報表」頁和它在「更多」上的按鈕。依賴 `core`、`design`、`kernel`、`shell`、`ledger_entries`，不依賴其他模組。

## 做什麼

- `calc/report_period.dart`：期間 `ReportPeriod`（月、季、年、自訂）與圖上的每一段。
- `calc/report.dart`、`calc/period_tally.dart`：`Report` 由 App 每月記住的合計 `PeriodTally` 加總而成（存一筆只重算那個月）；每個分類一份 `ReportShare`，「其他」有自己的身分，不與名為「其他」的分類混在一起（[D53](../../docs/decisions.md#d53)）。
- `calc/comparison.dart`：兩段期間逐分類比較 `compare`。
- `model/`：`ReportSource`、`ReportReads` 是報表讀帳本的窄介面，由 App 實作；`ReportWords` 是用詞。
- `feature/`：報表頁的四個分頁：收支（長條圖）、分類（泡泡，大小照金額；下面是比去年多最多的與每個月的走勢）、比較、習慣；`ReportsModule.install` 加頁面與「更多」的按鈕。

## 對外入口

程式都在 `lib/src/`（`calc/`、`model/`、`feature/`）；模組外只 import 下面的入口檔（[ADR-0016](../../docs/adr/0016-module-entry-files.md)），由 `package_dependencies_test` 守住。

| 入口 | 給誰 | 匯出（`lib/src/` 下） |
| --- | --- | --- |
| `lib/ledger_reports.dart` | App 的 `lib` | `calc/period_tally.dart`、`model/report_reads.dart` |
| `lib/feature.dart` | App 的組裝點 `app/modules.dart` | `feature/report_book.dart`、`feature/reports_module.dart` |
| `lib/testing.dart` | 模組外的測試（App 的 `lib` 不用） | `calc/comparison.dart`、`calc/report.dart`、`calc/report_period.dart`、`feature/category_bubbles.dart`、`feature/category_trends.dart`、`feature/report_blocks.dart`、`feature/reports.dart` |

## 不做什麼

- 預定紀錄（未來日期）到日期才計入（[D25](../../docs/decisions.md#d25)、[D71](../../docs/decisions.md#d71)），判斷在 App；淨資產的算法在 App 的帳本，報表只讀結果。
