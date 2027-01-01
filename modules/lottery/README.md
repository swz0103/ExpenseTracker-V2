# ledger_lottery

> 發票對獎模組（Flutter 套件）：把帳本裡有發票號碼的支出，和每期的中獎號碼對一遍，說中了多少、哪一張、怎麼領。依賴 `core`、`design`、`kernel`、`shell`、`ledger_entries`，不依賴其他模組。

## 做什麼

- `calc/`：`DrawPeriod` 是一期與它的開獎日、領獎期間；`WinningNumbers` 是一期的號碼，`prizeOf` 說中哪一獎，`readNumbersFeed` 讀財政部的檔案；`PeriodCheck` 把一期的發票對過一遍。
- `model/`：`LotteryBook` 是讀帳本與號碼的窄介面，由 App 實作；`LotteryWords` 是用詞。
- `feature/`：頁面 `LotteryPage`、自己輸入號碼的表單 `typeNumbers`。

## 規則

- 一期是單數月和它的下一個月：隔月 25 日開獎，再隔月 6 日起可以領三個月，最後一天放假就順延到下一個上班日（放假日由 App 給，和繳款日用同一張表）。
- 同一張發票拆成好幾筆只算一張，一個號碼只給最大的一獎；讀不懂的那期略過，其他照樣讀。
- 獎別、金額、日期與扣稅門檻是財政部的規定，改了要改 `Prize` 與 `DrawPeriod`；代發獎金的單位約三年換一次，寫在 `LotteryWords`。

## 不做什麼

- 不連線、不存檔：下載與保存號碼在 App 的 `features/lottery/`；號碼不進備份，隨時可以再下載。
- 不對「雲端發票專屬獎」：那些號碼有幾百萬組，不在財政部的這個檔案裡，頁面上會說。
- 不記得哪張已經領過：領了獎金可以自己記一筆收入。
