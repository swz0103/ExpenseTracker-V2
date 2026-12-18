# ADR-0012：帳本暫不移出成純 Dart 套件

- 狀態：採用（2026-11-19）
- 部分由後來的模組化取代（2026-11-22 起）：紀錄的資料型別搬到 `packages/ledger/entries`，帳戶與分類搬到 `packages/ledger/accounts`（[D142](../decisions.md#d142)，2026-12-01），分錄核心是 `packages/kernel`（分錄移除後只剩模組的擴充點，見 [ADR-0014](0014-journal-beside-records.md)），都是純 Dart 套件。`Ledger` 與它的 Repository、Service、Commands 仍在 App，本篇對它們的決定與重新評估的條件不變。
- 相關：ADR-0003（分層規則）、ADR-0008（帳本聚合）、ADR-0015（資料層哪些搬出 App）

## 背景

`apps/expense_tracker/lib/src/core/ledger` 當時有 55 個檔、約 7,100 行（2026-12-16 重量時 96 個檔、21,553 行，見下方；現在的數字看 `tooling/architecture_checks/bin/status.dart` 每次 CI 量出的「現況」表），是整個 App 的資料核心。移到 `packages/` 成為純 Dart 套件，可以讓「帳本不碰畫面」由編譯器保證，也能用 `dart test` 單獨測試。要不要搬，先量再決定。

## 量測（2026-11-19，這台開發機）

| 項目 | 結果 |
| --- | --- |
| 帳本用到 Flutter 的檔案 | 6 個，全部只用 `package:flutter/foundation.dart`：`ChangeNotifier`、`ValueNotifier`、`Listenable`、`mapEquals` |
| 帳本用到 App 其他部分 | `core/formatting`（金額、日期、JsonFields）、`core/diagnostics`（錯誤紀錄、效能監看）、core/models（當時的資料夾） |
| 帳本相關的 71 個測試檔，以 `flutter test` 跑 | 26.5 秒 |
| 單跑一個檔：`flutter test` ／ 純 Dart 套件的 `dart test` | 2.6 秒 ／ 1.0 秒 |

## 重新量測（2026-12-16）

| 項目 | 2026-11-19 | 2026-12-16 |
| --- | --- | --- |
| `core/ledger` | 55 個檔、約 7,100 行 | 96 個檔、21,553 行 |
| 用到 Flutter 的檔案 | 6 個，全是 `package:flutter/foundation.dart` | 9 個，全是 `package:flutter/foundation.dart`（規則仍守住） |
| 帳本相關測試（下方的指令） | 71 個檔 26.5 秒 | 126 個檔、1,864 個測試 148 秒；只跑 `test/core/ledger`（65 個檔、915 個測試）71 秒 |

2026-12-16 是同一台 4 核開發機，量的時候還有其他程式在跑測試（負載 5–9），時間只能看量級：負載低時曾量過 `test/core/ledger` 54.7 秒。表中的數字是當天的量測，之後不再更新；現在的檔數、行數與用到 Flutter 的檔數由 `tooling/architecture_checks/bin/status.dart` 每次 CI 量出，寫在「現況」摘要的「帳本（core/ledger）」一列。

**帳本相關測試**指的是這個指令，在 `apps/expense_tracker` 下：

    flutter test --concurrency=2 --exclude-tags timing test/core/ledger test/scenarios/ledger

固定兩個並行，不同核數的機器才比得起來；計時關卡（`timing` 標籤）另外跑，不算在內。

## 決策

現在不搬。

- **好處小。** 只有在單跑一個檔時省約 1.6 秒；整批測試本來就平行跑。
- **代價不小。** `Ledger` 本身是 `ChangeNotifier`，所有畫面都靠它更新；搬出去要另寫一套通知介面，再在 App 端轉接。錯誤紀錄、效能監看也得一起搬，或改成由外部注入。改動面廣，換來的只有上面那一點好處。
- **邊界改由規則守住。** `layers_test` 已規定帳本只能依賴 `text`、`diagnostics`、`time`；這次再加一條：帳本只能用 Flutter 的 `package:flutter/foundation.dart`，不能碰 `widgets`、`material` 或平台通道。這樣將來真的要搬時，不會比今天更難。

## 何時重新評估

符合任一項就重新評估：
- 帳本要給 App 以外的程式用（例如電腦版匯入工具、伺服器）。
- 帳本相關測試（上方的指令）整批超過 60 秒。2026-12-16 量到 148 秒（在負載下），已經超過；是否搬出尚未重新評估，評估時要先在沒有其他負載的機器上重量一次。
- 帳本開始需要 `package:flutter/foundation.dart` 以外的 Flutter 程式庫。

## 後果

- 帳本留在 App 內，現有的 import 與測試不動。
- 新規則在 `layers_test`：`core/ledger` 只能 import `package:flutter/foundation.dart`。
