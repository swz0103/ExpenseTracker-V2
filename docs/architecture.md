# 架構

> 程式分成哪些套件與模組、App 內怎麼分層，以及各部分的細節頁在哪裡。每條依賴規則都由測試守住，見最後一節。

## 模組

```mermaid
flowchart TB
  app["apps/expense_tracker<br/>畫面與帳本"]
  vault["infrastructure/vault<br/>金鑰、開帳、加密備份"]
  storage["infrastructure/storage<br/>SQLCipher，一筆一列 JSON"]
  market["infrastructure/market<br/>收盤價、匯率"]
  domain["packages/domain<br/>純計算：成本、費稅、帳期、CSV、發票"]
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

這張圖就是各 `pubspec.yaml` 的 path 相依，一條不多一條不少：`module_graph_test` 從 pubspec 推出每條邊與圖比對，加一個套件或一條相依就要畫上。

- `packages/*` 是純 Dart、不碰平台；例外是 `packages/shell`（畫面的擴充點）與 `packages/design`（設計系統），兩者是 Flutter 套件。
- 不需要帳本狀態的計算一律放 `packages/domain`，App 只呼叫。
- `modules/*` 是功能模組，各自是一個 Flutter 套件：頁面只經擴充點接上 App，App 的其餘部分只 import 模組的入口檔，內部在 `lib/src/`（[ADR-0016](adr/0016-module-entry-files.md)）；怎麼接見 [模組怎麼接上 App](architecture/modules.md)。
- 誰可以列誰由 `tooling/architecture_checks/test/package_dependencies_test.dart` 的表決定；模組不能列別的模組（[D132](decisions.md#d132)）。
- 套件不碰平台、各 lockfile 版本一致，也由 `tooling/architecture_checks` 檢查。

## 細節頁

| 頁 | 寫什麼 |
| --- | --- |
| [模組怎麼接上 App](architecture/modules.md) | 模組的資料夾與相依、怎麼讀帳本、安裝與擴充點、各模組搬了什麼、還留在 App 的 |
| [帳本](architecture/ledger.md) | `core/ledger` 的分層、一筆寫入與一次讀取怎麼走、舊形狀紀錄的檢查、舊版分錄的清除、帳本在記憶體裡、最近刪除的計時 |
| [匯入](architecture/import.md) | CSV 的每一行怎麼對應帳本、怎麼找帳戶、分隔字、沒有類型的檔案 |
| [資料、金鑰與備份](architecture/storage.md) | 資料格式與升級、加密與備份、外部資料的來源 |
| [Android](android.md) | 平台那一側：權限、背景工作、建置與發布 |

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

| core 部分 | 內容 | 可以用 |
| --- | --- | --- |
| `formatting/` | `JsonFields`；純函式 | — |
| `time/` | `AppClock`：讀時間的唯一地方 | — |
| `diagnostics/` | `ErrorLog`（去識別化、堆疊、批次寫入）、`UnhandledErrors`（未處理錯誤）、`ErrorSteps`、`PerformanceMonitor` | time |
| `charts/` | 圖表 | formatting |
| `ledger/` | 帳本，見 [帳本](architecture/ledger.md)；Flutter 只用 `foundation`（[ADR-0012](adr/0012-ledger-stays-in-the-app.md)） | formatting、diagnostics、time |
| `platform/` | 偏好設定、背景同步工作、開帳、隱私 | ledger、formatting、diagnostics、time |
| `messages/` | 告訴使用者的帳本數值與問題，以及手機回覆的結果（掃描、檢查更新） | ledger、formatting、platform |
| `navigation/` | `Nav`、`AppRoute`、`AppRoutes`（設定頁可帶搜尋到的 `SettingTopic`） | ledger、platform、formatting |
| `widgets/` | 認得帳本的共用元件：紀錄列、選擇器、計算機 | 以上全部 |

這張表的唯一來源是 `apps/expense_tracker/test/support/layout.dart`（`coreParts`），`layers_test` 照它檢查。

**功能**（`features/<功能>/`）：

- `model/` 是資料與計算：不碰畫面，只拿帳本中用到的部分（[ADR-0013](adr/0013-models-take-what-they-use.md)）。
- `forms/` 是表單與面板，別的功能可以打開。
- `ui/` 是頁面，只給自己和 `app/` 用。
- 功能之間不能互相需要（含間接）。

**設計系統**是 App 之外的套件 `packages/design`：

- 內容：顏色 `AppColors`、字級、圖示、動態、面板、對話框、`Findable`、`EditGuard`；`display/` 寫金額與日期；`words/` 是共用用詞（`Words`、`DoneWords`、`ProgressWords`）與設定的搜尋項目 `SettingTopic`。
- 它不知道帳本，模組的畫面也用它。它只列 `packages/core`；`packages/shell` 建在它上面，不是反過來（`package_dependencies_test` 檢查它一路往下都碰不到 `kernel`、`shell` 或 `packages/ledger/*`）。
- 模型只能用它不畫東西的部分：`display/` 與 `words/`。
- 畫面規則（B 家族、設計語法、對話框與色碼的禁令）也看這個套件與模組的 `lib/`，見 [design.md](design.md)。

**狀態的樣子**（每種狀態的用詞、顏色、圖示與朗讀）在 `lib/design_system/display/status.dart`，在 `lib/src` 之外：它要預算模組的 `budgetStatus`，而 core 不能 import 模組，所以由功能與 `app/` 引用。用詞本身在 `packages/design/lib/words/status_words.dart`。

**導覽**：

- 每頁是一個 `AppRoute`，`Nav.open` 打開，`app/shell.dart` 決定畫哪頁，返回跟著 `AppRoute.parent`。
- 整頁工作（排序、匯入）用 `openFullScreen`（`packages/design/lib/feedback.dart`），是全 App 唯一自己推路由的地方。
- 表單用底部面板 `showSheet`，選擇器用中間面板 `showPanel`。

## 由測試守住的規則

| 規則 | 在哪 |
| --- | --- |
| core 各部分、功能之間、帳本內部的依賴方向；core 不 import 模組套件（經由 App 的 `lib/design_system/` 間接也不行，沒有例外清單）；只有 `openFullScreen` 推路由；範例帳本只在 `app/demo/` | `apps/expense_tracker/test/rules/layers_test.dart` |
| 模型與帳本只用 Flutter 的 `foundation`；`persistence/` 不用 commands；App 的檔案超過 600 行要在檔頭寫明原因，寫了原因的檔案不能再變長 | `layers_test` |
| App、每個模組與每個套件的 `lib/` 都不位移 32 位以上、不用超過 32 位的遮罩（網頁版的位元運算只有 32 位；例外寫 `Exception to web bits:`） | `layers_test` |
| 套件與模組之間誰可以列誰、模組外只 import 入口檔、App 能用模組的哪些入口（`moduleSurface`，只准變短） | `tooling/architecture_checks/test/package_dependencies_test.dart` |
| 模組圖就是 pubspec 的相依 | `tooling/architecture_checks/test/module_graph_test.dart` |
| 架構規則（A、B、C、D、E 家族）：每個檔案幾處違規記在基線，只准變少；函式超過 80 行是規則 D3 | `tooling/rules`（`dart run tooling/rules/bin/check.dart`，基線 `tooling/rules/baseline.json`，見 [它的 README](../tooling/rules/README.md)） |
| 色碼、字級數字、轉型、依賴整本帳本的檔數（模型為 0） | `tooling/architecture_checks/test/app_syntax_test.dart` |
| 設計系統：按鈕、退場元件、字級縮放、圓角與間距、動畫、共用詞 | `tooling/architecture_checks/test/app_design_syntax_test.dart` |
| 每頁 48 dp、有名稱、念成按鈕就按得下；文字 4.5:1；200% 字級不溢出 | `test/rules/accessibility_test.dart`（400 dp）、`layout_*_test.dart`（320／360 dp 的 100% 那輪同時檢查點擊範圍與對比） |
| 捕捉的錯誤要記錄或說明；訊息不含原始例外與帳本資料 | `test/rules/error_rules_test.dart` |
| 同一件事全 App 同一個說法（用詞表） | `test/rules/glossary_rules_test.dart` |
| `Ledger` 的直接成員不超過 [ADR-0008](adr/0008-ledger-aggregates.md) 列的那些 | `test/rules/ledger_members_test.dart` |
| 從未被測試執行的類別與函式只准變少 | `tooling/architecture_checks/bin/declaration_coverage.dart`（CI） |
| 每個套件的行覆蓋率不低於 `tooling/coverage_floors.json`；沒有任何測試載入的 `lib/` 檔案以 0 計入並列出 | `tooling/architecture_checks/bin/check_coverage.dart`（CI） |
| 被排除在分析之外的路徑都有 PR 檢查 | `exclusions_test` |
| 程式的工作流程（整合驗證、Android 建置、網頁預覽）的 `paths` 涵蓋磁碟上每個有套件的頂層資料夾 | `tooling/architecture_checks/test/workflow_paths_test.dart` |
| 文件的相對連結、`#` 標題錨點、摘要行、反引號裡的 repo 路徑都存在；段落不超過 400 字 | `tooling/docs/check_docs.py`（`.github/workflows/docs.yml`） |

規則的違規總數（B9、D3 的基線等）不寫在這裡：CI 每次量出來寫在摘要（`tooling/architecture_checks/bin/status.dart`）。
