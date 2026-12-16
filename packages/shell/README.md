# shell

> 畫面的骨架（Flutter 套件）：App 的頁面讀取、模組加入的具型別擴充點，以及模組頁面拿到的那一小塊帳本。依賴 `core`、`design`、`kernel`、`ledger_entries`。

## 做什麼

- 擴充點 `ShellPoints`（掛在 kernel 的 `Contributions` 上，寫法 `contributions.on(point).add(owner, item)`）：模組的頁面（`pages`）、「更多」上的按鈕（`moreEntries`，`MoreGroup`／`MoreOrder` 排序）、某種帳戶的專屬頁（`accountPages`）、設定卡片與可搜尋的主題（`settings`）。同一個鍵加兩次會被拒絕（`DuplicateContribution`）。
- 模組頁面看到的帳本（`book.dart`）：唯讀的 `BookView`（帳戶 `BookAccount`、餘額、紀錄、`watch(BookTopic)` 只在相關資料變動時重建）、少數允許的改動與流程 `BookEdits`、到其他頁的 `ShellNav`。App 在自己的帳本上實作它們，模組看不到帳本本身。

## 對外入口

| 入口 | 內容 |
| --- | --- |
| `points.dart` | `ShellPoints`、`ShellPage`、`MoreEntry`、`MoreGroup`、`MoreOrder`、`AccountPages`、`SettingsItem`（並匯出 `book.dart`） |
| `book.dart` | `PageKey`、`BookTopic`、`BookAccount`、`BookView`、`BookEdits`、`ShellNav` |

## 不做什麼

- 不含任何頁面或計算；只宣告已有使用者的擴充點，其餘的設計記在 [docs/architecture.md](../../docs/architecture.md)。
