# ledger_captures

> 自動帶入模組（Flutter 套件）：把手機的刷卡通知、銀行的信與帳單、財政部的載具信、券商的日對帳單讀成一筆一筆等確認的消費與股票交易，放在「通知匣」，勾好一次入帳。依賴 `core`、`domain`（發票檔與 PDF 的讀法）、`design`、`kernel`、`shell`、`ledger_entries`，不依賴其他模組。

## 做什麼

- `calc/`：
  - `NoticeReader` 是讀得懂的銀行通知，一家一個；`MailReader` 是讀得懂的信，一種一個；PDF 由 `domain` 的 `pdf.dart` 打開：帳單由 `billOn` 把字放回各欄，日對帳單交給 App 給的 `TradesReader`。
  - `draftsOf` 算出每一筆入帳後的樣子：末四碼對到哪張卡、店名與分類、像不像已經記過了。`groupsOf` 一張卡一組，發票自己一組。
  - `sureOf` 挑出什麼都不用問的，給「刷卡自動入帳」用；股票交易從來不算。
  - `tradesIn` 算出每一筆股票交易入帳後的樣子：哪一檔、帳本裡有沒有、另一封信說過沒有、賣的是不是比持有的多。
- `model/`：`CapturesBook`（讀寫帳本）與 `CaptureSources`（從哪裡聽到消費、有沒有開自動入帳）是窄介面，由 App 實作；`TradesBook` 是股票交易要問帳本的（交割帳戶、名稱對到的代號、持有的股數）；`CaptureWords` 是用詞，`NoticeWords` 是銀行通知的寫法。
- `feature/`：通知匣 `CapturesPage`、處理過的 `CapturesDonePage`，與「設定 › 匯入與匯出」的三張卡 `AccessCard`、`MailCard`、`SelfBookingCard`；要密碼的兩種信各有一頁 `BillSheet`、`StatementsSheet`，共用 `LockSheet`。

## 加一家銀行

1. 要有那家 App 的通知原文，記在 [SAMPLES.md](SAMPLES.md)；沒有樣本的不加。
2. `NoticeReader` 加一項：App 的套件名、只有刷卡通知才有的標記、怎麼讀。
3. Android 的 `CardNotices.APPS` 加同一個套件名與標記（`NativeWords`）；`notice_adapter_test` 對照兩邊一致。
4. 設定裡的說明 `CaptureWords.accessReads` 寫到的銀行、[隱私權政策](../../docs/privacy.md) 一起改。

## 規則

- 看不懂的不猜：外幣、退款、日期或金額不對的，留原文給人看。
- 信是誰寄的，不聽信自己說：`senderOf` 看 Gmail 收信時寫下的檢查結果。沒通過的照讀，標「未驗證」，不先勾也不自動入帳。
- 一封信最多收 500 筆，多的用一列說還有幾筆。
- 讀信分兩步：`MailReader.read` 只看信，慢的都在這裡，由 App 放到畫面以外的執行緒；`MailRead.newIn` 才對帳本。信是外人寫的，讀法只從頭看一遍。
- 店名與分類照你上次怎麼記；發票沒寫誰付的，記在你選的帳戶（`CapturesBook.lastPayer`）。
- 帳單只留帳本還沒有的那幾筆。
- 股票交易一律等人按；帳本裡已經有的、另一封信說過的標出來，不先勾。照成交日入帳，交割日只顯示。
- 帳單與對帳單各有自己的密碼，一封都打不開才清掉那一個，不試別的。打開過的就留著，打不開的那封列成讀不出來：誰都能寄一封用別的密碼鎖的信。
- 兩則通知是不是同一筆，由 `ledger_entries` 的 `Capture.sameAs` 判斷。

## 不做什麼

- 不碰手機、不連線：收通知在 Android 的 `CardNotices.kt`，權限與讀信在 App 的 `features/captures/`。
- 不自己入帳：這裡只說哪幾筆夠確定，寫進帳本的是 App 的 `CaptureIntake`。
- 不解壓縮、不存密碼、不讀對帳單的版面：`Inflate`、密碼和 `TradesReader` 由 App 給（`MailDesk`）；版面的讀法在 `ledger_investments`，兩個模組不互相依賴。
