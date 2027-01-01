# 模組怎麼接上 App

> 功能模組（`modules/*`）長什麼樣、可以依賴誰、怎麼讀帳本、怎麼裝上 App，以及每個模組在 App 那一側由誰接手。某個模組自己做什麼，看它的 README。

## 一個模組的樣子

每個模組是一個 Flutter 套件，套件名是 `ledger_<名稱>`。

| 部分 | 內容 | 規則 |
| --- | --- | --- |
| `lib/src/calc/`、`lib/src/model/` | 純計算、讀帳本的窄介面、用詞（`words.dart`） | 不碰 Flutter、平台、時鐘 |
| `lib/src/feature/` | 頁面，與一個 `install`，把東西加到擴充點 | 中文只寫在用詞檔 |
| `lib/<套件名>.dart`、`lib/feature.dart`、`lib/testing.dart` | 入口檔，只有 `export`：給 App、給組裝點、給模組外的測試 | 模組外只能 import 入口檔 |
| `test/` | `lib/src/` 的每個檔都有測試；頁面用假的帳本測 | — |

**可以依賴**：`core`、`kernel`、`domain`、`shell`、`design`、`ledger_entries`、`ledger_accounts`。**不可以**：別的模組、`ledger_trade_costs`、`infrastructure/*` 與 App。

App 的 `core/` 也不 import 模組，間接也不行。兩邊都要用的型別放在共用套件：`Budget`、`Recurring`、`Goal` 在 `ledger_entries`，`Account`、`Category`、`LoanTerms` 在 `ledger_accounts`。

這些規則由 `package_dependencies_test` 與 `layers_test` 檢查；`moduleSurface` 列出 App 用到的入口檔，只准變短。

## 模組怎麼讀帳本

頁面拿到 `PageContext`（`packages/shell/lib/book.dart`），看不到帳本本身：

- `BookView`：窄的讀取面（帳戶、餘額、折合新台幣、紀錄、今天、隱藏金額、`watch`）。
- `BookEdits`：頁面能做的改動與 App 的流程（改名、刪除或封存、對帳）。
- `ShellNav`：返回、開模組頁、開記帳表單、看一筆紀錄。

模組另外要的數字在 `lib/src/model/` 宣告讀取介面，由 App 依自己的計算實作，一個數字一個出處。介面不宣告「今天」與「隱藏金額」，頁面從 `BookView` 讀。

圖示、計算機、被拒絕的說法等 App 才有的東西，由 App 經 `<模組>Looks` 交給模組。

## 安裝與擴充點

- `app/modules.dart` 的 `installModules` 逐個 `install`，是唯一寫出模組名稱的地方。拿掉一個模組就是拿掉它在這裡與 `pubspec.yaml` 的一行，紀錄還在。
- 擴充點是 `kernel` 的 `Contributions`：`on(point).add(owner, item)`。同一個鍵加兩次就丟 `DuplicateContribution`；有順序的用 `Contributions.sorted` 讀。

| 擴充點 | 是什麼 | 誰讀 |
| --- | --- | --- |
| `ShellPoints.pages` | 模組的頁面與返回的上一頁 | App 外框（`ModuleRoute`） |
| `ShellPoints.moreEntries` | 「更多」的按鈕；組內順序只寫在 `MoreOrder` | 更多頁 |
| `ShellPoints.accountPages` | 哪種帳戶的頁面由哪個模組畫（每種一個） | 從帳戶頁、搜尋、紀錄打開帳戶時 |
| `ShellPoints.settings` | 設定卡片與可搜尋的主題 | 設定頁與設定的搜尋 |

擴充點只宣告有使用者的：和第一個用到它的模組在同一次改動加入，並接上讀它的畫面。

## App 那一側

| 模組 | App 的實作 | 留在 App 的 |
| --- | --- | --- |
| [budgets](../../modules/budgets/README.md) | `app/ledger_budgets.dart` | 帳本的 `Ledger.budgetSpending`：首頁、提醒、小工具都經它用同一個 `BudgetService` |
| [captures](../../modules/captures/README.md) | `app/ledger_captures.dart` | 聽到消費後收進帳本與自動入帳（`app/capture_intake.dart`）、手機的權限與讀信（`features/captures/`）、首頁的收件匣按鈕（`app/inbox_button.dart`） |
| [cards](../../modules/cards/README.md) | `app/ledger_cards.dart` | 帳單 `StatementService`、挪結帳日 `AccountCommands.moveClose`、繳卡費的表單 |
| [goals](../../modules/goals/README.md) | `app/ledger_goals.dart` | 寫入 `GoalCommands` |
| [import_export](../../modules/import_export/README.md) | `features/import_export/model/ledger_imports.dart` | 選檔案、背景 isolate、寫入帳本 |
| [investments](../../modules/investments/README.md) | `app/ledger_investments.dart`、過往投資 `app/ledger_past_trades.dart` | 持股重放、手續費、抓收盤價與走勢（`market_feed.dart`、`price_months.dart`） |
| [loans](../../modules/loans/README.md) | `features/debts/model/ledger_debts.dart` | 依帳戶保存的貸款條件（`AccountRepository.loanOf`）、還款的表單 |
| [lottery](../../modules/lottery/README.md) | `app/ledger_lottery.dart` | 下載與保存中獎號碼（`features/lottery/`） |
| [rates](../../modules/rates/README.md) | `app/ledger_rates.dart` | 下載與保存匯率（`features/rates/`） |
| [recap](../../modules/recap/README.md) | `app/ledger_recap.dart` | 首頁每月初的入口（`app/recap_row.dart`） |
| [recurring](../../modules/recurring/README.md) | `app/ledger_recurring.dart` | 自動入帳與補記（`RecurringService`、`RecurringCommands`）、項目的表單 |
| [reports](../../modules/reports/README.md) | `app/ledger_reports.dart` | 每月記住的合計、淨資產 |

會寫進帳本的命令與表單都留在 App：模組經讀取介面拿數字，經 App 的表單或指令寫入。

**信用卡怎麼出帳**只有一個出處：`ledger_accounts` 的 `BillingPolicy`。帳單、信用卡頁與帳戶頁都問它，`billing_policy_test` 檢查三者每天都一致；分期怎麼拆只在 `domain` 的 `installmentShares`。

## 加一個模組

1. 建 `modules/<名稱>`：純計算放 `lib/src/calc/`，用詞與讀取介面放 `lib/src/model/`，頁面放 `lib/src/feature/`，都有測試。
2. 寫 `install`，把頁面與按鈕加到擴充點；建三個入口檔。
3. App 實作讀取介面，在 `app/modules.dart` 加一行。
4. 補上檢查用的清單：`package_dependencies_test` 的表與 `moduleSurface`、`tooling/coverage_floors.json`、`tooling/mutation/mutants.py`、[架構](../architecture.md#模組)的圖，以及這一頁的表。少了哪一個，測試會說。
