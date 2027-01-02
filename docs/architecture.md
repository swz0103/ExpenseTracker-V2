# 架構

> 程式分成哪些套件、App 內怎麼分層、哪些規則由測試守住，以及各部分的細節在哪一頁。

## 模組

```mermaid
flowchart TB
  app["apps/expense_tracker<br/>畫面與帳本"]
  vault["infrastructure/vault<br/>金鑰、開帳、加密備份"]
  storage["infrastructure/storage<br/>SQLCipher，一筆一列 JSON"]
  market["infrastructure/market<br/>收盤價、匯率"]
  domain["packages/domain<br/>純計算：成本、費稅、帳期、CSV、發票、PDF"]
  shell["packages/shell<br/>畫面的擴充點"]
  design["packages/design<br/>設計系統：顏色、字級、元件、金額與日期的寫法、共用用詞"]
  loans["modules/loans<br/>貸款與代墊模組"]
  reports["modules/reports<br/>報表模組"]
  budgets["modules/budgets<br/>預算模組"]
  goals["modules/goals<br/>存錢目標模組"]
  recap["modules/recap<br/>月結回顧模組"]
  lottery["modules/lottery<br/>發票對獎模組"]
  rates["modules/rates<br/>匯率模組"]
  captures["modules/captures<br/>自動帶入模組"]
  recurring["modules/recurring<br/>定期交易模組"]
  cards["modules/cards<br/>信用卡模組"]
  investments["modules/investments<br/>投資模組"]
  importexport["modules/import_export<br/>匯入匯出模組"]
  accounts["packages/ledger/accounts<br/>帳戶與分類"]
  entries["packages/ledger/entries<br/>紀錄的資料型別：交易、預算、定期、存錢目標"]
  tradecosts["packages/ledger/trade_costs<br/>交易的費稅"]
  kernel["packages/kernel<br/>模組的擴充點與擁有者"]
  core["packages/core<br/>金額、日期、匯率、ID、時鐘"]
  app --> vault & storage & market & domain & accounts & entries & tradecosts & kernel & core & shell & design & loans & reports & budgets & goals & recap & lottery & rates & captures & recurring & cards & investments & importexport
  design --> core
  loans --> kernel & shell & design & entries & accounts & core
  reports --> kernel & shell & design & entries & core
  budgets --> kernel & shell & design & accounts & entries & core
  goals --> kernel & shell & design & entries & core
  recap --> kernel & shell & design & entries & domain & core
  lottery --> kernel & shell & design & entries & core
  rates --> kernel & shell & design & core
  captures --> kernel & shell & design & entries & core & domain
  recurring --> kernel & shell & design & entries & core
  cards --> kernel & shell & design & accounts & domain & entries & core
  investments --> kernel & shell & design & domain & entries & core
  importexport --> kernel & shell & design & accounts & domain & entries & core
  shell --> kernel & design & entries
  vault --> storage
  accounts --> domain & entries & core
  entries --> tradecosts & core
  tradecosts --> core
  market --> core
  domain --> core
```

這張圖就是各 `pubspec.yaml` 的 path 相依，`module_graph_test` 逐條比對：加一個套件或一條相依就要畫上。

- `packages/*` 是純 Dart、不碰平台；例外是 Flutter 套件 `packages/shell` 與 `packages/design`。
- 不需要帳本狀態的計算放 `packages/domain`，App 只呼叫。
- `modules/*` 是功能模組，只經擴充點與入口檔接上 App，彼此不依賴。
- 誰可以依賴誰由 `package_dependencies_test` 的表決定。

## 細節頁

| 頁 | 寫什麼 |
| --- | --- |
| [模組怎麼接上 App](architecture/modules.md) | 模組的樣子、怎麼讀帳本、擴充點、App 那一側由誰接手 |
| [帳本](architecture/ledger.md) | 分層、一筆寫入與一次讀取、打開一本帳、最近刪除的計時 |
| [資料與外部來源](architecture/storage.md) | 資料放在哪裡、格式怎麼升級、收盤價與匯率從哪裡來 |
| [備份與還原](architecture/backup.md) | 備份到哪些地方、留哪幾份、背景備份、還原 |
| [備份檔的格式](architecture/backup-format.md) | 一份 `.etbk` 裡有什麼、怎麼不靠 App 打開 |
| [安全模型](architecture/security-model.md) | 擋誰、靠什麼、擋不住什麼 |
| [帳本裡的每一種紀錄](architecture/records.md) | 每種紀錄的欄位、型別、單位，從哪一版開始有 |
| [匯入](architecture/import.md) | CSV 的每一行怎麼對應帳本、怎麼找帳戶 |
| [Android](android.md) | 權限、App 內更新、通知、小工具、解鎖 |

