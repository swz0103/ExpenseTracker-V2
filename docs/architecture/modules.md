# 模組怎麼接上 App

> 功能模組（`modules/*`）的資料夾與相依規則、怎麼讀帳本、怎麼安裝到擴充點，以及每個模組搬了什麼、哪些還留在 App。總覽在 [architecture.md](../architecture.md)。

## 一個模組的樣子

功能依目標架構逐個搬成模組，每個模組是一個 Flutter 套件，套件名稱沿用原來的 `ledger_<名稱>`。

| 部分 | 內容 | 規則 |
| --- | --- | --- |
| `modules/<名稱>/lib/src/calc/`（與 `lib/src/model/`） | 純計算、模組的讀取介面、模組的用詞（`lib/src/model/words.dart`） | 不碰 Flutter、平台、時鐘（規則 A4） |
| `modules/<名稱>/lib/src/feature/` | 模組的頁面，與一個 `install(Contributions, ModuleHost, …)` 把東西加到擴充點 | 只經擴充點被 App 取用 |
| `modules/<名稱>/lib/<套件名>.dart`、`lib/feature.dart`、`lib/testing.dart` | 入口檔，只有 `export`（[ADR-0016](../adr/0016-module-entry-files.md)）：給 App 的、給組裝點的、給模組外測試的 | 模組外只能 import 入口，不能碰 `src/` |
| `modules/<名稱>/test/` | `lib/src/` 的每個檔都有測試（規則 C1）；頁面用假的帳本測 | — |

模組的 `lib/` 也受畫面規則管：中文只寫在 `lib/src/model/words.dart`（規則 B9；狀態用詞是 B7），數字、時鐘、例外照 B2、B3、E1。

## 相依

