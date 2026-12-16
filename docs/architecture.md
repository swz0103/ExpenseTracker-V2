# 架構

> 程式分成哪些模組、App 內怎麼分層、帳本怎麼組成、資料怎麼讀寫與保存。每條依賴規則都由測試守住，見最後一節。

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
  recurring["modules/recurring<br/>定期交易模組"]
  cards["modules/cards<br/>信用卡模組"]
  investments["modules/investments<br/>投資模組"]
  importexport["modules/import_export<br/>匯入匯出模組"]
  postings["packages/ledger/postings<br/>各種紀錄怎麼記成分錄"]
  accounts["packages/ledger/accounts<br/>帳戶是什麼（D142）"]
  entries["packages/ledger/entries<br/>紀錄的資料型別：交易、預算、定期"]
  tradecosts["packages/ledger/trade_costs<br/>交易的費稅"]
  kernel["packages/kernel<br/>分錄核心：寫入路徑、讀取加總"]
  core["packages/core<br/>金額、日期、匯率、ID、時鐘"]
  app --> vault & storage & market & domain & postings & accounts & entries & tradecosts & kernel & core & shell & design & loans & reports & budgets & recurring & cards & investments & importexport
  design --> core
  loans --> kernel & shell & design & entries & accounts & core
  reports --> kernel & shell & design & entries & core
  budgets --> kernel & shell & design & accounts & entries & core
  recurring --> kernel & shell & design & entries & core
  cards --> kernel & shell & design & accounts & domain & entries & core
  investments --> kernel & shell & design & domain & entries & core
  importexport --> kernel & shell & design & accounts & domain & entries & core
  shell --> kernel & design & entries & core
  vault --> storage
  storage --> kernel
  postings --> kernel & domain & entries & tradecosts & core
  accounts --> domain & entries & core
  entries --> tradecosts & core
  tradecosts --> core
  market --> core
  kernel --> core
  domain --> core
