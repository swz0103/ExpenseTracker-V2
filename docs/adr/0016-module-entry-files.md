# ADR-0016：模組的公開面只剩入口檔，內部放 `lib/src`

- 狀態：採用（2026-12-17，ARC-05；七個模組都已搬完）
- 相關：ADR-0001（套件分層）、ADR-0003（分層規則由測試守住）、[D132](../decisions.md#d132)（模組能列哪些套件）；現況在 [模組怎麼接上 App](../architecture/modules.md#一個模組的樣子)

## 背景

第四版審查 ARC-05：模組（`modules/*`）沒有 `lib/src` 邊界。

- 整個 `lib/` 都能被 import：`import_export` 可 import 的程式庫 17 個、公開宣告 111 個；App 的 `lib` 直接 import 模組的 `calc/` 與 `model/`。
- 任何內部檔改名、搬資料夾，都可能是 App 的破壞性變更。
- 「只經擴充點取用」只對 `feature/` 成立；其餘靠 `package_dependencies_test` 的 `moduleSurface` 表列出 App 用到的每個檔，表會跟著 App 長。
- `infrastructure/` 的三個套件早就是 `lib/src` 加匯出檔；只有模組不是。

## 決策

1. **每個模組的 `lib/` 只放入口檔與 `src/`。** 原來 `lib/` 下的 `calc/`、`model/`、`feature/` 原樣搬進 `lib/src/`（資料夾分工與規則不變）。入口檔只有 `export`，不寫程式。
2. **入口檔最多三個，各有對象：**

   | 入口 | 對象 | 內容 | 守住的規則 |
   | --- | --- | --- | --- |
   | `lib/<套件名>.dart`（例：`ledger_budgets.dart`） | App 的 `lib`（功能、`app/` 的讀取實作） | 讀取介面、值型別、App 要的計算、用詞 | 不帶畫面：列在 `platform_free_test` |
   | `lib/feature.dart` | 組裝點 `lib/src/app/modules.dart` | `install` 與 App 給的樣子（`*Looks`） | App 的 `lib` 只有組裝點能 import 它 |
   | `lib/testing.dart` | 模組外的測試（App 的情境、效能、基準測試） | 測試要直接驗證、但 App 的 `lib` 不用的計算與頁面 | App 的 `lib` 不能 import 它 |

3. **誰怎麼引用：**
   - App 的 `lib`：只 import `<套件名>.dart`，組裝點另 import `feature.dart`。
   - App 的測試：三個入口都可以，不能 import `src/`。
   - 其他模組：不能列別的模組（D132，不變）。
   - 共用套件（`packages/*`、`infrastructure/*`）：不能列模組（不變）。
   - 模組自己的 `lib` 與 `test`：照舊直接 import 自己的 `package:<套件名>/src/...`，單元測試測內部檔。
4. **守住的規則**（`tooling/architecture_checks/test/package_dependencies_test.dart`）：
   - 模組外任何 Dart 檔（App、套件、其他模組、工具）寫 `package:<模組>/` 時，只能接入口檔名；寫到 `src/` 或其他路徑就失敗。
   - `moduleSurface` 表改成只列 App 的 `lib` 用到的入口；只會變短。
   - 每個模組的 `lib/` 只有入口檔與 `src/`，入口檔只有 `export`。
   - `feature.dart` 只在組裝點出現；`testing.dart` 不出現在 App 的 `lib`。
   - 另外 `flutter_lints` 的 `implementation_imports` 也會擋模組外 import `src/`。
5. **要加大公開面，就是改入口檔。** 新增一行 `export` 是對模組對外面的決定，在 PR 裡看得見。

## 為什麼這樣分

- **三個入口而不是一個：** 一個入口會把頁面（Flutter）、組裝用的 `install` 與只給測試的計算都交給 App 的每個檔。
  - 主入口不帶畫面，App 的功能層拿不到模組的頁面，「頁面只經擴充點」由入口本身保證，不靠 regex 找 `feature/`。
  - 測試入口讓 App 的情境測試繼續驗證模組的計算（例：信用卡帳單 `CardSummary` 對整本帳），又不讓 App 的 `lib` 開始依賴它們。
- **入口整檔 `export`，不逐一 `show`：** 這一步只畫邊界，行為與名稱完全不變。之後模組有第二個使用者、或要抽成獨立套件時，再把入口收窄成 `show` 清單。
- **規則不變，只換路徑：** A4（純計算）、B7／B9（用詞檔）、C1（每個檔有測試）、`platform_free_test` 都照原本的資料夾，只是多了 `src/`。C1 只看 `lib/src/`：入口檔只有 `export`，沒有可測的東西，和 `packages/core` 的規則一樣。

## 怎麼搬

- 一個模組一個 commit，行為不變。
- 搬檔用 App 的 `apps/expense_tracker/tool/move.py`（`git mv`，歷史跟著檔走），套件前綴換成模組的 `package:<套件名>/`，模組內的 import 由它改寫。
- 模組外的 import 改成入口；其他寫到路徑的地方跟著改：規則設定、`owners.yaml`、`baseline.json`、變異測試錨點、文件。
- `apps/expense_tracker/test/baseline/` 的四個測試（預算、匯入、發票、貸款）只有 import 行改成入口，記錄的行為一字未改；依 CONTRIBUTING 的規則，這類改動在 commit 訊息寫 `Baseline-Change:` 說明。
- 搬的過程中規則同時認得新舊兩種位置；七個都搬完後拿掉舊的位置。

## 後果

- App 的 `lib` 碰模組的地方，從 `moduleSurface` 表上的 37 個程式庫變成每個模組兩個入口（主入口、組裝點的 `feature.dart`）；模組內部檔可以自由改名、拆檔。
- 模組外的測試多一個要維護的入口（`testing.dart`）；它不是 App 的依賴，可以隨測試增減。
- 新模組照同樣的樣子建：`lib/<套件名>.dart`、`lib/feature.dart`、`lib/src/{calc,model,feature}`。
