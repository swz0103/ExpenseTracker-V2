# ledger_recap

> 月結回顧模組（Flutter 套件）：把一個月算成最多五張故事卡（存下多少、最多花在、最常去、跟上月比、存錢目標），每張可以存成圖片、可以先藏金額。依賴 `core`、`design`、`kernel`、`shell`、`ledger_entries`，不依賴其他模組。

## 做什麼

- `calc/`：`MonthFlow` 把一個月的紀錄加總（收入、支出、各大分類、有記帳的日子），算法和報表的 `PeriodTally` 一樣，還沒到的「預定」不算。`recapOf` 從這個月與上個月做出要給的卡，每張是一種 `RecapStory`；`hasRecap` 只回答這個月有沒有東西可以回顧，首頁每次重畫都會問。
- `model/`：`RecapReads` 是讀帳本的窄介面，由 App 實作；`RecapGoal` 是月底當天的一個目標；`RecapWords` 是模組的全部用詞。
- `feature/`：頁面 `RecapPage`（左右滑或按箭頭換張）與五張卡；`RecapModule.install` 把頁面加到 `ShellPoints`。

沒有東西可說的卡不出現：沒有支出就沒有「最多花在」，沒有一家去過兩次就沒有「最常去」，上個月沒有支出就沒有「跟上月比」，沒有目標就沒有「存錢目標」。

## 對外入口

程式都在 `lib/src/`（`calc/`、`model/`、`feature/`）；模組外只 import 下面的入口檔（[ADR-0016](../../docs/adr/0016-module-entry-files.md)），由 `package_dependencies_test` 守住。

| 入口 | 給誰 | 匯出（`lib/src/` 下） |
| --- | --- | --- |
| `lib/ledger_recap.dart` | App 的 `lib` | `calc/recap.dart` 的 `hasRecap`、`model/recap_reads.dart`、`model/words.dart` |
| `lib/feature.dart` | App 的組裝點 `app/modules.dart` | `feature/recap_looks.dart`、`feature/recap_module.dart` |

## 不做什麼

- 不寫帳本，也不保存算出來的回顧：每次打開都從紀錄重算，補記的帳會算進去。
- 不重複報表裡已有的圓環與長條圖。
- 首頁上的入口不在這裡：`app/recap_row.dart` 每月 1～3 號顯示，按 ✕ 收起的月份存在 `OverviewSettings`。