```

`packages/*` 是純 Dart、不碰平台（`packages/shell` 與 `packages/design` 例外：前者宣告畫面的擴充點，後者是設計系統，都是 Flutter 套件）；不需要帳本狀態的計算一律放 `domain`，App 只呼叫。套件之間誰可以列誰，由 `tooling/architecture_checks/test/package_dependencies_test.dart` 的表決定。上面這張圖就是各 pubspec 的 path 相依，一條不多一條不少：`module_graph_test.dart` 從 pubspec 推出每條邊與圖比對（評審 138 R138-4），加一個套件或一條相依就要畫上。

## 模組（階段 4）

依目標架構 3.1 第五節，功能逐個搬成模組。每個模組是一個 Flutter 套件：

| 部分 | 內容 | 規則 |
| --- | --- | --- |
| `modules/<名稱>/lib/calc/`（與 `lib/model/`） | 純計算、模組的讀取介面、模組的用詞（`lib/model/words.dart`） | 不碰 Flutter、平台、時鐘（規則 A4） |
| `modules/<名稱>/lib/feature/` | 模組的頁面，與一個 `install(Contributions, ModuleHost, …)` 把東西加到擴充點 | 只經擴充點被 App 取用 |
| `modules/<名稱>/test/` | 每個 `lib/` 檔都有測試（規則 C1a）；頁面用假的帳本測 | — |

相依宣告只能列核心（`packages/core`、分錄核心 `packages/kernel`）與共用的資料型別套件（`packages/domain`、`packages/ledger/entries`，以及 D142 起的帳戶 `packages/ledger/accounts`），以及畫面的 `packages/shell` 與設計系統 `packages/design`（決策 D132），**不能列別的模組**，也不能列 `packages/ledger/postings`、`trade_costs`、資料套件或 App；核心套件也不能列模組；App 的 `core/` 也不能 import 模組套件（評審 86 R86-4，`layers_test`）：貸款條件與「貸款現況」的事實（`LoanTerms`、`LoanStanding`）在 `ledger_accounts`，利率的寫法 `rateText` 在 `packages/core`，報表的期間合計 `tallyBetween` 在 App 交給模組的 `app/ledger_reports.dart`。預算與定期的紀錄型別（`Budget`、`BudgetStep`、`allSpending`、`Recurring`、`RepeatUnit`）與預算數字讀帳本的窄介面 `BudgetSpending` 在 `ledger_entries`（WP-c2）：App 的帳本只給 `Ledger.budgetSpending`，`BudgetService` 由預算模組的 `BudgetService.of` 每本帳本留一份；模組頁的路由（`AppRoutes.budgets`、`investments`、`recurring`）在 core 只寫頁面代號字串，`modules_test` 檢查每個都是模組裝上的頁（R101-5）。所以 core 完全不 import 模組，連經由 App 的 `lib/design_system/` 間接也不行（R101-1，`layers_test` 從 core 沿 App 內的 import 一路找），沒有例外清單。App 只在組裝點 `lib/src/app/modules.dart` 提到模組的 `feature/`（單、雙引號、import 或 export 都算）。模組的 `lib/` 整個都能被 import，所以 App 能用到哪些程式庫列在同一個測試的 `moduleSurface` 表（ARC-05）：App 多 import 一個表上沒有的程式庫就失敗，表上有、App 已經不用的也要拿掉，表只會變短；要加一項就是決定加大模組的對外面。這些都由 `package_dependencies_test.dart` 守住。套件名稱沿用原來的 `ledger_<名稱>`。模組的 `lib/` 也受畫面規則管：中文只寫在 `lib/model/words.dart`（B9，狀態用詞 B7），數字、時鐘、例外照 B2、B3、E1。

**模組怎麼讀帳本**：頁面拿到 `PageContext`（`packages/shell` 的 `book.dart`）：
- `BookView`：窄的讀取面（帳戶 `BookAccount`、餘額、折合台幣、某帳戶的紀錄、今天、隱藏金額、轉帳草稿、`watch`）；
- `BookEdits`：頁面能做的改動與 App 的流程（改名、刪除或封存、結清封存、貸款表單、對帳、記錄問題的說法）；
- `ShellNav`：返回、開模組頁、開記帳表單、看一筆紀錄；
- 模組自己的讀取介面放在 `lib/model/`（例：`DebtsReads`：誰欠多少、貸款還剩多少），由 App 依自己的計算實作（`features/debts/model/ledger_debts.dart` 用 `debts.dart`，一個數字一個來源），在 `app/modules.dart` 交給模組。讀取介面不再宣告「今天」與「隱藏金額」：頁面從自己的 `BookView` 讀（R101-7）；頁面那一側的組合（`ReportBook`、`BudgetsBook`、`InvestmentsPageBook`、`ImportExportBook`）只放 `reads`、`view` 與 App 給的樣子，不逐一轉交讀取介面的成員，頁面寫 `book.reads.x`。`BudgetSpending.today` 留著：它是 `BudgetService` 的埠，總覽、提醒、桌面小工具這些沒有 `BookView` 的地方也經它算預算；`ImportBook.today` 也留著：它是一次匯入讀帳本的那一天（`LedgerImports` 建立時記下），匯入的計算拿它判斷日期。
App 的實作是 `app/ledger_book.dart`（`LedgerBook`、`AppShellNav`），頁面的路由是 `ModuleRoute`，由 `app/module_pages.dart` 從擴充點找到頁面。金額的顯示用設計系統的 `Shown`（App 的 `ShownAmounts` 也轉給它）。

**安裝**：`installModules(contributions, host)` 先放 App 自己的估值（`valueAsTheApp`，即 `ModuleHost.valuer`），再逐個 `install`。`ModuleHost`（`packages/kernel`）給模組分錄的 `reader`、設定 `setting`、估值；畫面用的那一份沒有讀者也不估值。分錄的讀者每次讀都裝一份新的，所以 `install` 必須沒有副作用、可以重複裝在不同的登記簿；同一份登記簿裝兩次會被拒絕。

**擴充點**（`kernel` 的 `Contributions`：`on(point).add(owner, item)`）。每個擴充點都有 `keyOf`：同一個鍵加兩次就丟 `DuplicateContribution`（模組裝兩次、兩個模組同一個頁面、同一個設定卡、同一種帳戶的頁）；有順序的擴充點有 `orderOf`，用 `Contributions.sorted` 讀：先照順序，再照擁有者名稱，再照加入的先後，`modules.dart` 的行序不影響。

| 擴充點 | 宣告在 | 誰讀 |
| --- | --- | --- |
| `valuers`：股價、匯率估值 | `packages/kernel` | 分錄的淨值 |
| `sheetClaims`：資產負債行（鍵是行名），模組認領帳戶、核心估值；沒記過帳的帳戶也在行裡（0），估不出價的列在該行的 `unvalued`；不計入淨值的帳戶不在任何一行；沒人認領的落在「未認領」行，各行加總等於淨值。兩個模組認領同一帳戶時算在 `modules.dart` 先裝的那行，並被比對抓到 | `packages/kernel` | 比對：每行的金額與帳戶，對照 App 自己的分類 `sheetRowKinds`（`parity.dart`），不是對照該行自己的清單 |
| `ShellPoints.pages`：模組的頁面（`PageKey`、返回的上一頁） | `packages/shell` | App 外框（`ModuleRoute`） |
| `ShellPoints.moreEntries`：更多頁的按鈕（群組 `MoreGroup`、順序、圖示由模組決定，顏色用 `ToolColors`） | `packages/shell` | 更多頁，和 App 自己的按鈕依順序排。每個按鈕（模組的與 App 的）在組內的位置只寫在 `MoreOrder` 一張表（`points.dart`，R101-8）：報表與投資是財務報表 10、投資與股息 20；預算與往來是預算管理 10、定期交易 20、代墊與借貸 30；分類與設定是 App 的分類 10、標籤與商家 20、設定 30 |
| `ShellPoints.accountPages`：哪種帳戶的頁面由哪個模組畫（每種一個） | `packages/shell` | App 外框：從帳戶頁、搜尋、紀錄打開帳戶時 |
| `ShellPoints.settings`：設定與搜尋項目（鍵 `key`、搜尋用的 `topics`、頁內順序；`build` 拿到 `PageContext`，每張卡自己標 Findable） | `packages/shell` | 設定頁（`app/settings_page.dart`）畫模組的卡，設定的搜尋（`app/settings_search.dart`）找它的 `topics`；匯入與匯出的卡經它加上 |
擴充點只宣告有使用者的（R101-4）。曾經先宣告、到 Phase 4 結束都沒有使用者的十一個（總覽區塊 `overview`、記帳表單的 `composerKinds` 與 `composerFields` 及 `shell/composer.dart` 的 `Slot`、`Draft`、`EntryKind`、`ComposerField`，`entryMarks`、`editors`、`importColumns`、`formDefaults`、`reminders`、`integrity`、`backupSections`、`budgetScopes`）已刪：它們的名字有三個和現有型別撞名（`EntryMark`、`BackupSection`、`BudgetScope`）。第一個使用者出現時照下面的形狀加回來，並在同一次改動接上讀它的畫面：
- 記帳表單（做法 D）：`Slot<T>`（`SlotId`、存取 JSON 的 `encode`/`decode`）與 `Draft`（依 slot 存值，不認得的 slot 原樣保留）；`EntryKind`（種類、名稱、順序、從草稿建紀錄、把紀錄打開成草稿）；`ComposerField<T>`（slot、順序、適用的種類，沒寫種類就是修訂欄位，由修訂者 `Journal.applicable` 決定顯示；只能經 `buildIn` 畫，型別跟著欄位，評審 46 #6）。`Slot.id`、`Amender.slot` 與紀錄的修訂鍵是同一個 `SlotId`，並由測試檢查每個修訂欄位都有修訂者。
- 其餘：總覽區塊（鍵、名稱、預設順序）；紀錄列的標記、表單外的編輯頁（依 `IntentType`）；匯入欄位（`ImportColumn.of`：表頭、slot、讀格子）；表單預設值（`FormDefault.of`）；提醒（鍵、某天要提醒的）；帳本檢查；備份區段（鍵、版本、寫、讀）；預算範圍（鍵、名稱、算哪些帳戶）。

**卡片怎麼請款（BillingPolicy，P4-6）**：一張卡的結帳日與繳款日（某一期排定結帳日的，或現在設定的：卡片頁的設定與帳戶頁都顯示這個，評審 85 #4）、某天（某筆紀錄）落在哪一期帳單、到哪天請了幾期，都問同一個介面 `BillingPolicy`（`packages/ledger/accounts/lib/billing.dart`）。App 的預設是 `core/ledger/card_cycle.dart` 的 `ScheduleBilling`，照卡片自己的帳期答，與搬之前一字不差；`Ledger.billing` 交給帳單（`StatementService.statement`、`billedPeriods`）、卡片頁（`CardSummary` 的結帳日、繳款日、下次結帳）與帳戶頁（新增卡片時的「每月 N 日繳款」）。`test/scenarios/cards/billing_policy_test.dart` 檢查三者一年半裡每天、每種卡（預設、改過日子、挪過結帳）都一致，換一個 policy 時三者一起跟著換。分期怎麼拆不在介面上（評審 96 #4）：拆法只有一處，`domain` 的 `installmentShares`，餘額（`BalanceService` 經 `CardBilling` 的請款步驟）、分錄的分期修訂者與記帳表單的預覽都讀它；只讓一部分經 policy 會變成兩條路。要讓餘額也經 policy（評審 81 的 (a)），等快取與讀者搬進共用套件時再把拆法一起放上介面。

**已知的缺口**（評審 46，等對應模組搬時再定）：
- 資產負債行只能整個帳戶認領，信用卡「未出帳分期」和已出帳金額在同一個負債帳戶，要嘛分期記在子帳戶，要嘛讓認領可以看分錄（#2，cards 搬之前決定）。
- 加回提醒、表單預設值、備份區段時要補上的（#11）：提醒要有 id、目標頁、金額與時間；表單預設值要知道哪些欄位是使用者填的、彼此的先後；備份區段要能非同步、有還原順序與清空；定期交易沒有「啟動時產生紀錄」的擴充點。

**帳戶（D142）**：`Account` 在共用的 `packages/ledger/accounts`（`ledger_accounts`：core、domain、ledger_entries），模組可以列。放在新套件而不是 `ledger_entries`，是因為帳戶帶著卡片帳期的 `CardScheduleChange`（`domain`），而 `ledger_entries` 只列 core 與 trade_costs、是寫入規則唯一的地方。貸款條件 `LoanTerms` 不在帳戶上：定義在同一個套件的 `model/loan_terms.dart`（評審 86 R86-4，原在借貸模組），借貸模組讀它，App 依帳戶 id 保存（`AccountRepository.loanOf`）；存檔的形狀不變，編碼時與帳戶欄位並排寫、讀（`accountToJson(a, terms)`、`loanTermsFromJson`），`Ledger` 排入每批寫入時一律補上該帳戶當下的條件，所以改名、封存、排序都不會把條件寫掉。

**分類（D143）**：`Category`（含新帳本的預設分類、貸款利息分類的選法）與 `Account` 一起放在 `packages/ledger/accounts`：匯入會新增帳戶與分類，模組要能列它們。App 的 `models.dart` 照舊轉出。

**搬一個模組的步驟**：
1. 先在原處修掉這個區域已知的錯數字，並加一個會抓到它的測試。
2. 把純計算 `git mv` 到 `modules/<名稱>/lib/calc`，套件名不變；核心若用到它的常數，常數搬進核心（例：`maxLoanRate` 進 `ledger_entries` 的寫入規則）。
3. 頁面搬進 `lib/feature/`：改讀 `PageContext`（需要的帳本數字若是 App 算的，在 `lib/model/` 宣告讀取介面，App 用原來的計算實作）；用詞搬進 `lib/model/words.dart`；頁面的測試用假的帳本放在模組的 `test/`，原本經 App 走的情境測試搬到 App 的 `test/scenarios/<名稱>/`。
4. 在 `lib/feature/` 寫 `install`，把頁面、更多頁按鈕、帳戶頁、資產負債行加到擴充點；在 `app/modules.dart` 加一行，並在 `parity.dart` 的 `sheetRowKinds` 寫下 App 對這些行的分類。
5. 每個數字由比對守住：`checkParity` 在每本歷代測試帳本、示範帳本、刁鑽帳本上 0 個不同。
6. 更新 `tooling/`（規則路徑、覆蓋率下限、CI 清單、變異測試）與這一節。

**接下來的順序與各自需要的擴充點**：

| 順序 | 模組 | 需要的擴充點 |
| --- | --- | --- |
| 1（已搬） | `loans`：貸款與代墊 | `sheetClaims`、`pages`、`moreEntries`、`accountPages`；還款拆本金與利息（D131）已做：轉帳的本金加手續費欄位記利息（`Entry.feeAs` = 「利息」），表單欄位日後可改走記帳表單的欄位擴充點（加回時，見上） |
| 2（頁面已搬） | `cards`：信用卡帳期、分期、帳單 | `pages`、`accountPages` 已用：卡片頁（`cards.card`）是每張信用卡的帳戶頁，從帳戶頁、搜尋、紀錄打開都一樣（路由仍是 `AccountRoute`）。`lib/calc/card_summary.dart` 的 `CardSummary`（本期帳單、未出帳、可用額度、分期、今年回饋與年費、繳款與記一筆的草稿）經 `CardBook`（`lib/model/card_book.dart`）讀帳本，帳期問 `CardBook.billing`（`BillingPolicy`）；App 依自己的計算實作（`app/ledger_cards.dart` 的 `LedgerCards`：帳單是 `StatementService` 的，餘額、下期與未請款是 `BalanceService` 的，挪結帳日是 `AccountCommands.moveClose`）；用詞在 `lib/model/words.dart`；類別圖示、帳戶動作、紀錄列、帳單狀態的說法（`cardBillWords`，帳戶頁與總覽也用）、選日子、被拒絕的說法與帳戶表單由 `CardsLooks` 交給模組。寫紀錄的留在 App：繳卡款與記一筆經記帳表單寫入、分期入帳（`card_cycle.dart`、分錄的分期修訂者）、`StatementService`（總覽、提醒、比對也讀）、帳期的命令（`AccountCommands`）。還沒用：修訂者（分期）、`sheetClaims`（未出帳分期，見缺口）；要的話再加回：記帳表單的欄位（分期）、提醒（繳款日）、紀錄列的標記 |
| 3（頁面已搬） | `investments`：持股、買賣、股利 | `pages`、`moreEntries` 已用：投資與股息（`investments.investments`）與持股頁（`investments.holding`，返回投資與股息），更多頁的按鈕在財務報表之後（`MoreOrder.investments`）。`Holding`、`Lot`、走勢圖的 `PriceLine` 與 `PriceHistory` 在 `packages/domain`（`investments.dart`，App 的 `models.dart`、`sync_job.dart` 照舊轉出）。`lib/calc` 有報酬（`Returns`：XIRR、預估股息、配息月份，經 `TradeReads` 讀帳本；全部的年化是逐檔股票從各自的交易算，沒寫股票代號的買賣與股利不算在內，持股重放也不算它們，R101-6、R108-8；現金流不滿 30 天不給年化，`shortestYearly`，R108-5；配息以入帳前 30 天的股數當除息日的股數，`exDateLead`，R108-6；今年再領的股利與去年那筆一對一配對，取隔 300 到 430 天之間最接近一年的一筆，`repeatWindow`，R108-2、R109-1）與 `DividendOutlook`（預計配息是本月與之後 12 個月共 13 根，D156，`monthsShown`，本月還沒領的也算，合計是一年內的，持股頁的「下次」就是第一根）；頁面、持股卡片與走勢圖（FMSRFK 年均價 D137b 的月點照舊）在 `lib/feature/`，經 `InvestmentsBook`（`lib/model/investments_book.dart`）讀帳本（頁面拿 `InvestmentsPageBook`：`reads` 與頁面的 `view`，今天與隱藏金額從 `view` 讀），App 依自己的計算實作（`app/ledger_investments.dart`：持股是重放的 `HoldingReader`，交易清單是 `EntryQueryService`，股息是 `ReportService`，`returnsOf` 照舊每天、每次紀錄或行情變動才換一份 `Returns`，收盤價的狀態與走勢是 App 的行情 `SyncJob`）；用詞在 `lib/model/words.dart`（含 `ChartWords`）。寫紀錄的留在 App：買進、賣出、股利經記帳表單寫入，持股重放與 `HoldingCommands`（`_newlyShort`、存檔時的重放，WP-e 另做），券商費用（`ledger_trade_costs`，D136/D146），行情與走勢的抓取（`market_feed.dart`、`price_months.dart`、Android 的 `MarketWorker`）。報酬與走勢的時間閘門仍在 App 的 `test/perf`。還沒用：`valuers`（仍是 App 的 `valueAsTheApp`）、`sheetClaims`；要的話再加回：記帳表單的種類（買進、賣出、股利）、編輯頁（分割、減資）、表單預設值（手續費與稅）、總覽區塊 |
| 4（頁面已搬） | `recurring`：定期交易 | `pages`、`moreEntries` 已用：定期項目 `Recurring` 在 `ledger_entries` 的 `model/recurring.dart`（WP-c2，App 的 `models.dart` 照舊轉出），`lib/calc` 有每期在哪（`recurringPeriodStatus`）、每月的月曆（`monthPlan`）、合計（`RecurringTotals`、`yearlyCosts`、`perMonth`）；頁面（定期交易、管理固定項目、訂閱與固定支出、已暫停）與更多頁的按鈕在 `lib/feature/`，經 `RecurringBook`（`lib/model/recurring_reads.dart`）讀帳本，App 依自己的計算實作（`app/ledger_recurring.dart` 的 `LedgerRecurring`：配對、折合台幣、下一期、入帳草稿都是 `RecurringService` 的，略過、恢復是 `RecurringCommands` 的）；類別圖示、被拒絕的說法與編輯表單由 `RecurringLooks` 交給模組。入帳會經帳本寫紀錄，所以留在 App：`RecurringService`、`RecurringCommands`、`entry_bookkeeping.dart`、開帳時自動入帳與 `held_bookings` 的詢問、項目的表單（`recurring_editor` 等）。還沒用：`settings`；要的話再加回：提醒、備份區段、總覽區塊（啟動時產生紀錄的擴充點，見缺口） |
| 5（已搬） | `budgets`：預算 | `pages`、`moreEntries` 已接上；預算範圍、提醒、總覽區塊、備份區段等擴充點有需要時再加回。`Budget`（每月額度 `limitIn`、從哪個月起算 `countsIn`（評審 81 #2，`since` 唯一被讀的地方）、合併 `mergedWith`、提醒成數的選項 `warningChoices`）與讀取介面 `BudgetSpending`（預算數字讀帳本的窄介面：預算、某月支出與紀錄、分類的上層）在 `ledger_entries`（WP-c2）；`lib/model` 有 `BudgetBook`（預算管理頁另外要的：分類、標籤、設定與刪除額度）；`lib/calc` 有 `BudgetService`（花了多少、結轉、月底預估、每日可花，同一帳本版本與同一天內記住每個預算每月花了多少，評審 81 #7；`BudgetService.of` 每個 `BudgetSpending` 留一份）、`BudgetMonth`、`budgetStatus`；`lib/feature` 有預算管理頁、額度表單、選月份（顯示那年的 12 個 `BudgetMonth` 留到年份、帳本版本或日子變了才重算，R101-10）與新增額度。App 的 `Ledger.budgetSpending` 是 `core/ledger/services/ledger_budget_spending.dart`，總覽、提醒、桌面小工具、存檔後超支的震動都讀 `BudgetService.of(ledger.budgetSpending)`；頁面拿 `app/ledger_budgets.dart` 的 `LedgerBudgets`。計算機、分類圖示與預算狀態的樣子（`budgetLook`，總覽與桌面小工具也用）由 App 經 `BudgetsLooks` 給 |
| 6（已搬） | `reports`：報表 | `pages`、`moreEntries` 已用：財務報表頁與更多頁的按鈕在 `lib/feature/`，期間合計 `PeriodTally`、兩期比較與期間在 `lib/calc/`，經 `ReportReads`（`lib/model/report_reads.dart`）讀帳本，App 依自己的計算實作（`app/ledger_reports.dart` 的 `LedgerReports`：月合計 `tallyBetween`、`ReportService` 的加總、`BalanceService` 的淨資產）；用詞在 `lib/model/words.dart`。要的話再加：`settings`、總覽區塊 |
| 7（匯入已搬） | `import_export`：匯入匯出 | `settings` 已用（「匯入與匯出」設定卡）；匯入欄位、備份區段要的話再加回；匯出單的各範圍筆數用 `exportCount` 從月份索引數，不收集紀錄，按下匯出才 `exportEntries`（R101-10）；`lib/calc` 有匯入的行（帳戶種類、支出正負號 D139/D140、重複判斷）、欄位、發票（含 QR Code）、`Import`、讀檔器 `ImportReader`、`importCsv`、`importCsvApart`、`importInvoices` 與匯出 `toCsv`；`lib/model/import_book.dart` 的 `ImportBook` 是匯入讀帳本的窄介面，App 依自己的帳本實作（`features/import_export/model/ledger_imports.dart` 的 `LedgerImports`，一個答案一個來源）；用詞在 `lib/model/words.dart`。`importCsvApart` 不碰平台與時鐘：在背景執行緒讀 CSV 的 `apart` 與何時讓畫面喘口氣的 `due` 由 App 給。匯入頁、預覽、`import_read_notes` 與「匯入與匯出」設定卡在模組的 `lib/feature/`，經 `ShellPoints.settings` 加到設定頁 |


## App 內部分層

```mermaid
flowchart TB
  subgraph app["app/：組裝"]
    boot[bootstrap · shell · 設定與更多入口 · android 轉接 · demo 預覽]
  end
  subgraph features["features/：13 個功能，各分 model · forms · ui"]
    f[accounts backup categories debts entries import_export<br/>investments（行情） lock overview recurring reminders settings tags]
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
| `ledger/` | 帳本，見下一節；Flutter 只用 `foundation`（ADR-0012） | formatting、diagnostics、time |
| `platform/` | 偏好設定、背景同步工作、開帳、隱私 | ledger、formatting、diagnostics、time |
| `messages/` | 告訴使用者的帳本數值與問題，以及手機回覆的結果（掃描、檢查更新） | ledger、formatting、platform |
| `navigation/` | `Nav`、`AppRoute`、`AppRoutes`、`openFullScreen`（設定頁可帶搜尋到的 `SettingTopic`） | ledger、platform、formatting |
| `widgets/` | 認得帳本的共用元件：紀錄列、選擇器、計算機 | 以上全部 |

狀態的樣子（每種狀態的用詞、顏色、圖示與朗讀，用詞本身在 `packages/design/lib/words/status_words.dart`）在 `lib/design_system/display/status.dart`，在 `lib/src` 之外：它要預算模組的 `budgetStatus`，而 core 不能 import 模組（R86-4、R101-1），所以由功能與 `app/` 引用。

設計系統是 App 之外的套件 `packages/design`（顏色 `AppColors`、字級、圖示、動態、面板、對話框、`Findable`、`EditGuard`，`display/` 寫金額與日期，`words/` 是共用用詞 `Words`、`DoneWords`、`ProgressWords`，設定的搜尋項目 `SettingTopic`）；它不知道帳本，模組的畫面也用它。它的相依只有 `packages/core`：畫面的擴充點 `packages/shell` 建在它上面，不是反過來（ARC-02；`package_dependencies_test` 檢查設計系統一路往下都碰不到 `kernel`、`shell` 或 `packages/ledger/*`）。模型只能用它的 `display/` 與 `words/`（不畫東西的部分）。各條畫面規則（B 家族、設計語法、對話框禁令、色碼禁令）也看這個套件與模組的 `lib/`。

功能裡：`model/` 是資料與計算（不碰畫面，只拿帳本中用到的部分，ADR-0013）；`forms/` 是表單與面板，別的功能可以打開；`ui/` 是頁面，只給自己和 `app/` 用。功能之間不能互相需要（含間接）。規則的唯一來源是 `test/support/layout.dart`。

導覽：每頁是一個 `AppRoute`，`Nav.open` 打開、`app/shell.dart` 決定畫哪頁，返回跟著 `AppRoute.parent`；整頁工作（排序、匯入）用 `openFullScreen`，全 App 唯一自己推路由的地方。表單用底部面板 `showSheet`，選擇器用中間面板 `showPanel`。

## 帳本（core/ledger）

```mermaid
flowchart LR
  page[頁面 / 表單] -- 讀 --> readers["*Reader（11 個）"] & services["*Service（6 個）"]
  page -- 寫 --> commands["*Commands（9 個）"]
  services --> cache[QueryCache] --> readers
  commands --> repos["*Repository：唯一擁有狀態"]
  readers -.介面.-> repos
  commands --> ctx[CommandContext] --> queue[WriteQueue] --> ds[SqlLedgerDataSource] --> db[(EncryptedDatabase)]
  ctx -- Topic --> notify[TopicNotifier] --> page
```

| 層 | 是什麼 | 成員 |
| --- | --- | --- |
| `models/` | 不可變的資料型別，一型別一檔 | Account Category Entry Holding Budget Recurring（在 `modules/recurring`，由此轉出） Trashed |
| `repositories/` | 唯一擁有一種紀錄的狀態；對外只給 `*Reader` | entries accounts categories holdings budgets recurring trash marketData receipts drafts settings（帳本自己的設定：券商手續費折扣與最低手續費，D146） |
| `services/` | 只讀、跨 Repository 的計算，經 `QueryCache` 記住答案 | balance statement report entryQuery recurring integrity · entryValidator；它們用的 runningBalance datedWorth monthTallies（每月的常用項目分組與標籤專案加總在 monthGroups，評審 152）、交給預算模組的 ledgerBudgetSpending、記下讀了哪些主題的 tracked readers |
| `commands/` | 寫入；跨 Repository 的修改用 `UnitOfWork` 一次交出 | entry account category budget recurring holding attachment bookSettings trash |
| `cache/` | `Topic`（資料主題）、`TopicNotifier`、`QueryCache`（讀了哪些主題自動追蹤，主題變了才作廢） | — |
| `journal/` | 分錄（工作包 2.0）：紀錄對應成意圖（`BookMapping`，舊資料形狀 `OldShape`）、整本重放（`replayBook`）、與現行數字比對（`checkParity`）、需要使用者檢視的舊形狀紀錄（`recordsNeedingReview`，D47） | models、cache、repositories、services |
| `persistence/` | `WriteBatch`、`UnitOfWork`、`WriteQueue`、`SqlLedgerDataSource`（只負責讀寫）、`MarketSync`（向交易所與臺灣銀行抓收盤價與牌告、比對後寫進行情列，ARC-03）、紀錄版本與升級、一型別一檔的 JSON；`JournalKeeper` 讓分錄跟著紀錄 | commands 以外全部（組合帳本）；commands 只用其中只依賴 models 的 `WriteBatch` 與 `UnitOfWork`（R93-10） |
| `ledger.dart` | 只做組合與通知：`today` `newId` `watch(topics)` `settled` `problem` `amounts` | — |

依賴只往下：models ← cache ← repositories ← services ← journal ← commands ← persistence 與 `ledger.dart`（組合；commands 只用 persistence 的 `WriteBatch`、`UnitOfWork`）；不用 `part`。

**一筆寫入怎麼走**：`entryCommands.add(e)` → `entries.add` → `holdings.replay`（股數不夠就還原並丟出）→ `CommandContext` 通知 `Topic.entries` 等主題、交出 `WriteBatch` → `WriteQueue` 依序 `keep` 成資料庫一個交易。畫面先生效；寫入失敗時 `problem` 變成 `KeepFailed`，佇列清空後整本重讀，畫面回到實際存下的狀態。

**最近刪除的時間（COR-03，review 137、139）**：`TrashClock`（`core/ledger/trash_clock.dart`）在帳本 meta 記一個只增不減的「計入時間」和上次觀察（手機時鐘、開機名字、開機後經過時間、這兩者是不是手機自己給的 `told`；`trash_clock_kept.dart` 的 `trashClockKeys`。`told` 編進開機名字那個鍵：手機給的存成 `-1 - 名字`，同一次寫入，降版後再升版也不會讀到別的版本留下的 `trashLookTold` 而多算，review 142 LOW-1；舊鍵一律寫 0）。開機名字與經過時間由 `TrashUptime.phone`（一個 `PhoneUptime`，review 142 收成一個掛鉤）讀：`main.dart` 接上 `core/platform` 的 `AppUptime`（`refresh` 是 `read`、`now` 是 `told`）（Android 的 `BOOT_COUNT` 當名字、`SystemClock.elapsedRealtime` 當經過時間，開帳與回到 App 時重讀，中間用 `Stopwatch` 補，只會少算；讀不到時以這次 App 執行當作一次開機，`told` 為否）；沒接上時（只有測試）是 `PhoneUptime.still`，經過時間不動，什麼都不清。打開帳本、回到 App（`Ledger.checkDay`）、刪除時各觀察一次並加上 `credit`（刪除時的觀察不另外寫一次計時，由同一筆寫入的 `keepWith` 寫，review 140 R140-8），一律不超過手機時鐘前進的量（時鐘倒退加 0），其中：同一次開機、經過時間沒有倒退時加經過時間前進的量；兩次都是手機給的（`told`）但不是同一次開機時（review 139 MED-1），經過時間倒退表示上次觀察之後重開過機，至少過了現在的經過時間，經過時間前進（換了名字，或只是 `BOOT_COUNT` 被改）至少過了前進的量，取這個量與 `startAllowance`（1 天）較大的；其他情況（App 執行代替開機、沒有上次觀察）最多 1 天。手機的經過時間在同一次開機內不會倒退，帳本只在畫面所在的 isolate 觀察，所以「倒退＝重開過機」成立；App 執行與手機的觀察即使數字相同也不算同一次開機（review 139 LOW-3）。每筆刪除記 `Trashed.since =（計時名稱, 當時的計入時間）`，計入時間超過 30 天才清（`TrashClock.goneAt`，開帳時在 worker 上判斷）；購買會等垃圾桶裡它的退款也到期再一起清（`dueOfTrash`，開帳與回到 App 同一條規則，review 139 LOW-1、D141）。**不變式**：任何一筆被清掉時，實際經過的時間 ≥ 30 天 − 1 天 ×（其間的開機次數；讀不到經過時間時是 App 冷啟動次數）。理由：每次加的時間不超過實際經過，或 1 天（只在可能重開機的那一步）；刪除項只和蓋章當時或更新的計時寫在同一個交易（`SqlLedgerDataSource.keep`、`_writeApart` 先寫計時）；帳本開著時只有一個計時（重讀沿用 `going`），每次寫入的都是當下的計時，所以存下來的計時一定是蓋章那一刻的後代。計時名稱是隨機數，備份不帶 meta：還原的、從舊版升級的、別的計時蓋章或沒有蓋章的項目，計時不會清它們，開帳時（`decodeBook` 的 `_StampAnew`）改蓋這個計時當下的章並寫回（review 139 LOW-4），從那時起留滿 30 天。救回與重設金鑰沿用計時（`trashClockKeys`）。刪除紀錄的備註（`gone` 架，給之後的同步用）也記下當時的計時（`clock`、`counted`），照計時滿 30 天才丟（`noteGoneAt`），不看手機時鐘（review 139 LOW-2）；沒有記或別的計時的（例如舊版寫的 `{at}`），開帳時補上這個計時當下的 `clock`／`counted` 並寫回，從那時起留滿 30 天，不會在計時已過 30 天的帳本一打開就全丟（review 142 LOW-2）。誠實使用時多久清（`sim.py`，中位數）：每週打開、每週重開機約 118 天，每月打開、每月重開機約 95 天，每次打開之間都重開機時約「打開間隔 × 30」天。測試：`trash_clock_test.dart`、`trash_clock_oracle_test.dart`（亂數對手與誠實使用的 oracle，`test/support/trash_world.dart`）、`trash_clock_regression_test.dart`（review 122、130、134、137 的情境）、`trash_review_139_test.dart` 與 `trash_review_142_test.dart`。

**分錄跟著紀錄（2.0）**：紀錄仍是唯一真相、寫入仍走上面那條路；分錄是由紀錄算出、可整批重建的索引，存在同一個加密檔的衍生資料表（`posting`、`month_sum`…，不進備份）。開帳時若分錄不是由這一版規則、這一個 `revision` 算出（例如舊版 App 寫過紀錄，D49），就在 worker isolate 上整本重放（開帳時與讀帳同一趟：`book_opening.dart`、`journal_rebuild.dart`、`EncryptedDatabase.workApart`，D51；開帳時紀錄每次讀一頁、解碼完就放掉原文（`ApartStore.pagedOn`），帳戶、分類等少量的架整架讀，大帳本的後半由第二個 worker 經同一條連線自己分頁讀，WP4-L10），畫面所在的 isolate 只等待；只差在儲存之後、分錄更新之前 App 被關掉的那幾筆時（每次寫入在同一個交易裡把動到的紀錄記進 `journal_owed`，`oweJournal`；從標記到現在每個 `revision` 都有記、只動到紀錄（帳戶與分類沒變）、不超過 `catchUpMost` 筆），開帳只補記那幾筆，不整本重放（WP4-F，PRF-08；補記失敗時改整本重放一次，標記比 `revision` 新時不採信；開帳清掉到期的最近刪除也記一筆「不動分錄」）；分類帳戶以分類代號為準（D88），股數與 App 同精度（D87）；每次 `keep` 之後，`JournalKeeper` 把變動的紀錄記成分錄，再在背景比對畫面上的數字（餘額、每月收支與分類、持股、卡費、各幣別為零），不同就寫進診斷紀錄（只寫哪種數字，不寫金額）。開帳後比對整本，但上一次整本比對一致時（同一個 `revision`、同一版分錄規則 `journalRules`、同一個 App build `APP_BUILD`、同一天）把這四項記在分錄的 meta（`JournalCompared`、`PostingStore.checked`，`journal.checked.*`；分錄標記一動就清掉），下次開帳四項都相同就不再比（評審 138 R138-1；不是抽樣，沒有改動就沒有新證據；手動或測試建置的 build 0 每次都比；行情不在鍵裡，理由見 ADR-0014 第 2 點，評審 142 LOW-4；四個鍵一次 `SELECT` 讀出）；儲存後只比對這次動到的（`scopeOfWrite`：動到的帳戶從最早那天起的每日餘額、動到的月份與股票，含紀錄改前所在的帳戶、日子與股票（股息、已實現損益的股票代號，與 `RecordsBefore` 記得的舊股票）；帳戶從那天起兩邊都沒有變動時仍比那一天；超過 `scopeReadsUpTo` 筆已記過的紀錄時比對整本；各幣別為零照比），不隨帳本變大（PRF-01）；比對在畫面的 isolate 上分段跑，每段不超過 `workSlice`，冷的帳戶餘額也分段算（`BalanceService.prepareRunning`，PRF-02）。手機空間不足讓分錄重放失敗時（`JournalFaults`，PRF-06），這次執行不再重放、之後的變動也不記，分錄的標記不動，下次打開 App 再整本重放；同時用背景失敗的提示（`QuietStep.journalFull`）請使用者清出空間。開帳清掉到期的最近刪除見上面「最近刪除的時間」。畫面還沒有讀分錄；為什麼留著、何時切換、做不到時怎麼收，見 [ADR-0014](adr/0014-journal-beside-records.md)。

**一次讀取怎麼走**：`balanceService.balance(id)` 先查 `QueryCache`；沒有時計算，計算中讀過的 `Reader` 自動回報主題（`entries`、`accounts`）。之後只有這些主題變動才重算；改預算不會讓餘額重算。

**帳本在記憶體裡（WP4-M1，PRF-04）**：打開的帳本整本放在記憶體。每筆 `Entry` 只把多數紀錄都有的欄位（日期、類型、金額、帳戶、分類、備註、轉入帳戶、商家、標籤）放在自己身上，其餘十八個（股票、手續費、退款、分期、群組、標記…）收在旁邊一個 `_More`，只有其中一個有值才建立；欄位照舊由 getter 讀，金額、JSON、比較方式都不變（`entry_layout_test.dart` 以改版前的答案逐批比對）。一般支出從 240 B 降到 96 B；10 萬筆帳本開好後（分錄、搜尋字都算好）GC 後的 heap 從每千筆 516 KB 降到 377 KB（30 萬筆 506 → 367 KB）。由 `test/perf/heap_gate_test.dart` 守住（VM service 讀 GC 後的 heap，結果穩定；RSS 同一本帳兩次能差數百 MB，只列為參考，見 thresholds.md「What an open book keeps」）。

## 資料格式與升級

- 每列 JSON 帶 `_v`；新欄位一律選填、有預設值。改存法時寫升級函式，開帳時在**一個交易**裡完成，失敗整個還原。
- 帳本自己的設定放在 `setting` 架上（目前只有 `broker`：券商折扣與最低手續費，D146），跟紀錄一樣帶 `_v`、保留新版 App 寫的欄位，所以隨備份走；手機偏好裡留一份副本，從不清除（FIX-R53）：帳本沒有自己的條件時（第一次開帳、或還原 D146 之前的備份）就取手機的；帳本改了就抄回手機，並記下「這份是帳本的」；舊版 App 重寫偏好時會丟掉這個記號，所以記號不見而副本又和帳本不同，表示是在舊版裡改的，取較新的那份、不另外詢問。每次載入、重讀與還原後都會再對一次（`app/phone_broker.dart`）。
- 紀錄的 `mark`（例如 D148 的「改記支出」`readAsSpending`）遇到這一版不認得的值時讀成沒有、原樣保留（R84-9），所以之後的新標記在這一版編輯後也還在。已發布的舊版做不到，屬於已知的舊版限制：
  - 舊版 App 編輯過「改記支出」的那筆支出，標記就掉了；之後再匯入同一個簽號檔，那一行會被當成這筆支出的退款（等於 R80-1 再現），不過下一條的提問也會攔下它。
  - 舊版 App 匯入這一版匯出、帶「改記支出」的 CSV 時，那幾行會以「標記看不懂」略過並列出；要完整匯回，請用這一版或更新的 App。
  - D147 早期組建（09e3077 之前）改記成支出的紀錄沒有標記。再匯入同一個簽號檔時，與帳上沒有標記、沒有退款的消費同日、同額、同帳戶、同備註的正數支出，不會悄悄記成退款：只看這一行要退的那筆消費（同商家），整個檔案讀完、檔案裡沒有那筆消費自己的一行時，預覽照退款讀法先勾選，並寫出那筆消費，說明它也可能就是這行改記的支出（手動記的消費加上同一筆退款，R83-2，照舊記成退款）。取消勾選匯入時，那筆消費會和這次匯入一起標成「改記支出」（復原時一起拿掉），之後再匯入同一個檔案就當作已在帳上，不再問（R88-1 到 R88-3）。
- 匯入怎麼對應帳本（review 105）：整個檔案讀完才對應，一套規則、與行序無關，例子都收在 `modules/import_export/test/calc/import_matching_corpus_test.dart`（reviews 80～105 的每個探針一列），另有隨機帳本與檔案的性質測試。依序：
  1. 「編號」是帳上某筆的，那一行就是那一筆；那一筆不能再被別行認領。
  2. 帳上一筆只對應檔案一行（同日、同類、同額、同帳戶、同備註…）：標「改記支出」的，先給有號檔的正數支出與帶「改記支出」標記的行認領；其他行只認領沒標記的。
  3. 退款對象：寫了的，找帳上或檔案裡那一行（不論那一行是新增或已在帳上）；找不到就略過並說明（R100-3）。沒寫的，照 D139 找同商家消費，先找同日同額同備註的那筆（沒被檔案其他行認領的要提問，R84-9）；絕不退到「改記支出」那筆或被正數支出認領的那筆（R105-1）。
  4. 剩下的才是提問行（D147、R84-9）。
  5. 結果與說明都依檔案的行序。
- 匯入怎麼找帳戶（COR-01、review 118、121、123、125、129）：匯出檔在最後加「帳戶編號」「轉入帳戶編號」兩欄。讀任何一行之前先掃過整個檔案（日期、類型、當沖、標記不合而會被拒的行不算，重複的編號只算一次），然後**先把每個有編號的帳戶找好、建好或列成問題，再讀任何一行**，所以結果不看行序。順序：(1) 帳本有這個編號、幣別也相同，就是它（不論現在叫什麼）：名稱相同且沒封存就直接用；帳本裡已改名（例如 w1「現金」改成「老公現金」，之後只匯出當月再匯入）或已封存就問，它列第一個、題目寫明找到了什麼（「帳戶編號對到帳本的『老公現金』（名稱不同）」或「（已封存）」），不斷言是同一個帳戶（別本帳本的 id 也可能相同，R125-7），絕不默默改記到別的同名帳戶或另建一個（review 123，R123-1、R123-4）；同一個編號在檔案配兩個名稱時，先看帳本已有的行記在它的那個名稱，再看與帳本帳戶名稱完全相同的那個，不看檔案裡誰先出現（R125-5、R129-1）；兩個名稱都對不上（例如只匯出當月、帳本又改了名）就每個都問，它都列第一、題目寫「檔案裡另一個帳戶也對到它」；帳本已有的行全記在別的帳戶的，不算它的編號帳戶，改照 (2)（R129-1）；幣別不同就不是它；(2) 帳本已有的行（以「編號」對到）告訴我們「檔案帳戶（編號＋名稱）→帳本帳戶」：那一行在帳本記在哪個帳戶，只要**幣別與檔案這個帳戶相同**（R123-2，舊版錯記到台幣同名帳戶的美元行不算），不論現在叫什麼（R125-1，例如第一次匯入併進新帳本起始的「現金」、之後改名為「老公現金」）：名稱相同且沒封存就是它；改名或封存就比照 (1) 問，它列第一個、題目寫「先前匯入的幾行記在帳本的『老公現金』（名稱不同）」。只看同名的那個檔案帳戶的行，同一編號另一個名稱的行不算（R125-2）；這次只有帳本已有的行的檔案帳戶，也把它記在的帳戶認走。認走的帳戶不再是檔案其他帳戶依名稱的候選（R129-2）：兩個檔案帳戶都說是同一個帳本帳戶時，它被保留給它們，每個各問一題（它列第一、題目寫「檔案裡另一個帳戶也對到它」，不論改名與否），不會在 (3) 依名稱自動給第三個檔案帳戶，所以檔案帳戶只有在自己那一題選了它才會與別的檔案帳戶併在一起；學到的帳戶已被另一個檔案帳戶依編號認走時（例如只匯出當月時把 w2 選成 w1，之後整本再匯入），同樣列第一來問，不會改依名稱默默新建或記到別的同名帳戶（R129-1）；已有的行記在不只一個帳戶時也問，題目寫「先前匯入的幾行記在帳本的不只一個帳戶」，那些帳戶都列出。依編號找到而問時，候選也列出先前匯入的行實際記在的帳戶與編號的帳戶（R129-4）；(3) 其餘依名稱＋幣別看帳本**原有**、還沒被其他編號認走的帳戶（只有一個帳戶、檔案也只有一個這樣的編號而自動對上的，在列 (1)(2) 的題目之前先認走，所以不會又出現在改名／封存題的候選裡，答了也不會把兩個檔案帳戶併成一個，R125-3）（這一版的檔案沒寫幣別的金額就是新台幣；帳本帳戶名稱前後的空白不算）：都沒有就為每個編號各新增一個帳戶（但先前匯入過、帳本有它的行卻沒有同名同幣別帳戶時，例如舊版把美元行錯記到台幣同名帳戶、美元帳戶又改了名，改為問「先前匯入過，帳本裡卻沒有同名的美元帳戶（可能改了名稱，或舊版把那幾行記到了其他幣別的帳戶），要記到哪一個，還是新增一個？」（寫出幣別，R131-4），列出帳本同幣別、還沒被認走的帳戶，R129-5），**新帳戶直接沿用檔案的帳戶編號**（帳本沒有這個 id、且編號只含英數字與 `-` `_`、最多 64 字時；否則另取新 id，避免像 `X:instalments` 這種會與 journal 的 `acct:X:instalments` 相撞的編號，R123-7）。同一個編號在檔案裡配兩個名稱（或幣別）時當成兩個帳戶，第二個另取新 id，下次再匯入同一份或之後的匯出就用編號對上；只有一個、沒封存、而檔案也只有一個這樣的編號就是它；否則每個編號各問一題，題目附這個帳戶在檔案的前兩行（日期、金額、商家／備註），候選標出帳本裡的最近一筆（沒有就寫「還沒有紀錄」），可選帳本的帳戶或「新增一個『現金』帳戶」。帳本只有一個已封存的同名帳戶時也問。只有名稱的行（舊檔或手寫）最後才處理：一個名稱只有一個帳戶（沒封存）就是它；同名帳戶全是這次新增、而這行寫明的幣別不同，就再新增一個該幣別的；有多個時取同幣別的；金額沒寫幣別時，檔案裡別處有寫幣別（IMP-02 之後的匯出）才當新台幣，整個檔案都沒寫幣別就連外幣帳戶一起問；檔案有寫幣別、這行沒寫、同名帳戶只有外幣帳戶時，這行不匯入並寫明「沒寫幣別的金額是新台幣」，不論帳本有沒有這個帳戶都一樣（R123-3，不再把 NT$100 讀成 US$100）；這次為某個編號新增、id 每次重讀會變的同名帳戶存在時，多一個選項「記到這次新增的『現金』帳戶」（答案是獨立的值 `joinAddedAnswer`，R123-6）；「新增一個『現金』帳戶」一定另建一個，不論之前或之後怎麼回答其他題目，已選的文字也不會變（R125-4），重選別的題目之後這個名稱不必再問時也照樣新增（R129-3）；重選後不再適用的答案（例如「記到這次新增的」，那個新帳戶已不存在）由 `Import.stale` 告訴預覽，預覽把它連同「已選」文字一起清掉，還要問就重新問，畫面顯示的答案一定就是實際的做法（R129-3）；候選包含這次依編號新增的帳戶（id 每次重讀都一樣），但不含 id 每次重讀會變的新帳戶，所以任何答案都能在有限輪內答完。沒寫幣別與明寫新台幣算同一題。仍有候選就在預覽問「要記到哪一個」，答之前什麼都不讀、匯入鈕停用（同 D155 的作法），轉帳的轉出與轉入一次一起問；答案只記在這個檔案，可「重選」。轉帳兩端最後是同一個帳戶時該行不匯入，並在略過的說明裡寫明。預覽裡即將新增的帳戶的紀錄，用新帳戶的名稱與幣別顯示。舊版 App 匯入新檔會略過不認得的兩欄，照舊以名稱對應。帳戶 id 只需在一本帳本內唯一（備份還原是整本取代，沒有跨帳本合併），所以沿用檔案的編號不影響備份與還原。已知限制：(a) 兩本不同帳本的匯出檔，合併成一個檔案匯入空帳本會建立兩個同名帳戶，依序分開匯入時第二本的同名帳戶（帳本只有一個、沒封存）會併入第一本建立的帳戶（新帳本本來就有起始的「現金」，所以實際上兩者都可能併入）；要分開請在題目或匯入後自行調整（R123-8）。(b) 範圍匯出時答過的題目不記住（答案只跟這個檔案），每次匯入仍可能再問（R123-5）；而且範圍匯出裡沒有帳本已有的行，檔案帳戶編號不是帳本帳戶 id 的（例如先前併進同名帳戶、或編號含「:」而另取新 id）在帳本改名後就認不出來，會依名稱另建或記到別的同名帳戶，要等答案能保存後才能解決（R125-1）；同一個編號在檔案配兩個名稱、只匯出當月、帳本又把編號的帳戶改成其中一個名稱時，另一個名稱沒有已有的行可認，會依 (3) 新增，不會問（R131-2）。帳本已有的行以「編號＋名稱＋這行寫的幣別」記下，只用來認同一個幣別的檔案帳戶（R131-1）。會寫幣別的檔案裡，手寫轉帳轉入外幣帳戶的「轉入金額」沒寫幣別時，這行不匯入並說明（與金額欄同一規則，R125-6）。這些不變量由 `import_accounts_property_test`（單次匯入：走遍第一題起每個答案，再以隨機順序、部分作答、重選；改名／封存／檔案端改名後整本或只匯出當月再匯入，原本的帳戶一定自動對上或列在題目裡）與 `import_accounts_history_test`（一兩本來源帳本、同一帳本連續匯入三次，含範圍匯出、兩邊改名、封存、錯記幣別、怪編號、手寫轉帳）以固定種子檢查，判定邏輯在 `test/support/import_accounts_oracle.dart`：每一行（帳上沒有的）都匯入或寫明不是一概拒絕的原因、金額與轉入金額不變、幣別一致、名稱不同或封存的帳戶一定是這個檔案帳戶自己那題選的、檔案帳戶不拆、兩個檔案帳戶併在一起時每個都選過（只有編號或已有的行本來就在那裡的可以例外）、跨次匯入也一樣：檔案裡帳本已有的行顯示某帳戶存著另一個檔案帳戶的舊行時，沒選它就不會被記進去（R131-3）、每個保留的答案都是實際的做法。
- 分類與標籤裡的分隔字（COR-04、COR-05）：分類名稱含「;」「；」、標籤含「、」「;」「；」時，匯出在這些字（以及名稱裡的「\」）前面加「\」，照原樣寫出會讀錯時才加，所以一般檔案和以前一模一樣。匯入看到「\;」這類跳脫就逐字還原；沒有跳脫的舊檔照舊讀，另外拆帳格內若有一段不是「名稱=金額」，就把它接到下一段，讀成名稱含分號的拆帳（例如舊檔的「外食；聚餐=200;飲食=100」），不再變成一個怪分類。
- 有金額卻沒有類型的行（沒有「類型」欄，或該欄空白，review 110 R110-1）的 CSV（D155）：預覽先問「這個檔案的正數是收入還是支出」，答之前什麼都不讀、匯入鈕停用並說明。答「收入」：負數是支出；答案只套用在沒有類型的行，有寫類型的行照寫的讀。答「支出」：每行當成一般（D139 非帶號）的支出，負數是退回（同商家才算退款，否則記收入）。答案只記在這個檔案，換檔重問；不記成全域設定，也不依銀行記住（現有偏好沒有以檔案來源為鍵的作法）。答了之後可在預覽改答，每次都整檔重讀、走同一次對應。因為沒有「支出」行，D139 的帶號判斷與 D147 的提問行都不會出現在這種檔案。
- 版本 2 起紀錄、預算、定期、回收區、拆帳以**分類 id** 存放，分類改名只寫一列（`category_id_migration.dart`）。
- 每個版本留一份它寫出的帳本與備份，每次變更都用密碼打開、還原、比對（ADR-0010）。

## 金鑰與備份

| 項目 | 做法 |
| --- | --- |
| 加密 | SQLCipher；資料金鑰由密碼（Argon2id）、救援碼、指紋金鑰分別包裝，或免密碼存在私有資料夾 |
| 備份格式 | v3：分塊、gzip、AES-256-GCM，AAD 綁定標頭雜湊與塊序；還原前先寫暫存庫檢查 |
| Android 系統備份 | 只帶 `files/cloud/` 的加密帳本，給換手機時還原（ADR-0005） |
| 雲端硬碟 | `drive.file` 權限，有變就每天一份；收據照片另外開 |
| 手機資料夾 | 使用者選的資料夾，每天或每週 |
| 保留 | 每個位置（App 自己的每週備份、手機資料夾、雲端）一樣分層：有備份的最近 7 天各留最新一份、最近 4 週各一份、最近 6 個月各一份（只算有備份的日、週、月，沒有依日期的期限：帳本很少變動時最舊的一份可能早於 6 個月前；`BackupKeeping`，背景工作 `BackupPlan.beyond` 用 App 交給它的同一組數字）。每份備份帶帳本的歷史（lineage：帳本 meta `lineage` 的 48 位元亂數，建帳時產生，每次還原換新，重設金鑰與救回（`salvage`）沿用；寫在標頭 `backupId` 後面的 `~<36 進位>`，標頭欄位不變，舊版照讀）。依歷史分組，同一組裡新舊看帳本 revision（雲端看 Drive 自己的時間），不看手機時鐘；**每段歷史各自分層**，最新的一份一定留下，不同歷史互不影響：哪支手機整理、別段有幾份、時鐘怎麼調都一樣（評審 122 #1 連續還原兩次、#4 兩支手機寫同一個資料夾；評審 130 #3：先前「目前與另一段分層、到第 8 段各留最新」會讓一支手機刪掉另一支的備份）。沒有歷史的舊版備份與這次讀不出標頭的備份都不刪（評審 130 #4、#6：分不出屬於哪段歷史，不拿來讓位；舊版升級後不再增加）。每段最多約 17 份，每還原一次多一段。剛寫好的那份一定留下，刪舊份前先把它讀回來確認完整（帳本 revision 與歷史都對），讀回不對就刪掉剛寫的那份 |
| 到期 | 上次備份時間比現在晚（手機時鐘曾被調快）時視為立即到期，寫完就把紀錄改回正確時間；設定頁也標示為過期 |
| 背景 | 離開時把加密備份放進 `outbox/`，`BackupWorker` 不需金鑰就能送出 |
| 讀帳本 | 備份每次讀一頁、寫一頁（`EncryptedDatabase.readPaged`、`LedgerBackup.writeAll`），同時只有一頁在記憶體；讀的期間從不鎖資料庫，存檔不必等：讀取開始後被改到或刪掉、還沒讀到的記錄，由連線上的 temp trigger 先把舊內容留在記憶體裡，讀到時用舊的（trigger 只在有讀取登記時存在：第一個讀取開始時建立、最後一個結束時刪掉，因為 SQLite 會把 trigger 編進每個改 `rows` 的語句；一次寫入裡的語句各只準備一次，評審 156 R156-1）；之後新增的不讀，所以一份備份一定是開始那一刻的同一個 revision（WP4-L10、評審 144 R144-3、評審 149 R149-1）。旁邊有交易還開著（還原、匯入寫到一半）時，這一頁先等它結束再讀，讀的途中若有新交易改了東西就整頁重讀，所以一個後來被 rollback 的寫入永遠不會被讀進備份（評審 151 R151-1）。已經讀過的頁再被改到，不再留舊內容、也不算進上限（R151-2），還原、匯入等背景寫入也一樣（評審 154 R154-1）：讀取的 worker 讀完一整頁、確認是 commit 過的內容後，把讀到哪裡寫在一塊 native 記憶體（位址記在 temp 表），每一筆寫入在自己的交易裡、改紀錄之前把它帶進 temp 表（`reachPagedReads`）；worker 本身只讀不寫，跑的每個語句都先確認是查詢（`SELECT`／`WITH` 開頭）且 `sqlite3_stmt_readonly`（`pagedSelect`；`BEGIN`、`SAVEPOINT`、`ATTACH`、改設定的 `PRAGMA` 雖然 SQLite 也算唯讀，一樣擋下，評審 156 R156-2），所以同一條連線上其他執行緒的寫入不會被它打亂（評審 153 R153-1、R153-4），旁邊沒有寫入時也沒有任何東西讓一頁重讀（R154-2）。同一條連線由多個執行緒共用，所以程式不讀整條連線共用的「上一個語句改了幾列／最後插入的 rowid」（`changes()`、`last_insert_rowid()`），一律用語句自己的結果（先 SELECT、或 `RETURNING`）；SQLite 的錯誤訊息也可能是別的執行緒的，錯誤紀錄只留錯誤碼（R153-6）。重新過帳 rollback 時連查讀取狀態的那一步也可能被中斷（SQLITE_ABORT_ROLLBACK），一樣整頁重讀，不讓備份失敗（R154-3）。頁讀到一半時 SQLite 不准 DROP INDEX，重新過帳會等那一頁讀完再做（R153-2）；旁邊的交易開著時，一頁最多等十分鐘，App 上鎖則立刻停（R153-3）。讀取的登記、trigger 的建立與丟掉、釋放那塊 native 記憶體，都不在交易裡做：在寫入的 callback 裡（或本 isolate 的重新過帳交易開著時）要求讀取，會等交易結束才開始；讀完的忘記與釋放也延到交易結束，免得 rollback 把登記帶走而記憶體永遠不釋放，或把已釋放的位址帶回來（評審 157 R157-1）。只有途中改了超過 2,000 筆還沒讀到的記錄（匯入、還原）才從頭重寫。讀完最後一頁就放開資料庫，照片之後才封存；讀的途中 App 上鎖（`close`），讀取在下一頁停下（旁邊另有背景工作在跑時，等它做完就叫停，評審 149 R149-2），檔案立刻放開，下次解鎖不會遇到「使用中」。離開 App 時雲端副本、outbox 的備份（含照片）與給雲端硬碟的副本（不含照片）一起從同一次讀取寫出（`keepOnLeaving`），不再讀三次（R144-2）。格式不變，舊版照讀 |

細節：`infrastructure/vault/README.md`、[android.md](android.md)。

## 外部資料

每種資料一個免費、免帳號的來源；查不到就說查不到，舊值標示日期。

| 資料 | 來源 |
| --- | --- |
| 上市收盤 | 證交所 `STOCK_DAY_ALL`，缺時 `STOCK_DAY` 月報 |
| 上櫃收盤 | 櫃買中心每日收盤 |
| 走勢圖 | 證交所、櫃買月報，上市股票較早的月份也查證交所年報（請求帶股票代號），讀過的月份以帳本金鑰封存在 `prices.sealed`（`PriceMonths`），金鑰不符（還原、重設金鑰後）就刪掉重抓 |
| 匯率 | 臺灣銀行牌告 CSV，讀成 `FxRate`（整數比例）；行情列存 double，每次換算先取回 1/1,000,000 的整數步（`scaledRate`），之後全用整數、最後才取位；換算的算式只在 `packages/core/lib/fx/conversion.dart`（ARC-06），App 的 `MarketDataRepository` 只決定用哪一天的牌價。牌告最多 5 位小數，六位小數以內的匯率經 double 存放一點不差（`fixed_point_test`，ARC-03） |

不做盤中行情：正式來源要付費簽約。

## 由測試守住的規則

| 規則 | 在哪 |
| --- | --- |
| core 各部分、功能之間、帳本內部的依賴方向；core 不 import 模組套件，經由 App 的 `lib/design_system/` 間接也不行（R86-4、R101-1，沒有例外清單）；模型與帳本只用 Flutter 的 `foundation`（R93-9）；`persistence/` 不用 commands（R93-10）；只有 `openFullScreen` 推路由；範例帳本只在 `app/demo/`；App、每個模組與每個套件的 `lib/` 都不位移 32 位以上（寫成數字或具名常數都算）、不用超過 32 位的遮罩（`& 0xffffffff`、九位以上的十六進位；`BigInt` 不算，例外寫 `Exception to web bits:`），因為網頁版的位元運算只有 32 位（R102-1、R107-4） | `test/rules/layers_test.dart` |
| 色碼、字級數字、轉型、依賴整本帳本的檔數（模型為 0） | `tooling/architecture_checks/test/app_syntax_test.dart` |
| 設計系統：按鈕、退場元件、字級縮放、圓角與間距、動畫、共用詞 | `tooling/architecture_checks/test/app_design_syntax_test.dart` |
| 每頁 48 dp、有名稱、念成按鈕就按得下；200% 字級不溢出 | `test/rules/accessibility_test.dart`、`layout_*_test.dart` |
| 捕捉的錯誤要記錄或說明；訊息不含原始例外 | `test/rules/error_rules_test.dart` |
| 舊名稱不回來 | `test/rules/naming_test.dart` |
| 檔案、函式長度（參考值，超過要標明） | `layers_test`、`code_size_test` |
| 從未被測試執行的類別與函式只准變少 | `bin/declaration_coverage.dart`（CI） |
| 每個套件的行覆蓋率不低於 `tooling/coverage_floors.json`；沒有任何測試載入的 `lib/` 檔案以 0 計入並列出 | `bin/check_coverage.dart`（CI） |
| 被排除在分析之外的路徑都有 PR 檢查 | `exclusions_test` |
| 套件不碰平台、lockfile 一致 | `tooling/architecture_checks` |
| 文件的相對連結、`#` 標題錨點與摘要行有效 | `tooling/docs/check_docs.py`（`docs.yml`） |
