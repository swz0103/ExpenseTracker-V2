# ledger_recap

> 月結回顧模組（Flutter 套件）：把一個月算成最多五張故事卡（存下多少、最多花在、最常去、跟上月比、存錢目標），每張可以存成圖片、可以先藏金額。依賴 `core`、`design`、`kernel`、`shell`、`ledger_entries`，不依賴其他模組。

## 做什麼

- `calc/`：`MonthFlow` 把一個月的紀錄加總；`recapOf` 做出要給的卡，每張是一種 `RecapStory`；`hasRecap` 只回答這個月有沒有東西可以回顧，首頁每次重畫都會問。
- `model/`：`RecapReads` 是讀帳本的窄介面，由 App 實作；`RecapGoal` 是月底當天的一個目標；`RecapWords` 是用詞。
- `feature/`：頁面 `RecapPage`（左右滑或按箭頭換張）與五張卡。

## 規則

- 算法和報表的 `PeriodTally` 一樣，還沒到的「預定」不算；目標算到月底那天。
- 沒有東西可說的卡不出現：沒有一家去過兩次就沒有「最常去」，上個月沒有支出就沒有「跟上月比」，沒有目標就沒有「存錢目標」。
- 每次打開都從紀錄重算，不保存，所以補記的帳會算進去。

## 不做什麼

- 不重複報表裡已有的圓環與長條圖。
- 首頁上的入口在 App 的 `app/recap_row.dart`：每月 1～3 號顯示，按 ✕ 收起的月份存在 `OverviewSettings`。