每個套件與模組的資料夾裡另有自己的 README：做什麼、從哪裡進、不做什麼。

## App 內部分層

```mermaid
flowchart TB
  subgraph app["app/：組裝"]
    boot[bootstrap · shell · 設定與更多入口 · android 轉接 · demo 預覽]
  end
  subgraph features["features/：各功能，各分 model · forms · ui"]
    f[accounts backup captures categories debts entries import_export<br/>investments（行情） lock lottery overview rates recurring reminders<br/>search settings tags]
  end
  subgraph core["core/：共用"]
    widgets --> navigation & messages & platform & charts
    navigation --> platform --> ledger
    navigation --> formatting
    messages --> ledger
    charts --> formatting
    ledger --> diagnostics --> time
    ledger --> formatting
  end
  app --> features --> core
```

| `core/` 的部分 | 內容 |
| --- | --- |
| `formatting/` | `JsonFields` 等純函式 |
| `time/` | `AppClock`：讀時間的唯一地方 |
| `diagnostics/` | `ErrorLog`（去識別化的錯誤紀錄）、`UnhandledErrors`、`PerformanceMonitor` |
| `charts/` | 圖表 |
| `ledger/` | [帳本](architecture/ledger.md)；Flutter 只用 `foundation` |
| `platform/` | 偏好設定、背景同步工作、開帳、隱私 |
| `messages/` | 說給使用者聽的帳本數值與問題 |
| `navigation/` | `Nav`、`AppRoute`、`AppRoutes` |
| `widgets/` | 認得帳本的共用元件：紀錄列、選擇器、計算機 |

哪個部分可以用哪個，寫在 `apps/expense_tracker/test/support/layout.dart` 的 `coreParts`，`layers_test` 照它檢查。

**功能**（`features/<功能>/`）：`model/` 是資料與計算，不碰畫面；`forms/` 是表單與面板，別的功能可以打開；`ui/` 是頁面，只給自己和 `app/` 用。功能之間不能互相需要，間接也不行。

**設計系統**是 App 之外的套件 `packages/design`，不知道帳本，模組的畫面也用它（[design.md](design.md)）。狀態的樣子（用詞、顏色、圖示與朗讀）在 App 的 `lib/design_system/display/status.dart`，因為它要預算模組的 `budgetStatus`，而 `core/` 不能 import 模組。

**導覽**：每頁是一個 `AppRoute`，`Nav.open` 打開，`app/shell.dart` 決定畫哪頁，返回跟著 `AppRoute.parent`。整頁工作（排序、匯入）用 `openFullScreen`，表單用底部面板 `showSheet`，選擇器用中間面板 `showPanel`。

## 由測試守住的規則

| 規則 | 在哪 |
| --- | --- |
| App 各層與帳本內部的依賴方向；`core/` 不 import 模組；只有 `openFullScreen` 推路由；檔案超過 600 行要寫明原因、不能再變長；不位移 32 位以上（網頁版只有 32 位） | `apps/expense_tracker/test/rules/layers_test.dart` |
| 套件之間誰可以依賴誰、模組外只 import 入口檔、模組圖就是 pubspec 的相依 | `package_dependencies_test`、`module_graph_test` |
| 數字、時間、用詞、錯誤處理與函式長度：違規數記在基線，只准變少 | [`tooling/rules`](../tooling/rules/README.md) |
| 色碼、字級、按鈕、圓角與間距只能從設計系統拿 | `app_syntax_test`、`app_design_syntax_test` |
| 每頁的點擊範圍 48 dp、對比 4.5:1、讀屏名稱、200% 字級不溢出 | `test/rules/accessibility_test.dart`、`layout_*_test.dart` |
| 捕捉的錯誤要記錄或說明，訊息不含原始例外與帳本資料 | `test/rules/error_rules_test.dart` |
| 同一件事全 App 同一個說法 | `test/rules/glossary_rules_test.dart` |
| `Ledger` 的直接成員不超過列出的那些 | `test/rules/ledger_members_test.dart` |
| 每個套件的行覆蓋率不低於下限；從未被執行的宣告只准變少 | `tooling/coverage_floors.json`、`tooling/architecture_checks/` |
| 工作流程涵蓋每個有套件的資料夾；排除在分析之外的路徑都有檢查 | `workflow_paths_test`、`exclusions_test` |
| 文件的連結、錨點、程式名稱都存在，段落不超過 400 字 | `tooling/docs/check_docs.py` |

違規的總數不寫在這裡：CI 每次量出來寫在摘要。