模組的 pubspec 只能列（[D132](../decisions.md#d132)）：

- 核心：`packages/core`、擴充點的登記簿 `packages/kernel`；
- 共用的資料型別：`packages/domain`、`packages/ledger/entries`、帳戶與分類 `packages/ledger/accounts`（[D142](../decisions.md#d142)）；
- 畫面：擴充點 `packages/shell`、設計系統 `packages/design`。

不能列的：別的模組、`packages/ledger/trade_costs`、`infrastructure/*` 與 App。核心套件也不能列模組。

**App 的 core 不 import 模組**，連經由 App 的 `lib/design_system/` 間接也不行，沒有例外清單（`layers_test` 從 core 沿 App 內的 import 一路找）。所以模組要用、core 也要用的東西放在共用套件：

- 貸款條件與「貸款現況」（`LoanTerms`、`LoanStanding`）在 `ledger_accounts`；利率的寫法 `rateText` 在 `packages/core`。
- 預算與定期的紀錄型別（`Budget`、`BudgetStep`、`allSpending`、`Recurring`、`RepeatUnit`）與預算讀帳本的窄介面 `BudgetSpending` 在 `ledger_entries`（`model/budget.dart`、`model/recurring.dart`、`model/budget_reads.dart`）。
- 報表的期間合計 `tallyBetween` 在 App 交給模組的 `app/ledger_reports.dart`。
- 模組頁的路由（`AppRoutes.budgets`、`investments`、`recurring`）在 core 只寫頁面代號字串，`modules_test` 檢查每個都是模組裝上的頁。

**App 從哪裡碰模組**：

- 模組外（App 的 `lib` 與測試、其他套件、工具）只 import 模組的入口檔，碰到 `src/` 就失敗（[ADR-0016](../adr/0016-module-entry-files.md)，`package_dependencies_test.dart`）。
- App 的 `lib` 用主入口 `<套件名>.dart`（讀取介面、值、計算、用詞，不帶頁面）；只有組裝點 `lib/src/app/modules.dart` 用 `feature.dart`（單、雙引號、import 或 export 都算）；`testing.dart` 只給測試。
- `moduleSurface` 表只列 App 的 `lib` 用到的入口，只會變短。入口檔多 `export` 一個檔，就是決定加大模組的對外面。

## 模組怎麼讀帳本

頁面拿到 `PageContext`（`packages/shell/lib/book.dart`）：

- `BookView`：窄的讀取面（帳戶 `BookAccount`、餘額、折合新台幣、某帳戶的紀錄、今天、隱藏金額、轉帳草稿、`watch`）。
- `BookEdits`：頁面能做的改動與 App 的流程（改名、刪除或封存、結清封存、貸款表單、對帳、記錄問題的說法）。
- `ShellNav`：返回、開模組頁、開記帳表單、看一筆紀錄。

模組自己的讀取介面放在 `lib/model/`（例：`DebtsReads`：誰欠多少、貸款還剩多少）：

- App 依自己的計算實作（例：`features/debts/model/ledger_debts.dart` 用 `debts.dart`，一個數字一個來源），在 `app/modules.dart` 交給模組。
- 讀取介面不宣告「今天」與「隱藏金額」：頁面從自己的 `BookView` 讀。
- 頁面那一側的組合（`ReportBook`、`BudgetsBook`、`InvestmentsPageBook`、`ImportExportBook`）只放 `reads`、`view` 與 App 給的樣子，頁面寫 `book.reads.x`，不逐一轉交讀取介面的成員。
- 兩個例外留著 `today`：`BudgetSpending.today` 是 `BudgetService` 的埠，首頁、提醒、桌面小工具這些沒有 `BookView` 的地方也經它算預算；`ImportBook.today` 是一次匯入讀帳本的那一天（`LedgerImports` 建立時記下），匯入的計算拿它判斷日期。

App 的實作是 `app/ledger_book.dart`（`LedgerBook`、`AppShellNav`）。頁面的路由是 `ModuleRoute`，由 `app/module_pages.dart` 從擴充點找到頁面。金額的顯示用設計系統的 `Shown`（App 的 `ShownAmounts` 也轉給它）。

## 安裝

- `installModules(contributions, host)` 逐個 `install`；App 只裝一份（`ModuleRegistry`）。
- `ModuleHost`（`packages/kernel`）給模組設定 `setting`。分錄移除前它也給分錄的讀者與估值（`valuers`），已隨分錄拿掉（[ADR-0014](../adr/0014-journal-beside-records.md)）。
- `install` 必須沒有副作用、可以裝在不同的登記簿；同一份登記簿裝兩次會被拒絕。

## 擴充點

擴充點是 `kernel` 的 `Contributions`：`on(point).add(owner, item)`。

- 每個擴充點都有 `keyOf`：同一個鍵加兩次就丟 `DuplicateContribution`（模組裝兩次、兩個模組同一個頁面、同一個設定卡、同一種帳戶的頁）。
- 有順序的擴充點有 `orderOf`，用 `Contributions.sorted` 讀：先照順序，再照擁有者名稱，再照加入的先後；`modules.dart` 的行序不影響。

| 擴充點 | 宣告在 | 誰讀 |
| --- | --- | --- |
| `ShellPoints.pages`：模組的頁面（`PageKey`、返回的上一頁） | `packages/shell` | App 外框（`ModuleRoute`） |
| `ShellPoints.moreEntries`：更多頁的按鈕（群組 `MoreGroup`、順序、圖示由模組決定，顏色用 `ToolColors`） | `packages/shell` | 更多頁，和 App 自己的按鈕依順序排（見下方） |
| `ShellPoints.accountPages`：哪種帳戶的頁面由哪個模組畫（每種一個） | `packages/shell` | App 外框：從帳戶頁、搜尋、紀錄打開帳戶時 |
| `ShellPoints.settings`：設定與搜尋項目（鍵 `key`、搜尋用的 `topics`、頁內順序；`build` 拿到 `PageContext`，每張卡自己標 Findable） | `packages/shell` | 設定頁（`app/settings_page.dart`）畫模組的卡，設定的搜尋（`app/settings_search.dart`）找它的 `topics`；匯入與匯出的卡經它加上 |

**更多頁的順序**：每個按鈕（模組的與 App 的）在組內的位置只寫在 `MoreOrder` 一張表（`packages/shell/lib/points.dart`）。

| 群組 | 順序 |
| --- | --- |
| 報表與投資 | 財務報表 10、投資與股息 20、存錢目標 30 |
| 預算與往來 | 預算管理 10、定期交易 20、代墊與借貸 30、發票對獎 40、匯率 50 |
| 分類與設定 | App 的分類 10、標籤與商家 20、設定 30 |

### 拿掉的擴充點與加回的形狀

擴充點只宣告有使用者的。`valuers` 與 `sheetClaims` 隨分錄刪除。曾經先宣告、到模組化結束都沒有使用者的十一個已刪：首頁區塊 `overview`、記帳表單的 `composerKinds` 與 `composerFields`（及 `shell/composer.dart` 的 `Slot`、`Draft`、`EntryKind`、`ComposerField`）、`entryMarks`、`editors`、`importColumns`、`formDefaults`、`reminders`、`integrity`、`backupSections`、`budgetScopes`。其中三個名字和現有型別撞名（`EntryMark`、`BackupSection`、`BudgetScope`）。

第一個使用者出現時照下面的形狀加回來，並在同一次改動接上讀它的畫面：

- **記帳表單**：`Slot<T>`（`SlotId`、存取 JSON 的 `encode`/`decode`）與 `Draft`（依 slot 存值，不認得的 slot 原樣保留）；`EntryKind`（種類、名稱、順序、從草稿建紀錄、把紀錄打開成草稿）。
- **表單欄位**：`ComposerField<T>`（slot、順序、適用的種類）。只能經 `buildIn` 畫，型別跟著欄位。（分錄還在時，沒寫種類的是修訂欄位，由分錄的修訂者決定顯示；分錄已移除。）
- **其餘**：首頁區塊（鍵、名稱、預設順序）；紀錄列的標記；表單外的編輯頁（依 `IntentType`）；匯入欄位（`ImportColumn.of`：表頭、slot、讀格子）；表單預設值（`FormDefault.of`）；提醒（鍵、某天要提醒的）；帳本檢查；備份區段（鍵、版本、寫、讀）；預算範圍（鍵、名稱、算哪些帳戶）。

### 已知的缺口

- 加回提醒、表單預設值、備份區段時要補上：提醒要有 id、目標頁、金額與時間；表單預設值要知道哪些欄位是使用者填的、彼此的先後；備份區段要能非同步、有還原順序與清空。
- 定期交易沒有「啟動時產生紀錄」的擴充點。

## 帳戶、分類與卡片的請款

**帳戶**：`Account` 在共用的 `packages/ledger/accounts`（`ledger_accounts`，列 core、domain、ledger_entries），模組可以列（[D142](../decisions.md#d142)）。

- 放在新套件而不是 `ledger_entries`，是因為帳戶帶著卡片帳期的 `CardScheduleChange`（`domain`），而 `ledger_entries` 只列 core 與 trade_costs，是寫入規則唯一的地方。
- 貸款條件 `LoanTerms` 不在帳戶上：定義在同一個套件的 `model/loan_terms.dart`，借貸模組讀它，App 依帳戶 id 保存（`AccountRepository.loanOf`）。
- 存檔的形狀不變：編碼時與帳戶欄位並排寫、讀（`accountToJson(a, terms)`、`loanTermsFromJson`）。`Ledger` 排入每批寫入時一律補上該帳戶當下的條件，所以改名、封存、排序都不會把條件寫掉。

**分類**：`Category`（含新帳本的預設分類、貸款利息分類的選法）與 `Account` 一起放在 `packages/ledger/accounts`：匯入會新增帳戶與分類，模組要能列它們。App 的 `models.dart` 照舊轉出。

**卡片怎麼請款**（`BillingPolicy`，`packages/ledger/accounts/lib/billing.dart`）：

- 一張卡的結帳日與繳款日（某一期排定結帳日的，或現在設定的）、某天落在哪一期帳單、到哪天請了幾期，都問這一個介面。卡片頁的設定與帳戶頁都顯示同一個答案。
- App 的預設是 `ledger_accounts` 的 `ScheduleBilling`（`model/card_cycle.dart`），照卡片自己的帳期答。`Ledger.billing` 交給帳單（`StatementService.statement`、`billedPeriods`）、卡片頁（`CardSummary` 的結帳日、繳款日、下次結帳）與帳戶頁（新增卡片時的「每月 N 日繳款」）。
- `test/scenarios/cards/billing_policy_test.dart` 檢查三者一年半裡每天、每種卡（預設、改過日子、挪過結帳）都一致，換一個 policy 時三者一起跟著換。
- 分期怎麼拆不在介面上：拆法只有一處，`domain` 的 `installmentShares`。餘額（`BalanceService` 經 `CardBilling` 的請款步驟）與記帳表單的預覽都讀它；只讓一部分經 policy 會變成兩條路。
- 要讓餘額也經 policy，等快取與讀者搬進共用套件時再把拆法一起放上介面。

## 各模組

| 模組 | 狀態 | 已用的擴充點 |
| --- | --- | --- |
| `loans`：貸款與代墊 | 已搬 | `pages`、`moreEntries`、`accountPages` |
| `cards`：信用卡帳期、分期、帳單 | 頁面已搬 | `pages`、`accountPages` |
| `investments`：持股、買賣、股息 | 頁面已搬 | `pages`、`moreEntries` |
| `recurring`：定期交易 | 頁面已搬 | `pages`、`moreEntries` |
| `budgets`：預算 | 已搬 | `pages`、`moreEntries` |
| `reports`：報表 | 已搬 | `pages`、`moreEntries` |
| `import_export`：匯入匯出 | 已搬 | `settings` |
| `goals`：存錢目標 | 一開始就在模組 | `pages`、`moreEntries` |
| `recap`：月結回顧 | 一開始就在模組 | `pages` |
| `lottery`：發票對獎 | 一開始就在模組 | `pages`、`moreEntries` |
| `rates`：匯率 | 一開始就在模組 | `pages`、`moreEntries` |
| `captures`：自動帶入、通知匣 | 一開始就在模組 | `pages`、`settings` |

「頁面已搬」表示寫紀錄的部分還在 App：會經帳本寫入的命令與服務不搬，模組經讀取介面拿數字、經記帳表單寫入。

### loans

- 貸款頁顯示的還款計畫與每期金額讀 `LoanProgress.shownPlan`、`shownPayment`（還沒有期數計數時用原始貸款條件），頁面不自己算。
- 還款拆本金與利息（[D131](../decisions.md#d131)）：轉帳的本金加手續費欄位記利息（`Entry.feeAs` = 「利息」）。表單欄位日後可改走記帳表單的欄位擴充點（加回時，見上）。

### cards

- 卡片頁（`cards.card`）是每張信用卡的帳戶頁，從帳戶頁、搜尋、紀錄打開都一樣（路由仍是 `AccountRoute`）。
- `lib/src/calc/card_summary.dart` 的 `CardSummary`（本期帳單、未出帳、可用額度、分期、今年回饋與年費、繳款與記一筆的草稿）經 `CardBook`（`lib/src/model/card_book.dart`）讀帳本，帳期問 `CardBook.billing`（`BillingPolicy`）。
- App 的實作是 `app/ledger_cards.dart` 的 `LedgerCards`：帳單是 `StatementService` 的；餘額、下期與未請款是 `BalanceService` 的；挪結帳日是 `AccountCommands.moveClose`。
- `CardsLooks` 由 App 交給模組：類別圖示、帳戶動作、紀錄列、帳單狀態的說法（`cardBillWords`，帳戶頁與首頁也用）、選日子、被拒絕的說法與帳戶表單。
- 留在 App：繳卡款與記一筆經記帳表單寫入；`StatementService`（首頁、提醒也讀）；帳期的命令（`AccountCommands`）。
- 要的話再加回：記帳表單的欄位（分期）、提醒（繳款日）、紀錄列的標記。

### investments

- 頁面：投資與股息（`investments.investments`）與持股頁（`investments.holding`，返回投資與股息）；更多頁的按鈕在財務報表之後（`MoreOrder.investments`）。
- `Holding`、`Lot`、走勢圖的 `PriceLine` 與 `PriceHistory` 在 `packages/domain`（`investments.dart`；App 的 `models.dart`、`sync_job.dart` 照舊轉出）。
- `lib/src/calc` 的報酬 `Returns`（XIRR、預估股息、配息月份）經 `TradeReads` 讀帳本，規則見下一段。
- `DividendOutlook`：預計配息是本月與之後 12 個月共 13 根（[D156](../decisions.md#d156)，`monthsShown`），本月還沒領的也算，合計是一年內的，持股頁的「下次」就是第一根。
- 頁面、持股卡片與走勢圖在 `lib/src/feature/`（較早的月份畫年均價，[D137b](../decisions.md#d137b)），經 `InvestmentsBook`（`lib/src/model/investments_book.dart`）讀帳本；頁面拿 `InvestmentsPageBook`（`reads` 與頁面的 `view`，今天與隱藏金額從 `view` 讀）。用詞在 `lib/src/model/words.dart`（含 `ChartWords`）。
- App 的實作是 `app/ledger_investments.dart`：持股是重放的 `HoldingReader`，交易清單是 `EntryQueryService`，股息是 `ReportService`，收盤價的狀態與走勢是 App 的行情 `SyncJob`；`returnsOf` 每天、每次紀錄或行情變動才換一份 `Returns`。
- 留在 App：買進、賣出、股息經記帳表單寫入；持股重放與 `HoldingCommands`；券商費用（`ledger_trade_costs`，[D136](../decisions.md#d136)、[D146](../decisions.md#d146)）；行情與走勢的抓取（`market_feed.dart`、`price_months.dart`、Android 的 `MarketWorker`）。報酬與走勢的時間閘門仍在 App 的 `test/perf`。
- 要的話再加回：記帳表單的種類（買進、賣出、股息）、編輯頁（分割、減資）、表單預設值（手續費與稅）、首頁區塊。

報酬怎麼算（`Returns`）：

- 全部的年化是逐檔股票從各自的交易算；沒寫股票代號的買賣與股息不算在內，持股重放也不算它們。
- 現金流不滿 30 天不給年化（`shortestYearly`）。
- 配息以入帳前 30 天的股數當除息日的股數（`exDateLead`）。
- 今年再領的股息與去年那筆一對一配對，取隔 300 到 430 天之間最接近一年的一筆（`repeatWindow`）。

### recurring

- 定期項目 `Recurring` 在 `packages/ledger/entries` 的 `model/recurring.dart`（App 的 `models.dart` 照舊轉出），模組與 App 的 core 都讀它。
- `lib/src/calc`：每期在哪（`recurringPeriodStatus`）、每月的月曆（`monthPlan`）、合計（`RecurringTotals`、`yearlyCosts`、`perMonth`）。
- `lib/src/feature`：一頁「定期交易」（本月、全部項目、已暫停三個分頁，每個分頁也有自己的頁面代號）與更多頁的按鈕，經 `RecurringBook`（`lib/src/model/recurring_reads.dart`）讀帳本。
- App 的實作是 `app/ledger_recurring.dart` 的 `LedgerRecurring`：配對、折合新台幣、下一期、入帳草稿都是 `RecurringService` 的，略過、恢復是 `RecurringCommands` 的。類別圖示、被拒絕的說法與編輯表單由 `RecurringLooks` 交給模組。
- 留在 App（入帳會經帳本寫紀錄）：`RecurringService`、`RecurringCommands`、`entry_bookkeeping.dart`、開帳時自動入帳與 `held_bookings` 的詢問、項目的表單（`recurring_editor` 等）。
- 還沒用：`settings`。要的話再加回：提醒、備份區段、首頁區塊（啟動時產生紀錄的擴充點，見缺口）。

### budgets

- `Budget` 與讀取介面 `BudgetSpending` 在 `ledger_entries`：每月額度 `limitIn`、從哪個月起算 `countsIn`（`since` 唯一被讀的地方）、合併 `mergedWith`、提醒成數的選項 `warningChoices`；`BudgetSpending` 給預算、某月支出與紀錄、分類的上層。
- `lib/src/model` 的 `BudgetBook`：預算管理頁另外要的分類、標籤、設定與刪除額度。
- `lib/src/calc`：`BudgetService`（花了多少、結轉、月底預估、每日可花；同一帳本版本與同一天內記住每個預算每月花了多少；`BudgetService.of` 每個 `BudgetSpending` 留一份）、`BudgetMonth`、`budgetStatus`。
- 預算有沒有額度、用了幾成只在 `BudgetService` 算：`lines`（這個月有額度的預算與已用、可用；預算頁、提醒、提醒設定都讀它）、`allowanceAsSet`（編輯畫面存檔後會有的額度，含結轉）、`carriedIn`（結轉金額）、`barShare`（進度條填多少）。`BudgetLine` 在 `budget_service.dart`。
- 存檔後的超支判斷 `touches` 和花費 `spentAgainst` 是同一條規則（轉帳手續費也算；對帳調整不算）；退款不判超支。
- `lib/src/feature`：預算管理頁、額度表單、選月份（那年的 12 個 `BudgetMonth` 留到年份、帳本版本或日子變了才重算）與新增額度。
- App 的 `Ledger.budgetSpending` 是 `core/ledger/services/ledger_budget_spending.dart`；首頁、提醒、桌面小工具、存檔後超支的震動都讀 `BudgetService.of(ledger.budgetSpending)`。頁面拿 `app/ledger_budgets.dart` 的 `LedgerBudgets`。
- 計算機、分類圖示與預算狀態的樣子（`budgetLook`，首頁與桌面小工具也用）由 App 經 `BudgetsLooks` 給。
- 預算範圍、提醒、首頁區塊、備份區段等擴充點有需要時再加回。

### goals

- `Goal`、`GoalPut` 與寫入規則 `goalIssues` 在 `packages/ledger/entries`：App 的 core 存它、模組算它。
- `lib/src/calc`：`GoalPlan`（每月要存、本月還差、最近平均、預估月份、里程碑、狀態）與 `GoalsMonth`（全部目標的本月合計與排列）。狀態用詞在 `packages/design` 的 `status_words.dart`。
- `lib/src/feature`：清單、單一目標頁、表單與更多頁的按鈕。撥入、刪一筆、結束、刪除都經 `GoalsScope.tell` 說一次並附「復原」；「一次撥入」是一個動作、一個復原。
- App 的實作是 `app/ledger_goals.dart` 的 `LedgerGoals`，寫入走 `Ledger.goalCommands`。計算機、圖示、金額的大字與被拒絕的說法由 App 經 `GoalsLooks` 給。
- 目標裡的錢和現金、銀行、電子支付帳戶的合計比，經 `BookView.openAccounts` 與 `worthOf` 讀；不計入信用卡、投資與借貸。
- 桌面小工具與通知沒有用到目標（第 5 階段的定案沒有列）。

### recap

- `lib/src/calc`：`MonthFlow`（一個月的加總，算法同報表的 `PeriodTally`）與 `recapOf`（要給哪幾張卡、每張的數字）。
- `lib/src/feature`：`RecapPage` 與五張卡。存圖用 `packages/design` 的 `pictureOf`（報表也用同一個），存檔走 `ShellNav.saveFile`。
- App 的實作是 `app/ledger_recap.dart` 的 `LedgerRecap`：目標用 goals 模組的 `GoalPlan` 算到月底那天，之後撥的、之後才設的都不算。
- 首頁的入口是 `app/recap_row.dart` 的 `RecapRow`，不走擴充點：只有這一個，畫在月份切換下面（`OverviewPage.lead`）。

### lottery

- `lib/src/calc`：`DrawPeriod`（兩個月一期、開獎日、領獎期間）、`WinningNumbers`（中獎號碼、中哪一獎、讀財政部的檔案）與 `PeriodCheck`（一期的發票對號碼）。
- `lib/src/feature`：對獎頁、自己輸入號碼的表單與更多頁的按鈕。
- App 的實作是 `app/ledger_lottery.dart` 的 `LedgerLottery`：發票是備註裡有發票號碼的支出（`modules/import_export` 的 `invoiceNumberIn` 寫和讀同一個格式），帳本不多存任何東西。
- 號碼的下載與保存留在 App：`features/lottery/model/lottery_feed.dart` 的 `LotteryFeed`（什麼時候下載）、`lottery_numbers.dart`（存在 `settings/lottery.json`，不進備份，隨時可以再下載）與 `app/android/lottery_adapter.dart`（連線）。

### rates

- `lib/src/calc`：`Exchange`（正在換算的那一筆）、`RateDays`（最近幾天的匯率與一週漲跌）與 `RateLine`（一個幣別一年的走勢）。只給人看，帳本的淨值不用這些數字。
- `lib/src/feature`：匯率頁、選地方的面板、走勢頁與更多頁的按鈕。地標與國旗在 `packages/design` 的 `lib/places/`，價格走勢圖在 `lib/charts/price_chart.dart`（投資模組的持股頁也用它）。
- App 的實作是 `app/ledger_rates.dart` 的 `LedgerRates`；換算的金額用 App 的計算機輸入（`install` 的 `type`）。
- 下載與保存留在 App：`features/rates/model/rate_feed.dart` 的 `RateFeed`（什麼時候下載、一年的走勢當天只問一次）、`rates_kept.dart`（最近的匯率與選了哪些地方，存在 `settings/rates.json`，不寫金額、不進備份）與 `app/android/rates_adapter.dart`（連線走 `infrastructure/market` 的 `MarketDataGateway.rateDays`）。
- 從外幣帳戶打開時，`ModuleRoute.from` 記著是哪個帳戶，返回就回到那裡。

### captures

- `lib/src/calc`：`NoticeReader`（讀得懂的銀行通知）、`MailReader`（讀得懂的信：去哪找、每一列怎麼讀；財政部的讀附檔，用 `packages/domain` 的 `readInvoiceLines`）、`draftsOf`（入帳後會是什麼樣子、像不像記過了）、`groupsOf`（一張卡一組，發票自己一組）與 `sureOf`（什麼都不用問、可以自動入帳的）。
- `lib/src/feature`：通知匣、處理過的，與「設定 › 匯入與匯出」的「讀刷卡通知」、「從 Gmail 帶入」和「刷卡自動入帳」。
- App 的實作是 `app/ledger_captures.dart` 的 `LedgerCaptures`；哪張卡、發票從哪個帳戶付要問人時，面板是 `app/card_picker.dart`（新增信用卡的表單在 App）。
- 通知的路：Android 的 `CardNotices.kt` 密封放進收件匣 → 開帳時 `app/inbox_notices.dart` 分出來 → `app/capture_intake.dart` 的 `CaptureIntake` → `CaptureCommands.hear` 收進帳本的 `capture` 架。入帳走 `CaptureCommands.book`，和別的紀錄一樣過寫入規則。
- 入口是 `app/inbox_button.dart` 的 `InboxButton`，只畫在首頁的標題右邊，不走擴充點。
- 手機准不准讀通知由 `features/captures/model/notice_feed.dart` 的 `NoticeFeed` 記著：開帳時與每次回到 App 時問一次。
- 信件的路：同一個資料夾的 `MailFeed`（什麼時候讀、哪些讀過了）→ `MailBox`（向 Gmail 找信、開信，只讀）→ `MailReader` → `CaptureIntake`（發票號碼帳本已有的在這裡丟掉）。讀過哪些信看帳本裡 `capture` 的來源，不另外記；開著沒有與從哪天開始在 `settings/mail.json`（`MailSettings`），不進備份。連線與授權在 `app/android/mail_adapter.dart`。
- 帳單（[D217](../decisions.md#d217)）：密碼在 `MailSettings` 的加密那一半（`settings/mail.sealed`），由 `MailFeed` 連同解壓縮、帳本一起交給 `MailReader`（`MailDesk`）；打不開（`purchasesIn` 給 null）就清掉密碼。比對帳本在模組的 `newOn`；它把已經讀過的那一筆用原來的 id 交回來，`CaptureCommands.hear` 就併進去。沒有新東西的帳單不留下任何 `capture`，所以另外記一個「上次讀過哪一封」。
- 自動入帳（[D215](../decisions.md#d215)）只在 `CaptureIntake` 一個地方：新聽到的收進帳本後，開關開著就把 `sureOf` 挑出來的走 `CaptureCommands.book`，記了幾筆交給 `app/inbox_told.dart` 說。通知和信件在 `app/capture_services.dart` 接上它；開關在 `settings/captures.json`（`CaptureSettings`），不進備份。

### reports

- 財務報表頁與更多頁的按鈕在 `lib/src/feature/`；期間合計 `PeriodTally`、兩期比較與期間在 `lib/src/calc/`。
- 經 `ReportReads`（`lib/src/model/report_reads.dart`）讀帳本；App 的實作是 `app/ledger_reports.dart` 的 `LedgerReports`：月合計 `tallyBetween`、`ReportService` 的加總、`BalanceService` 的淨資產。
- 要的話再加：`settings`、首頁區塊。

### import_export

- 「匯入與匯出」設定卡經 `ShellPoints.settings` 加到設定頁；匯入頁、預覽、`import_read_notes` 與設定卡在模組的 `lib/src/feature/`。
- `lib/src/calc`：匯入的行（帳戶種類、支出正負號 [D139](../decisions.md#d139)、[D140](../decisions.md#d140)、重複判斷）、欄位、發票（含 QR Code）、`Import`、讀檔器 `ImportReader`（分成帳戶、分類、退款、一行一筆、對應帳上五個檔）、`importCsv`、`importCsvApart`、`importInvoices`、`importInvoicesApart` 與匯出 `toCsv`。
- `lib/src/model/import_book.dart` 的 `ImportBook` 是匯入讀帳本的窄介面，App 依自己的帳本實作（`features/import_export/model/ledger_imports.dart` 的 `LedgerImports`，一個答案一個來源）。
- `importCsvApart` 不碰平台與時鐘：在背景執行緒讀 CSV 的 `apart` 與何時讓畫面喘口氣的 `due` 由 App 給。
- 匯出單的各範圍筆數用 `exportCount` 從月份索引數，不收集紀錄；按下匯出才 `exportEntries`。
- 匯入怎麼對應帳本、怎麼找帳戶，見 [匯入](import.md)。匯入欄位、備份區段要的話再加回。

## 搬一個模組的步驟

1. 先在原處修掉這個區域已知的錯數字，並加一個會抓到它的測試。
2. 把純計算 `git mv` 到 `modules/<名稱>/lib/src/calc`，套件名不變；核心若用到它的常數，常數搬進核心（例：`maxLoanRate` 進 `ledger_entries` 的寫入規則）。
3. 頁面搬進 `lib/src/feature/`，改讀 `PageContext`：需要的帳本數字若是 App 算的，在 `lib/src/model/` 宣告讀取介面，App 用原來的計算實作。
4. 用詞搬進 `lib/src/model/words.dart`；頁面的測試用假的帳本放在模組的 `test/`，原本經 App 走的情境測試搬到 App 的 `test/scenarios/<名稱>/`。
5. 在 `lib/src/feature/` 寫 `install`，把頁面、更多頁按鈕、帳戶頁加到擴充點；在 `app/modules.dart` 加一行。
6. 每個數字由測試守住：搬之前的情境測試在搬之後照舊通過，數字不變。（分錄還在時，另由分錄的比對在歷代測試帳本、示範帳本、刁鑽帳本上確認 0 個不同。）
7. 建入口檔（`lib/<套件名>.dart`、`lib/feature.dart`，測試要時加 `lib/testing.dart`），App 與它的測試只 import 入口；更新 `tooling/`（`moduleSurface`、規則路徑、覆蓋率下限、CI 清單、變異測試）、模組圖與這一頁。
