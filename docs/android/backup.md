# 備份與還原

> Android 那一側的備份：Google 雲端硬碟、手機資料夾、不打開 App 的背景備份、從設定還原與 Android 自己的備份。備份檔的格式與保留規則在 [資料、金鑰與備份](../architecture/storage.md)；建置與發布見 [android.md](../android.md)。

## Google 雲端硬碟備份

`play-services-auth` 的 `AuthorizationClient` 要 `https://www.googleapis.com/auth/drive.file` 的存取權杖（`GoogleHandler.kt` 的 `driveToken`），Dart 端直接呼叫 Drive REST v3（`lib/src/features/backup/model/drive_backup.dart`）。不需要 Firebase、`google-services.json` 或伺服器用戶端 ID，但 Google Cloud 要設定：

1. 建專案、啟用 Google Drive API。
2. Google Auth Platform：品牌（App 名稱、聯絡信箱）、目標對象選「外部」並發布（`drive.file` 是非敏感權限，不需審查）。
3. 用戶端：類型 Android，套件名稱 `io.github.swz0103.expensetracker`，SHA-1 用發佈簽章的（`keytool -list -v -keystore <jks> -alias <alias>`）。換簽章要再加一個用戶端。

**寫在哪、留幾份**：

- 備份先寫在 `exports/`，上傳完就刪；雲端資料夾是「記帳本備份」。
- 這個資料夾名、備份檔名開頭「記帳本-」、`記帳本.etbk` 與日曆事件的「記帳本#」是 App 改名前就寫出去的記號，刻意不改：改了就找不到以前的備份和日曆事件。
- 每份標上帳本 id（Drive `appProperties.ledger`，即 keyring id），只整理同一本帳本的備份；另標上帳本的歷史（`appProperties.lineage`）。
- 依歷史分組，組內依 Drive 自己的修改時間，照 [保留規則](../architecture/storage.md#保留哪幾份) 留下，其餘移到雲端硬碟的垃圾桶（30 天內可救回）。別本帳本的、或沒有標記的舊備份不動。

**停止與還原**：

- 「停止」會呼叫 `oauth2.googleapis.com/revoke` 撤銷授權，下次連結重新選帳號；還在從 Gmail 帶入時不撤銷（見下節）。已上傳的備份不刪。
- 還原畫面的「Google 雲端硬碟」把挑到的那份下載到快取 `restore.etbk`（啟動時清掉）。

### Gmail 唯讀（自己用）

「從 Gmail 帶入」用同一個 `GoogleHandler.kt`（`mailToken`，權限 `gmail.readonly`），和雲端硬碟分開要授權。用上面同一個 Google Cloud 專案，不要另開：`drive.file` 只看得到同一個專案存的檔。Play 版沒有這個功能。

第一次要在 [Google Cloud Console](https://console.cloud.google.com/) 做三件事，做完在 App 按「連結 Gmail」：

1. 「API 和服務 › 程式庫」啟用 **Gmail API**。沒啟用時 Google 回 `accessNotConfigured`，App 寫「Google 專案還沒開啟 Gmail API」。剛啟用要等幾分鐘。
2. 「Google Auth Platform › 目標對象」要是「外部」，而且發布狀態是「實際運作中」（已發布）。停在「測試」時，每 7 天要重新同意一次。
3. 不用送審。第一次同意時 Google 會說這個應用程式未經驗證，按「進階」，再按「前往」開頭的那一行繼續（後面接的是「Google Auth Platform › 品牌」裡填的應用程式名稱）；下一頁如果有「查看電子郵件」的勾選框，要勾起來。同一個專案一輩子最多 100 個人能這樣同意。

撤銷授權是整個 App 一起撤的（`oauth2.googleapis.com/revoke`），所以停用其中一個時，另一個還開著就不呼叫，只丟掉手上的權杖。兩個用不同 Google 帳號的情況還沒在真機上試過。

## 備份到手機資料夾

`FolderHandler.kt` 用系統的資料夾選擇（`OpenDocumentTree`）讓使用者選一次資料夾，並以 `takePersistableUriPermission` 取得長期讀寫權；之後用 `DocumentsContract` 建立、列出、刪除檔案（在背景執行緒）。

- 檔名是「記帳本-<帳本代碼>-年月日-時分.etbk」，帳本代碼取自 keyring id 的前 6 碼。
- 只整理同一本帳本的備份，照 [保留規則](../architecture/storage.md#保留哪幾份) 留下：依標頭 `backupId` 帶的帳本歷史分組，組內新舊看每份標頭裡的帳本 revision，不看檔名上的手機時間。還原前的歷史、另一支手機的歷史各自保留；資料夾裡的其他檔案、別本帳本的備份都不動。
- 寫到一半失敗會把那個檔刪掉。寫完先 fsync，再用建立時拿到的檔案 id 讀回標頭確認是剛寫的那份（revision 與歷史都對），才刪舊份；讀回不對就刪掉剛寫的那份。沒拿到 id（以檔名找到的）就不刪，免得刪到同名的舊備份。
- 使用者在系統設定收回權限後，下次備份會失敗並在設定頁標示，提示一次。「停止」會歸還權限，已寫的備份留著。
- 這個資料夾在 App 外：其他 App、電腦或雲端同步軟體都看得到檔案（內容已加密）。

## 不打開 App 的背景備份

金鑰只在帳本打開時存在，所以分兩段。

**第一段：離開 App 時**（`paused`／`hidden`）：

- 手機資料夾或雲端硬碟還沒有這個版本時，`Outbox`（`lib/src/features/backup/model/outbox.dart`）先把加密好的備份寫進 `filesDir/outbox/`：手機資料夾的一律含照片，雲端硬碟的照「收據照片」，要不含照片時另外寫一份。
- 旁邊的 `ready.json` 記檔名、含不含照片、帳本版本、帳本的歷史、帳本 id 與代碼；新的會取代舊的。
- 已經有同一個版本在等時，還沒收到的地方都有合用的檔（還在、含不含照片也對）才不重寫：之後才連結雲端硬碟、開關「收據照片」、檔案不見了，都會重寫。每個地方都有了就清掉，免得之後把舊的送出去。
- App 也寫一份 `background.json`（`BackgroundPlan.plan`）：只有背景工作需要的設定，手機資料夾以 Keystore 封存、以不透露資料夾的 id 記錄。只有 App 會寫它。
- 換資料夾、換 Google 帳號時清掉「上次備份」：前一個地方收到的，不算新的地方有。背景工作記下的也一樣，資料夾看 id，雲端硬碟看是不是連結之後送的。

**第二段：`BackupWorker.kt`**（WorkManager 週期工作，約每 6 小時、電量不低時；重開機後 WorkManager 自己排回）：

- 照 `background.json` 判斷是否到期：手機資料夾每天或每週、雲端硬碟每天，帳本有變才送。
- 送哪一份看現在的設定（`BackupPlan.Waiting`）：沒有合用的檔就不送，記下 `CopyMissing` 等 App 重寫，絕不拿含照片的代替不含照片的。
- 用與 App 相同的檔名與整理規則寫進手機資料夾（`FolderFiles.kt`）；連上不計流量的網路時用不跳畫面的授權上傳雲端硬碟（`DriveUploader.kt`；`AuthorizationClient` 需要再次同意時就跳過）。
- 結果與錯誤（只記類型與 HTTP 狀態碼）寫進 `outbox/delivered.json`，App 打開或回到前景時併回設定。整次執行失敗（例如空間滿了寫不進去）記在 `run`。之後那個地方收到備份、或不再備份到那裡，App 就不再提這個錯誤。
- 每個地方都有這個版本後，`outbox/` 裡的檔和 `ready.json` 就刪掉。`outbox` 不進雲端備份也不隨裝置轉移。

**讀備份的標頭**（App 與背景工作同一套規則）：

- 標頭要是 `ExpenseTracker-backup`、版本是 App 讀得懂的、讀得出 revision 才算讀到（`BackupPlan.markIn`）；讀不到的不刪。
- 讀得懂的版本由 App 在計畫裡交出（`BackupHeader.readable`）；舊版的 `ready.json` 沒有交或交了空清單，就用當時的 3 到 5（`BackupPlan.readableOf`），不會把每份都當成讀不回來。
- 標頭最長 1 MiB（`LedgerBackup.mostHeader`）。分兩步讀：先 12 bytes，再剛好讀到標頭結尾，不讀滿 1 MiB（`LedgerBackup.headerExtent`、`BackupWorker.markOf`）。
- 刪舊份前讀回剛寫的那份，帳本版本與歷史都對才算完整（`readBack`）。
- 舊份的標頭寫好後不會再變：讀過的帳本版本與歷史，依檔案 id 與最後修改時間記在 `delivered.json` 的 `marks`（同一個資料夾、同一組讀得懂的版本才沿用）。之後只讀剛寫的與新出現或修改時間變了的檔（`FolderMarks.kt`），每次送出開檔的次數不隨資料夾裡的備份變多。

**怎麼測**：

- 規則（到期、檔名、只整理同一本、依歷史保留、送哪一份、錯誤只記類型）由 `BackupPlanTest.kt` 驗證；`FolderMarksTest.kt` 驗證標頭的記憶。
- 保留規則與 App 用同一份案例檔（`apps/expense_tracker/test/fixtures/backup_keeping_cases.txt`，由 `test/scenarios/backup/backup_keeping_property_test.dart` 產生）比對結果。
- Kotlin 這邊鏡像 App 的常數（備份格式、Drive、行情、更新）由 `test/rules/kotlin_mirrors_test.dart` 綁住。

## 從設定還原

「設定 › 備份與還原」最下面「手動」的「還原」：

1. 先把目前的帳本連同照片寫到 `before-restore/`（只留最新 2 份，不進 Android 雲端備份），關閉帳本，解鎖畫面直接開在還原表單。
2. 「要還原哪一份」有手機檔案、Google 雲端硬碟與「還原前的帳本」（上一次還原自動留下的）；選好後先顯示備份時間與筆數，再輸入密碼或救援碼。
3. `LedgerVault.restore(replacing: true)` 才會覆蓋已存在的帳本：暫存資料庫通過完整性檢查前不動原帳本，失敗就保留原帳本。

按返回回到原帳本。

## Android 自動備份

只帶一個檔：

- `allowBackup="true"`，備份規則（Android 12 以上 `res/xml/data_extraction_rules.xml`，11 以前 `res/xml/backup_rules.xml`）只包含 `files/cloud/`：裡面是帳本的加密備份（`記帳本.etbk`，不含照片，`LedgerFolder.cloudCopy`）。
- 每次離開 App 且帳本有變，`EncryptedBackupManager.keepCloudCopy` 重寫一份；Android 約每天一次、在充電且連上 Wi-Fi 時把它送到使用者的 Google 帳戶，換手機的裝置轉移也只帶這個檔。
- 帳本本身、無密碼帳本的金鑰（`quick-open.key`）、設定都不在備份裡。
- `LedgerBackupAgent.kt` 只交給 Android 的完整備份，不另外記錄什麼。

**換手機或重裝**：

- Android 只放回這個檔；歡迎頁讀它的標頭（不需金鑰），顯示「還原 11 月 3 日的備份 · 1,234 筆紀錄」，點了才輸入密碼或救援碼還原，不會直接換掉帳本。
- 選「建立新帳本」時，這份移到 `before-restore/`，不會被新帳本的備份蓋掉。
- 無密碼帳本建立時就顯示一次救援碼，因為這份備份要用它打開。

`test/rules/backup_rules_test.dart` 檢查 manifest 與兩份規則都只包含 `files/cloud/`。

畫面上不列這份備份，也沒有開關：使用者看不到檔案、也無法要它馬上送出，列出來只會誤解；換手機時歡迎頁靠它還原。
