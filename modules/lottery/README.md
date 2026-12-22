# ledger_lottery

> 發票對獎模組（Flutter 套件）：把帳本裡有發票號碼的支出，和每期的中獎號碼對一遍，說中了多少、哪一張、怎麼領。依賴 `core`、`design`、`kernel`、`shell`、`ledger_entries`，不依賴其他模組。

## 做什麼

- `calc/`：`DrawPeriod` 是一期（單數月和它的下一個月）：隔月 25 日開獎，再隔月 6 日起可以領三個月。`WinningNumbers` 是一期的號碼，`prizeOf` 說一個號碼中哪一獎（只給最大的一個），`readNumbersFeed` 讀財政部的檔案，讀不懂的那期略過、其他照樣讀。`PeriodCheck` 把一期的發票對過一遍；同一張發票拆成好幾筆時只算一張。
- `model/`：`LotteryBook` 是讀帳本與號碼的窄介面，由 App 實作；`LotteryWords` 是模組的全部用詞。
- `feature/`：頁面 `LotteryPage`、自己輸入號碼的表單 `typeNumbers` 與更多頁的按鈕；`LotteryModule.install` 把它們加到 `ShellPoints`。

獎別、金額、開獎日、領獎期間與扣稅的門檻是財政部的規定（2026-12-22 查過）。規定改了要改 `Prize` 與 `DrawPeriod`；代發獎金的單位約三年換一次，寫在 `LotteryWords`。

## 對外入口

程式都在 `lib/src/`（`calc/`、`model/`、`feature/`）；模組外只 import 下面的入口檔（[ADR-0016](../../docs/adr/0016-module-entry-files.md)），由 `package_dependencies_test` 守住。

| 入口 | 給誰 | 匯出（`lib/src/` 下） |
| --- | --- | --- |
| `lib/ledger_lottery.dart` | App 的 `lib` | `calc/` 三個檔、`model/lottery_book.dart`、`model/words.dart` |
| `lib/feature.dart` | App 的組裝點 `app/modules.dart` | `feature/lottery_module.dart`、`feature/lottery_scope.dart` 的 `LotteryPages` |

## 不做什麼

- 不連線、不存檔：下載與保存號碼在 App 的 `features/lottery/`，連線的主機寫在 [隱私權政策](../../docs/privacy.md)。
- 不對「雲端發票專屬獎」：那些號碼有幾百萬組，不在財政部的這個檔案裡，頁面上會說。
- 不記得哪張已經領過：帳本裡沒有這個欄位，領了獎金可以自己記一筆收入。
