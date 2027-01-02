# Extra 記帳

一個 Android 記帳 App：日常花費、信用卡、台股與股息、預算、定期扣款，都記在同一本帳裡。資料只存在你的手機，整本加密，不用註冊帳號。

**[下載最新版](https://github.com/swz0103/ExpenseTracker-V2/releases/latest)** · [安裝說明](#安裝與更新) · [資料與隱私](#資料與隱私)

<img src="docs/images/hero.png" alt="Extra 記帳的畫面：首頁、記一筆、財務報表、投資、預算管理" width="100%">

## 記帳與報表

記一筆有支出、收入、轉帳、投資四個分頁，常用的組合點一下就帶入。一筆可以拆成好幾個分類，也能標成代墊、附上收據照片，或掃紙本發票的 QR Code。

首頁一眼看到本月結餘、預算剩多少、哪天要扣款。財務報表分成收支、分類、比較、習慣四種看法，可以按月、季、年或自訂期間看。

<p align="center">
  <img src="docs/images/daily.png" alt="紀錄、報表分類、報表習慣" width="80%">
</p>

## 帳戶、信用卡與代墊

現金、電子支付、銀行、信用卡分組排好，淨資產一目了然。信用卡依結帳日與繳款日算帳單，分期、回饋、年費、額度使用率都對得上銀行帳單。幫朋友付的錢、借出去或貸款，都有自己的頁面追蹤。

<p align="center">
  <img src="docs/images/accounts.png" alt="帳戶、信用卡、代墊與借貸" width="80%">
</p>

## 台股與股息

記買進、賣出、配股、減資，自動算手續費、證交稅與二代健保。收盤價每天從證交所、櫃買中心更新。每一檔都有走勢圖，標出你每次買進的位置；股息會推估未來 12 個月。

<p align="center">
  <img src="docs/images/investing.png" alt="投資持股、一檔持股、股息" width="80%">
</p>

## 預算與定期扣款

每月預算可以分到分類與標籤，看每天還能花多少、月底大概會剩多少。訂閱、房租、保險這類固定支出到期會自動入帳；好幾天沒開 App、累積超過一期時，先列出待補記的期數，你確認後才一次補記。

<p align="center">
  <img src="docs/images/planning.png" alt="預算管理、定期交易、定期交易的全部項目" width="80%">
</p>

## 深色模式

跟著手機切換，也可以自己選。深色下的文字與色塊都調得比較柔和，晚上看不刺眼。

<p align="center">
  <img src="docs/images/dark.png" alt="深色模式的首頁、財務報表、一檔持股" width="80%">
</p>

## 還有

- **自動帶入**：刷卡通知、銀行的消費彙整信與電子帳單、財政部的載具發票、券商的日對帳單，先收進「通知匣」，勾一勾一次入帳。目前讀國泰世華與國泰證券的，都要自己開啟。
- **提醒**：每天早上一則當天的扣款、卡費和開獎；在通知上按一下就能記好，不用打開 App。
- **桌面小工具**：看今天還能花多少，常記的按一下就記好。
- **發票對獎**：掃過和匯入的發票，開獎後自動對。
- **存錢目標**：算出每個月該存多少、跟不跟得上。
- **匯率**：26 個國家的即時匯率與換算，一週漲跌、一年走勢。
- **月結回顧**：每月初用幾張卡回顧上個月，可以存成圖片。
- **匯入匯出**：CSV 與財政部電子發票；匯出的紀錄可以完整匯回。

全部功能、目前沒有的與已知限制，見 [App 能做什麼](docs/product.md)。

## 資料與隱私

- 帳本整本加密，只存在你的手機；沒有帳號、沒有伺服器，也沒有廣告或追蹤程式。
- 備份都是加密檔，可以存到手機資料夾或 Google 雲端硬碟；格式公開，[不靠 App 也打得開](docs/architecture/backup-format.md)。
- 會連網的只有股票的收盤價、股票名稱與休市日，匯率，發票中獎號碼，檢查新版，以及你自己開啟的 Google 雲端硬碟與 Gmail。帳本內容不會送給任何人；查某一檔的走勢，或補抓當天還沒公布的收盤價時，請求裡會帶著股票代號；看某個幣別的走勢時帶著那個幣別。
- 開啟 Google 日曆同步時，信用卡名稱、定期交易名稱與帳戶名稱會寫進你選的日曆，金額預設不寫。

逐項的說明見[隱私權政策](docs/privacy.md)。

## 安裝與更新

需要 Android 7.0 以上、64 位元（arm64）的手機。

1. 在手機上打開[下載頁](https://github.com/swz0103/ExpenseTracker-V2/releases/latest)，下載 `ExpenseTracker-<版號>.apk` 並安裝。第一次要允許從瀏覽器安裝 App。
2. 之後有新版時 App 會提示，也可以到「設定 › 關於」更新。

想先試試看：下載頁的 `test-ledger.etbk` 是五年份、約 8,000 筆的範例帳本，在歡迎頁選「還原備份」，密碼是 `test1234`。

想退回舊版：[所有版本](https://github.com/swz0103/ExpenseTracker-V2/releases)保留最近 30 天的每一版，至少 5 版。Android 不讓舊版蓋過新版，要先在 App 內備份，解除安裝，裝舊版，再還原。

## 參與

- 回報問題或提出想法：[Issues](https://github.com/swz0103/ExpenseTracker-V2/issues)。安全問題請[私下回報](SECURITY.md)。
- 想改程式：[CONTRIBUTING.md](CONTRIBUTING.md)；所有文件的入口在 [docs/README.md](docs/README.md)。

## 授權

[GPL-3.0](LICENSE)：可以使用、修改、再發布；改過後再發布，要用同樣的授權並公開原始碼。

- [附加許可](LICENSE-EXCEPTION.md)：允許本 App 或任何受涵蓋作品與 Google Play 服務（`com.google.android.gms`）、ML Kit（`com.google.mlkit`、`com.google.android.odml`）等非自由程式庫連結或結合後一起發布。
- 字型 Nunito 與 Noto Sans TC 依 SIL Open Font License；一部分圖示取自 Tabler Icons（MIT）。
- 安裝檔內每個第三方元件的授權，在 App 的「設定 › 關於 › 開源授權」。
