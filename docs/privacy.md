# 隱私權政策

> 適用於「記帳本」（ExpenseTracker-V2）Android App，從 GitHub Releases 下載的側載版與尚未上架的 Google Play 版相同，除了「檢查新版」只有側載版有。
> 最後更新：2026-12-09。內容依程式實際行為撰寫；程式改了資料流向時，這份文件跟著改（見文末「這份文件怎麼維護」）。
> App 內「設定 › 關於 › 資料與隱私」是這份文件的精簡版。

## 一句話

帳本只存在你的手機，而且加密；開發者沒有伺服器、沒有帳號系統，收不到你的任何資料。只有你開啟的功能會連網，下面逐項列出它們連到哪裡、送出什麼。

## 資料存在哪裡

- **帳本**：存在 App 的私有資料夾，以 SQLCipher（AES-256）加密。金鑰由你的 App 密碼、指紋（Android Keystore），或不設密碼時由 Keystore 保管；另有一組救援碼。
- **收據照片**：存在 App 的私有資料夾，個別加密。
- **設定**：存在 App 的私有資料夾；可能透露身分的設定（例如雲端硬碟帳號）以 Keystore 加密。
- **診斷紀錄**（`diagnostics.log`）：見下方「診斷紀錄」。

其他 App 讀不到這些檔案。解除安裝 App 時，Android 會把它們全部刪除。

## 哪些功能會連網、送出什麼

所有連線都是 HTTPS，只連到下表的主機。和任何網路連線一樣，對方會看到你的 IP 位址與連線時間。

| 功能 | 連到 | 送出什麼 | 何時 | 怎麼關 |
| --- | --- | --- | --- | --- |
| 台股收盤價 | 證交所 `openapi.twse.com.tw`、櫃買中心 `www.tpex.org.tw` | 只下載全市場的收盤價，不帶任何股票代號 | 有持股時，開 App 與背景約每 3 小時 | 沒有持股就不抓 |
| 個股走勢圖、補抓單一檔 | 證交所 `www.twse.com.tw`、櫃買中心 `www.tpex.org.tw` | **那一檔的股票代號**與月份（逐月的月報） | 打開某一檔的走勢圖；或某一檔當天抓不到收盤價時 | 不開走勢圖即不送 |
| 外幣匯率 | 臺灣銀行 `rate.bot.com.tw` | 只下載匯率表 | 有外幣帳戶時 | 沒有外幣帳戶就不抓 |
| 檢查新版（只有側載版） | GitHub `github.com` 與它轉到的下載主機 | 只下載 `update.json` 與新版安裝檔，不送帳本內容 | 開啟或回到 App 時（10 分鐘內不重複）與背景每天一次；打開「設定 › 關於」時也會看一次 | 「設定 › 關於 › 自動檢查新版本」關掉後只剩打開「關於」或按版本卡時才查 |
| Google 雲端硬碟備份 | Google `www.googleapis.com`（權限 `drive.file`：只看得到 App 自己建立的檔案） | **加密後**的備份檔（AES-256-GCM，可選擇包含收據照片）、檔名與一個帳本識別碼；Google 看不到內容 | 帳本有變動時每天一份；含照片的備份預設只在 Wi-Fi | 預設關閉；「設定 › 備份與還原 › Google 雲端硬碟」 |
| 停用雲端硬碟備份 | Google `oauth2.googleapis.com` | 撤銷 App 的存取權杖 | 你按「不再備份到 Google 雲端硬碟」時 | — |
| Android 系統備份 | 你的 Google 帳戶（由 Android 負責） | **加密後**的帳本副本（`files/cloud/記帳本.etbk`，不含照片、密碼與設定），以 App 密碼或救援碼加密 | 由 Android 決定，通常每天一次，而且要手機開了 Google 備份 | Android 的「設定 › Google › 備份」 |
| 日曆同步 | 手機上你選的日曆；**若是 Google 帳戶的日曆，Android 會把它同步到 Google 日曆** | 明文的事件標題與說明：**信用卡名稱**（「繳卡費：<卡名>」）、**定期項目名稱**、**扣款帳戶名稱**；金額預設不寫，要另外開「寫入金額」才寫 | 開啟日曆同步後，提醒有變動時 | 預設關閉；「設定 › 通知與提醒 › Google 日曆」 |
| 電子發票 QR 掃描 | 手機上的 Google Play 服務 | 相機畫面在 Google Play 服務裡辨識，App 只收到掃出的文字 | 你按掃描時 | 不用掃描即可 |

App **沒有**廣告、分析或追蹤 SDK，也沒有當機回報服務。Google 掃描元件附帶的使用統計回報元件（`com.google.android.datatransport`）已在 App 的設定裡移除，不會從 App 送出；Google Play 服務本身的行為依 Google 的政策。

## 診斷紀錄

App 會把出錯的地方記在手機上（「設定 › 關於 › 診斷」），只留錯誤的類型、清掉名稱、備註、金額與路徑之後的訊息，以及程式內部的位置，最多兩個 128 KB 的檔案。它**不會自動送出**：只有你按「複製」或「下載」時才會離開 App，去向由你決定（例如貼到 GitHub 的回報裡）。

## 你的權利與刪除資料

- **手機上的資料**：解除安裝 App 即全部刪除。想先留一份，請先到「設定 › 備份與還原」備份到資料夾或雲端硬碟。
- **雲端硬碟的備份**：停用雲端硬碟備份只會撤銷 App 的存取權，**不會刪除已上傳的備份**。要刪除，請到 Google 雲端硬碟刪掉「記帳本備份」資料夾（並清空垃圾桶；App 依每本帳本保留最近 7 天、4 週、6 個月各一份（還原前與另一支手機的備份另外保留），其餘移到垃圾桶）。也可以在 Google 帳戶的「安全性」中，第三方應用程式的存取設定裡移除記帳本。
- **Android 系統備份**：到 Android 的「設定 › Google › 備份」，或 Google 雲端硬碟的「備份」頁刪除這台裝置的備份。
- **日曆裡的事件**：按「不再同步」時，App 會刪掉它寫的未來事件；已經過去的事件留在日曆裡，可在日曆 App 中刪除（標題是「繳卡費：」「扣款：」「入帳：」開頭，說明欄有「記帳本#」標記）。
- **股票代號的查詢紀錄**：證交所、櫃買中心與臺灣銀行的伺服器紀錄由它們保管，App 無法刪除。

開發者手上沒有你的任何資料，所以沒有可以向開發者查詢、更正或刪除的內容。

## 兒童

App 不針對兒童，也不收集任何人的個人資料。

## 聯絡

問題或疑慮請到 GitHub 的 [Issues](https://github.com/swz0103/ExpenseTracker-V2/issues)；安全問題請依 [SECURITY.md](../SECURITY.md) 私下回報。

## 這份文件怎麼維護

改到下列任一項時，同一個 PR 要更新這份文件、App 內的「資料與隱私」（`apps/expense_tracker/lib/src/core/messages/legal_messages.dart`）與 README 的「資料與隱私」：

- App 連線的主機（`infrastructure/market` 的 `IoMarketTransport.hosts`、`MarketWorker.kt`、`UpdateWorker.kt`、`drive_backup.dart`、`DriveUploader.kt`）
- Android 系統備份的範圍（`res/xml/data_extraction_rules.xml`、`backup_rules.xml`）
- 日曆事件的內容（`reminders.dart`、`calendar_sync.dart`）
- 診斷紀錄的內容或去向（`error_log.dart`、`about_section.dart`）
- 新增任何第三方 SDK（`android/app/gradle.lockfile`、`pubspec.lock`）
