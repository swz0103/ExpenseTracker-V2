# ledger_rates

> 匯率模組（Flutter 套件）：一筆台幣在 26 個地方各換多少，或反過來；每個幣別這一週漲跌多少、這一年的走勢。依賴 `core`、`design`、`kernel`、`shell`，不依賴其他模組。

## 做什麼

- `calc/`：`Exchange` 是正在換算的那一筆（多少錢、哪個幣別、哪個方向）。`RateDays` 是最近幾天的匯率，說得出最新的一天和跟一週前比漲跌多少；某一天少了某個幣別時，用它自己最近的那天。`RateLine` 是一個幣別一年的走勢，切成一個月、三個月、半年或一年來看。
- `model/`：`RatePlaces` 是有哪些地方、分在哪一洲、一開始看哪幾個；`RatesBook` 是讀匯率與保存選擇的窄介面，由 App 實作；`RateWords` 是模組的全部用詞。
- `feature/`：`RatesPage`（上面換算、下面每個地方一張小卡）、選地方的面板、點進去的走勢頁 `RateTrendPage`，與更多頁的按鈕；`RatesModule.install` 把它們加到 `ShellPoints`。

地標和國旗是 `packages/design` 的 `lib/places/` 用程式畫的，不是圖檔。

## 對外入口

程式都在 `lib/src/`（`calc/`、`model/`、`feature/`）；模組外只 import 下面的入口檔（[ADR-0016](../../docs/adr/0016-module-entry-files.md)），由 `package_dependencies_test` 守住。

| 入口 | 給誰 | 匯出（`lib/src/` 下） |
| --- | --- | --- |
| `lib/ledger_rates.dart` | App 的 `lib` | `calc/` 三個檔、`model/` 三個檔 |
| `lib/feature.dart` | App 的組裝點 `app/modules.dart` | `feature/rates_module.dart`、`feature/rates_scope.dart` 的 `RatesPages` 與 `TypeSum` |

## 不做什麼

- 不連線、不存檔：下載與保存在 App 的 `features/rates/`，連線的主機寫在 [隱私權政策](../../docs/privacy.md)。
- 不給銀行的買賣價：來源是各國央行每天公布的一個中間價，真的去換會差一點。
- 不動帳本：外幣帳戶的淨值用的是帳本自己的匯率（`core/ledger` 的行情），這一頁只給人看。
