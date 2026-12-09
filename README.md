# 記帳本

一個 Android 記帳 App：日常花費、信用卡、台股與股息、預算、定期扣款，都記在同一本帳裡。資料只存在你的手機，整本加密，不用註冊帳號。

**[下載最新版](https://github.com/swz0103/ExpenseTracker-V2/releases/latest)** · [安裝說明](#安裝與更新) · [資料與隱私](#資料與隱私)

<img src="docs/images/hero.png" alt="記帳本的畫面：總覽、記一筆、財務報表、投資與股息、預算管理" width="100%">

## 記帳與報表

記一筆有支出、收入、轉帳、投資四個分頁，常用的組合點一下就帶入。一筆可以拆成好幾個分類，也能標成代墊、附上收據照片，或掃紙本發票的 QR Code。

總覽一眼看到本月結餘、預算剩多少、哪天要扣款。財務報表分成收支、分類、比較、習慣四種看法，可以按月、季、年或自訂期間看。

<p align="center">
  <img src="docs/images/daily.png" alt="收支紀錄、報表分類、報表習慣" width="80%">
</p>

## 帳戶、信用卡與代墊

現金、電子支付、銀行、信用卡分組排好，淨資產一目了然。信用卡依結帳日與繳款日算帳單，分期、回饋、年費、額度使用率都對得上銀行帳單。幫朋友付的錢、借出去或貸款，都有自己的頁面追蹤。

<p align="center">
  <img src="docs/images/accounts.png" alt="我的帳戶、信用卡、代墊與借貸" width="80%">
</p>

## 台股與股息

記買進、賣出、配股、減資，自動算手續費、證交稅與二代健保。收盤價每天從證交所、櫃買中心更新。每一檔都有走勢圖，標出你每次買進的位置；股息會推估未來 12 個月。

<p align="center">
  <img src="docs/images/investing.png" alt="投資持股、一檔持股、股息" width="80%">
</p>

## 預算與定期扣款

每月預算可以分到分類與標籤，看每天還能花多少、月底大概會剩多少。訂閱、房租、保險這類固定支出到期會自動入帳，好幾天沒開 App 也會一期一期補記。

<p align="center">
  <img src="docs/images/planning.png" alt="預算管理、定期交易、訂閱與固定支出" width="80%">
</p>

## 深色模式

跟著手機切換，也可以自己選。深色下的文字與色塊都調得比較柔和，晚上看不刺眼。

<p align="center">
  <img src="docs/images/dark.png" alt="深色模式的總覽、財務報表、一檔持股" width="80%">
</p>

## 還有

- **提醒**：信用卡與定期扣款到期提醒、每日記帳提醒，也可以同步到 Google 日曆。
- **桌面小工具**：不用打開 App 就能看本月花費。
- **匯入匯出**：CSV 與財政部電子發票；匯出的紀錄可以完整匯回。

## 資料與隱私

- 帳本以 SQLCipher 加密，只存在手機上；可以設密碼、指紋，也可以不設。
- 備份都是加密檔，可以存到 Google 雲端硬碟（帳本有變動就每天一份，收據照片可選），或手機上的資料夾（每天或每週）。Android 系統備份也會在背景帶一份，換手機或重裝時，歡迎頁會問要不要還原。
- App 只連這幾個地方：證交所與櫃買中心（收盤價）、臺灣銀行（匯率）、GitHub（檢查新版），以及你開啟的 Google 雲端硬碟備份。帳本內容不會送給任何人。每天的收盤價是一次抓全部股票，不會透露你持有哪幾檔；但打開某一檔的走勢圖時，App 會向證交所或櫃買中心逐月要那一檔的月報（上市股票較早的月份也查整年的年報），請求裡會帶著股票代號（某一檔抓不到當天收盤價時，也會單獨查它）。
- 開啟 Google 日曆同步時，App 會把**信用卡名稱、定期項目名稱與扣款帳戶名稱**寫進你選的日曆（金額預設不寫）；如果那是 Google 帳戶的日曆，Android 會把它同步到 Google。按「不再同步」會刪掉未來的事件。
- 停用雲端硬碟備份不會刪除已上傳的備份：要刪除，請到 Google 雲端硬碟刪掉「記帳本備份」資料夾；Android 系統備份則在手機的 Google 備份設定裡刪除。
- 沒有廣告、分析或追蹤程式。診斷紀錄只存在手機上，你按「複製」或「下載」才會離開 App。

完整說明見 [隱私權政策](docs/privacy.md)；App 內在「設定 › 關於 › 資料與隱私」。

## 安裝與更新

1. 在手機上打開 [下載頁](https://github.com/swz0103/ExpenseTracker-V2/releases/latest)，下載 `ExpenseTracker-版號.apk` 並安裝。第一次安裝要允許從瀏覽器安裝 App。
2. 之後有新版時，App 打開會提示，也可以到「設定 › 關於」更新。
3. 想先試試看：下載頁的 `test-ledger.etbk` 是五年份、約 8,000 筆的範例帳本。在歡迎頁選「還原備份」，密碼是 `test1234`。

新版有問題時，[所有版本](https://github.com/swz0103/ExpenseTracker-V2/releases) 頁保留最近 5 版。Android 不讓舊版直接蓋過新版：要先在 App 內備份，解除安裝，裝舊版，再從歡迎頁還原。

需要 Android 7.0 以上、64 位元（arm64）的手機。

## 授權

[GPL-3.0](LICENSE)：可以使用、修改、再發布；改過後再發布，要用同樣的授權並公開原始碼。另附一條附加許可（[LICENSE-EXCEPTION.md](LICENSE-EXCEPTION.md)），允許本 App 或任何受涵蓋作品與 Google Play 服務（`com.google.android.gms`）、ML Kit（`com.google.mlkit`、`com.google.android.odml`）等非自由程式庫連結或結合後一起發布（那些程式庫的部分依 Google 的條款，本 App 自己的原始碼仍依 GPL-3.0 公開）。字型 Nunito 與 Noto Sans TC 依 SIL Open Font License（`apps/expense_tracker/fonts/OFL-*.txt`）。App 內「設定 › 關於 › 開源授權」列出本 App 的授權與安裝檔內每個第三方元件的授權（含 SQLCipher、OpenSSL、字型與 Android 程式庫）。
