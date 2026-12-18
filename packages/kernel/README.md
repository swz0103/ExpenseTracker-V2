# kernel

> 擴充點（contribution point）的登記處，純 Dart、不依賴任何套件：模組把頁面、按鈕、設定加到點上，App 從點上讀。

## 做什麼

- 擴充點 `ContributionPoint`，寫法 `contributions.on(point).add(owner, item)`：兩步，讓點先決定型別，形狀不對的項目在加的當下就編譯不過。
- 點可以要求每個項目的鍵不重複（`keyOf`，同一個模組裝兩次丟 `DuplicateContribution`），也可以給排序（`orderOf`，`Contributions.sorted` 依它讀，同序時依擁有者名稱）。
- 擁有者 `OwnerId`；App 裝模組時給的 `ModuleHost`（目前只有依鍵讀設定 `setting`）。

## 不做什麼

- 不宣告畫面的點（在 `packages/shell` 的 `ShellPoints`）；不認得任何模組。
- 曾經放著的分錄（`Journal`、`BookReader`、資產負債的 `sheetClaims`、估值的 `valuers`）已於 2026-12 移除（[ADR-0014](../../docs/adr/0014-journal-beside-records.md) 的結論）。
