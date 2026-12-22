# ADR-0008：帳本拆成 Repository、Service 與 Commands，每份狀態只有一個擁有者

- 狀態：採用（2026-11-15）；2026-11-19 完成；現況見 [帳本](../architecture/ledger.md)
- 部分由模組化取代（2026-12）：`BudgetService` 搬到預算模組（`modules/budgets/lib/src/calc/`），帳本只給它讀帳本的窄介面 `Ledger.budgetSpending`；`Recurring`、`Budget`、`Account`、`Category` 的型別搬到 `packages/ledger/*`。其餘的角色與規則不變。
- 補充：ADR-0001、ADR-0003；名稱依 [conventions.md](../conventions.md)

## 背景

審查時 `Ledger` 是一個類別：2,282 行、9 個檔（一個 `part` 加 8 個 `extension`）、約 150 個成員、13 個集合。`part` 讓九個檔共用私有狀態，所以「每檔 600 行以內」的規則只是形式上滿足。實際的問題：

- 快取失效是手寫的：`_forget` 逐一清 8 個可空欄位，每個查詢另在 `on:` 手動宣告依賴；漏一個，畫面就顯示舊數字。
- 修改多筆紀錄時，先複製五個清單、改完再逐筆比對 `identical` 找出變動，改一個分類顏色也要掃過全部紀錄。
- 寫入佇列、草稿、收據、隱藏金額、行情、持股重播都在同一個類別裡，沒有一份狀態能獨立測試。

## 決策

1. **依主題拆成三種角色**（領域驅動設計與 CQRS 的標準角色）：
   - **Repository** 擁有狀態：`EntryRepository`、`TrashRepository`、`AccountRepository`、`CategoryRepository`、`BudgetRepository`、`RecurringRepository`、`MarketDataRepository`、`HoldingRepository`、`DraftRepository`、`ReceiptRepository`。對外是只讀的 `*Reader` 介面；改狀態的方法只有 Commands 拿得到。
   - **Service**（Domain Service）只讀、不持有狀態：`BalanceService`、`StatementService`、`BudgetService`、`RecurringService`、`ReportService`、`NameService`（標籤、商家與分類的清單）、`SearchService`（搜尋；這兩個 2026-12-21 從 `ReportService` 與 `EntryQueryService` 分出來）、`EntryValidator`。
   - **Commands**（CQRS 的 Command）負責寫入、協調多個 Repository：`EntryCommands`、`AccountCommands`、`CategoryCommands`、`BudgetCommands`、`RecurringCommands`、`HoldingCommands`、`AttachmentCommands`。

   成員見 [帳本](../architecture/ledger.md#分層)。
2. **Repository 只改自己的狀態。** 動到好幾個 Repository 的指令（記一筆投資、合併分類、刪除帳戶）由 Commands 開一個 `UnitOfWork`（Fowler 的 Unit of Work），各步驟把動到的紀錄與還原動作登記進去；全部成功才組成一個 `WriteBatch` 交給 `WriteQueue`，任何一步失敗就逐一還原。不再先複製再事後比對差異。
3. **Service 只讀。** 快取由 `QueryCache` 管：查詢執行時記下它讀了哪些 Repository，那些 Repository 變動就自動作廢，不再手寫 `on:`。
4. **變動主題與 Repository 一對一**：`Topic` 的每個值對應一個 Repository，畫面用 `watch` 訂閱的粒度不變。
5. **一個檔案一個類別，不用 `part`。** 各 Repository 放在 `repositories/`，彼此只透過建構子注入的介面溝通。
6. **`Ledger` 只剩接線**：組合 Repository、Service 與 Commands、通知畫面、持有 `WriteQueue`。除了 Reader、Service 與 Commands，直接留在 `Ledger` 的成員不超過 25 個，其餘一律經由它們，例如 `ledger.accounts.byId(id)`、`ledger.balanceService.balance(id)`、`ledger.entryCommands.add(entry)`。

   原本寫 15 個，是拆分前的估計；拆完實際是 24 個，而且沒有測試守住。逐一檢查後，這 24 個都屬於接線本身，搬到某個 Repository 反而要讓它知道不屬於它的狀態（時鐘、寫入佇列、通知），所以上限改成實況，並由 `test/rules/ledger_members_test.dart` 逐一列名計數：新增一個直接成員要同時改這裡和那份清單，或者放進它所屬的 Reader、Service、Commands。
   - 帳本的生命週期：`dispose`、`resetTo`、`checkDay`、`settled`、`keptAll`、`dataSource`。
   - 變動通知與查詢快取：`revision`、`revisionOf`、`watch`、`notifyListeners`、`remember`。
   - 第 7 點的共同語彙：`today`、`newId`、`account`、`category`、`holding`、`loanOf`。
   - 各畫面共用、沒有 Repository 擁有的狀態：`problem`、`amounts`、`billing`、`transferDrafts`。
   - 要用到時鐘或待檢查索引的讀取：`trashDaysLeft`、`recordsNeedingReview`、`recordsMovedAside`，以及在第一個畫面之後分段先建好待檢查索引的 `prepareReview`（索引是 `Ledger` 私有的，交給任何 Service 都要讓它知道寫入通知；第 25 個）。
7. **保留的外觀**：`today`、`newId`、`account(id)`、`category(name)`、`holding(code)` 呼叫了上百處，且是整個 App 的共同語彙，留在 `Ledger`。

## 依賴方向

```
models
  ↓
Entry  Trash  Account  Category  Budget  Recurring  MarketData  Draft  Receipt   （Repository，彼此不引用）
  ↓
Holding（讀 Entry、MarketData）        BalanceService（讀 Entry、Account、MarketData）
  ↓
StatementService  BudgetService  RecurringService  ReportService  EntryValidator   （只讀）
  ↓
Commands（EntryCommands …，用 UnitOfWork 協調）
  ↓
Ledger（接線、通知、WriteQueue）
```

上層可以讀下層，下層不知道上層；同一層的 Repository 不互相引用，要一起動就由 Commands 協調。

## 守住的方式

- `test/scenarios/ledger/ledger_cache_consistency_test.dart`：隨機修改後，暖機的帳本與新建的帳本回答一致；拆分的每一步都要全綠。
- `layers_test` 新增：`core/ledger/` 內不得有 `part`；依上圖的邊檢查 import，多一條邊就失敗。
- 每個 Repository 各有單元測試：自己的不變式、失敗時不留下半個狀態。
- `test/rules/ledger_members_test.dart`：`Ledger` 的直接成員逐一列名，不超過第 6 點的上限。

## 後果

- 改一個 Repository 不會牽動其他 Repository；快取漏失效的整類問題由機制消除，不靠記憶。
- 記一筆的效能可以只更新 `EntryRepository` 的索引（增量），而不是全部重建。
- 分類改用 id 只會動到 `CategoryRepository` 與引用它的幾個 Repository。
- `ledger.accounts` 這類既有的清單成員改成 Repository（`ledger.accounts.all`），約 113 個檔要改呼叫；分析器會逐一指出，不會有靜默的遺漏。
