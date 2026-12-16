# Android

> Android 端的設定與實作：建置與發布、權限、雲端硬碟、資料夾與背景備份、更新、小工具、指紋、日曆、簽章、分支保護。

`apps/expense_tracker/android/` 由 Flutter 3.47.5 的範本產生，再加上下面幾項。

## 下載安裝檔

每次 main 有變更，`V2 integration validation` 跑完且全部通過後，`Android APK` 工作流程建置同一個 commit，發布在這個版號自己的 release `v<版號>`（`ExpenseTracker-<版號>.apk`，旁邊有 `update.json` 與測試帳本 `test-ledger.etbk`），並標成 GitHub 的最新版；驗證每次 push 只跑一次（驗證進行中又有好幾次 push 時，GitHub 只留最新一次排隊，中間的 commit 不會各自驗證與發布）。PR 與手動執行只檢查能否建置。

工作流程分成四個工作：`play` 另外建置給 Google Play 的 `play` 版（App Bundle，不上傳到任何地方），確認它的清單沒有 `REQUEST_INSTALL_PACKAGES`、程式裡沒有自我更新的程式碼，`publish` 也要等它通過；`build` 只有讀取權限、看不到簽章 Secrets，建置 `sideload` 版的 APK（沒有金鑰，要明確加 `-PallowDebugSignedRelease=true` 才會用 debug 金鑰簽署，否則 release 建置會失敗）並存下；`sign` 只在驗證過的 main 執行，簽章金鑰放在 GitHub Environment `release-signing` 的 Secrets（需審核才能使用），不取出程式碼，用 `apksigner` 換上正式簽章、確認不是 debug 金鑰並寫出 `update.json`；`publish` 是唯一能寫 release 的工作，只取出 `.github/scripts` 的發布腳本（不建置、不執行其他程式碼）。`publish` 有自己的 concurrency 群組且不取消進行中的執行，所以之後完成的驗證（即使失敗或略過）或建置都不會把它中途打斷；main 的建置也依序排隊，發布順序與 commit 順序一致。`publish` 先打標籤 `v<版號>`（打了就不移動，也不刪除），再建立這個版號的 release：先建成草稿，三個檔案都上傳後才公開並標成最新版，所以沒有人（包括 App）會看到缺安裝檔的 release；說明列出 `whats_new.txt` 的每一行與 APK 的 SHA-256。會發布的 PR 都要升版（ADR-0011），所以同一個版號只發布一次；重跑時發現這個版號已經公開發布（不是草稿）而且有 APK 就不再動它；上一次在上傳之後失敗（例如標最新版那一步讀不到 GitHub）留下的草稿即使已有 APK，重跑也會把它標好、公開。GitHub 上保留最近 5 個 release（依版號，各自連同 APK），新版出問題時可以退回前幾版；更早的 release 在發布後由 `publish` 的最後一步刪掉，標籤都保留（保留幾個是那一步的 `KEEP`）。App 讀 `releases/latest`，任何舊版手機都找得到最新的那一版。各版寫出的帳本與備份樣本留在 repo 的 `test/fixtures/books`，不靠標籤。PR 的建置有新 push 時會取消舊的。每次建置都檢查 16 KB 分頁對齊。版本名稱取自 `pubspec.yaml`，版本號（versionCode）是 `BUILD_BASE`（`android.yml` 開頭，目前 10000）加上工作流程的執行次數（run number）。run number 只在同一個工作流程檔內遞增，工作流程改名、重建或 repo 搬家都會從 1 重算，所以加上基數，並由 `build` 的第一步「The build number is above the latest release's」讀最新 release 與其他還留著的版本 release（草稿不算）的 `update.json`，取其中最大的版本號：新的版本號不大於它時，main 的建置直接失敗（PR 與手動執行只警告），錯誤訊息寫出是哪一版的哪個版本號，不會發出手機會拒裝的版本；遇到時把 `BUILD_BASE` 再加 10000。一律取最大值，是因為手機可能已裝了留著的任何一版：把較舊的 release 手動標成最新版來退回之後，較新的那版仍留著，新版本號只大過退回的那版還不夠；`publish` 也照同一個最大值決定要不要標成最新版。最新的 release 沒有 `update.json`（例如有人手動建的）或其中沒有版本號時，`build` 與 `publish` 都警告，只和其他留著的版本 release 比；一個都沒有版本號時，main 的建置與 `publish` 都失敗（PR 只警告），要手動替最新的 release 補上 `update.json` 或刪掉它，再重跑。手動建立的 release 不要附 APK，除非也附上寫了版本號的 `update.json`：沒有 `update.json` 的 release 的版本號無從得知，不會被比較，有人從 release 頁下載安裝了它，之後版本號較小的新版就會被那支手機拒裝。版本號一律以十進位讀（前導 0 不會被當成八進位）；`update.json` 的版本號不是數字時，main 也失敗。從 GitHub 讀到的標籤與版本號只留英數字和 `.`、`_`、`+`、`-` 才印進記錄，不會被當成工作流程指令。版號檢查、標最新版與清理舊 release 的邏輯在 `.github/scripts/`，由 `tooling/architecture_checks` 的 `release_workflow_test` 以假的 `gh` 實際執行（只改這些腳本的 PR 也會觸發驗證與 Android 建置）。0.22.0 以前直接用 run number（0.22.0 是 478），基數讓之後的每一版都比它大；兩者與 commit 也以 `--dart-define`（`APP_VERSION`、`APP_BUILD`、`APP_COMMIT`）傳進 App，顯示在「設定 › 關於」。

APK 只含 arm64（現行手機都是），約 31 MB（2026-12 以 CI 相同參數本機建置 31,174,065 bytes；`build` 每次把大小寫進工作流程的摘要）：CI 用 `--target-platform android-arm64` 建置，`build.gradle.kts` 的 release 也只收 `arm64-v8a`（debug 與 profile 不限，模擬器才能跑 x86_64）。除錯符號不放進安裝檔，每次建置另存成工作流程的 artifact `symbols-<commit>`（保留 90 天），用 `flutter symbolize` 還原當機堆疊。中文字型是 Noto Sans TC 的 Regular 與 Bold，只帶常用字（`tool/subset_fonts.py`：Big5 常用字、次常用字裡最常用的 1,000 字與幾個人名、小吃用字（`tool/subset_extra_chars.txt`，評審 142 MED-1），以及 App 用到的字，兩個字重在安裝檔內壓縮後共約 3.0 MiB，只帶常用字時約 2.6 MiB，完整字型 7.1 MiB；見 App 的 README）。main 的安裝檔一定用正式金鑰簽章：缺 Secrets 時工作流程直接失敗，不會發出無法覆蓋安裝的版本。正式金鑰只在 `sign` 工作裡寫出（簽完即刪除），建置過程（Gradle 外掛與套件的程式）碰不到它；PR 與手動執行一律用 debug 金鑰。debug 簽章的安裝檔只供試用，不能覆蓋正式版。除錯符號的 artifact 以實際建置的 commit 命名：main 是驗證過的 commit，PR 是 GitHub 測試用的合併 commit。

## 專案設定

- application ID：`io.github.swz0103.expensetracker`。第一次分享安裝檔之後就固定了。
- 帳本放在 App 的私有資料夾（`Context.filesDir`），其他 App 讀不到。
- 權限：
  - `INTERNET`：抓證交所、櫃買中心的收盤價與臺灣銀行匯率。
  - `USE_BIOMETRIC`：指紋或臉部解鎖。
  - `READ_CALENDAR`、`WRITE_CALENDAR`：把到期提醒寫進使用者選的日曆；只在設定裡連結日曆時才詢問。
  - `POST_NOTIFICATIONS`：到期提醒與每日記帳提醒（Android 13 以上第一次開提醒時詢問）。
  - `ACCESS_NETWORK_STATE`：判斷是否連上 Wi-Fi，雲端硬碟的收據照片只在 Wi-Fi 上傳（`NetworkHandler.kt`）。
  - `SCHEDULE_EXACT_ALARM`：只在打開「準時提醒」時使用；Android 12 起要使用者在系統設定允許「鬧鐘與提醒」（App 會帶過去），沒允許時退回一般鬧鐘。不申請 `USE_EXACT_ALARM`（Play 只給鬧鐘、行事曆類 App）。
  - `RECEIVE_BOOT_COMPLETED`：重開機後重新排定提醒。`RestartReceiver` 也在 App 更新、改時間（`TIME_SET`）與改時區（`TIMEZONE_CHANGED`）時重排，這兩個不需要權限。
  - `VIBRATE`：按鈕的輕震用手機自己的點擊效果（`HapticsHandler.kt`，Android 10 以上用系統預設的 tick、click、heavy click），屬於觸控震動，手機設定關掉觸控震動時一起停；安裝時自動給，不需詢問。
- 收件匣（`InboxWriter.kt`）：到期通知的「確認入帳」由 `ConfirmReceiver` 收下，用 `filesDir/inbox.pub` 的公鑰加密後寫進 `filesDir/inbox/`，帳本仍鎖著；下次打開帳本時才讀出入帳。加密用 Tink（`tink-android`）的 X25519 與 HKDF 加上系統的 AES-GCM；`InboxWriterTest.kt` 在 CI 以 `testSideloadDebugUnitTest` 驗證與 Dart 端相同的範例。
- 通知（`Reminders.kt`）：每則提醒記下手機當地的日期與時、分（另存當時的時間點，給舊版留下的資料用）。重開機、改時間或改時區時，依現在的時區重新算出時間點，所以 9:00 的提醒到了別的時區仍是當地 9:00；時間已過的則取消。鬧鐘預設用 `setAndAllowWhileIdle`，不是精準鬧鐘，手機休眠（Doze）時可能晚幾分鐘；打開「準時提醒」且系統允許時改用 `setExactAndAllowWhileIdle`。每則提醒帶標籤（`nudge`、`due:<key>`），重排時把已跳出但不再適用的通知收回（當天記過帳的每日提醒、已入帳或已繳的到期通知；測試通知除外）。「傳送測試通知」用另一個鬧鐘在一分鐘後跳出。設定頁的狀態列讀 `areNotificationsEnabled`、`canScheduleExactAlarms`、`isIgnoringBatteryOptimizations`，並可開 `ACTION_REQUEST_SCHEDULE_EXACT_ALARM`、`ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS`。
  - 提醒的標題、內文（可能含金額）與點下去要開的畫面，為了重開機後能重排，存在 App 的 SharedPreferences（`reminders`），用手機 Keystore 裡一把不需指紋的金鑰加密（`ReminderStore.kt`，0.20.0 起；0.19 以前的明文第一次讀到時就改成加密）。鬧鐘只帶提醒的編號，響的時候才解開文字。關掉通知後下次同步就會清空。
- 收據照片：相機寫到快取的 `camera/`（`FileProvider`，`res/xml/file_paths.xml`），縮小、加密存進 `receipts/` 後刪掉。

## Google 雲端硬碟備份

`play-services-auth` 的 `AuthorizationClient` 要 `https://www.googleapis.com/auth/drive.file` 的存取權杖（`DriveHandler.kt` 的 `driveToken`），Dart 端直接呼叫 Drive REST v3（`lib/src/features/backup/model/drive_backup.dart`）。不需要 Firebase、`google-services.json` 或伺服器用戶端 ID，但 Google Cloud 要設定：

1. 建專案、啟用 Google Drive API。
2. Google Auth Platform：品牌（App 名稱、聯絡信箱）、目標對象選「外部」並發布（`drive.file` 是非敏感權限，不需審查）。
3. 用戶端：類型 Android，套件名稱 `io.github.swz0103.expensetracker`，SHA-1 用發佈簽章的（`keytool -list -v -keystore <jks> -alias <alias>`）。換簽章要再加一個用戶端。

備份寫在 `exports/`，上傳完就刪；雲端資料夾是「記帳本備份」。每份標上帳本 id（Drive `appProperties.ledger`，即 keyring id），只整理同一本帳本的備份：另標上帳本的歷史（`appProperties.lineage`），依歷史分組，組內依 Drive 自己的修改時間，留最近 7 天、4 週、6 個月各最新一份（與手機資料夾、App 自己的備份同一套規則，見 architecture.md 的「保留」），其餘移到雲端硬碟垃圾桶（30 天內可救回）；別本帳本的、或沒有標記的舊備份不動。「停止」會呼叫 `oauth2.googleapis.com/revoke` 撤銷授權，下次連結重新選帳號。還原畫面的「從 Google 雲端硬碟選擇」把挑到的那份下載到快取 `restore.etbk`（啟動時清掉）。

## 備份到手機資料夾

`FolderHandler.kt` 用系統的資料夾選擇（`OpenDocumentTree`）讓使用者選一次資料夾，並以 `takePersistableUriPermission` 取得長期讀寫權；之後用 `DocumentsContract` 建立、列出、刪除檔案（在背景執行緒）。檔名是「記帳本-<帳本代碼>-年月日-時分.etbk」，帳本代碼取自 keyring id 的前 6 碼；只整理同一本帳本的備份（留最近 7 天、4 週、6 個月各最新一份；依標頭 `backupId` 帶的帳本歷史分組，組內新舊看每份標頭裡的帳本 revision，不看檔名上的手機時間；還原前的歷史、另一支手機的歷史各自保留），資料夾裡的其他檔案、別本帳本的備份都不動。寫到一半失敗會把那個檔刪掉；寫完先 fsync，再用建立時拿到的檔案 id 讀回標頭確認是剛寫的那份（revision 與歷史都對），才刪舊份；讀回不對就刪掉剛寫的那份，沒拿到 id（以檔名找到的）就不刪，免得刪到同名的舊備份。使用者在系統設定收回權限後，下次備份會失敗並在設定頁標示，提示一次。「停止」會歸還權限，已寫的備份留著。這個資料夾在 App 外：其他 App、電腦或雲端同步軟體都看得到檔案（內容已加密）。

## 不打開 App 的背景備份

金鑰只在帳本打開時存在，所以分兩段：離開 App（`paused`／`hidden`）時，若帳本有變更、而手機資料夾或雲端硬碟還沒有這個版本，`Outbox`（`lib/src/features/backup/model/outbox.dart`）先把加密好的備份（含照片）寫進 `filesDir/outbox/`，旁邊的 `ready.json`（v5）記檔名、帳本版本、帳本的歷史、帳本 id 與代碼；新的會取代舊的。`BackupWorker.kt`（WorkManager 週期工作，約每 6 小時、電量不低時；重開機後 WorkManager 自己排回）照 App 交給它的 `background.json`（`BackgroundPlan.plan`：只有它需要的設定，手機資料夾以 Keystore 封存、以不透露資料夾的 id 記錄）判斷是否到期（手機資料夾每天或每週、雲端硬碟每週，帳本有變才送），用與 App 相同的檔名與整理規則寫進手機資料夾（`FolderFiles.kt`），連上不計流量的網路時用不跳畫面的授權上傳雲端硬碟（`DriveUploader.kt`，`AuthorizationClient` 需要再次同意時就跳過）。結果與錯誤（只記類型與 HTTP 狀態碼）寫進 `outbox/delivered.json`（只有 App 會寫 `background.json`），App 打開或回到前景時併回設定。每個地方都有這個版本後，`outbox/` 裡的檔就刪掉。`outbox` 不進雲端備份也不隨裝置轉移。規則（到期、檔名、只整理同一本、依歷史保留、錯誤只記類型）由 `BackupPlanTest.kt` 驗證；保留規則與 App 用同一份案例檔（`test/fixtures/backup_keeping_cases.txt`，由 `test/scenarios/backup/backup_keeping_property_test.dart` 產生）比對結果。備份的標頭要是 `ExpenseTracker-backup`、版本是 App 讀得懂的（App 在計畫裡交出 `BackupHeader.readable`；v4 以前的 `ready.json` 沒有交，或交了空清單，就用當時的 3 到 5，不會把每份都當成讀不回來（`BackupPlan.readableOf`，評審 145 R145-3））、讀得出 revision 才算讀到，與 App 相同（`BackupPlan.markIn`，評審 130 #9、138 R138-2），標頭最長 1 MiB（`LedgerBackup.mostHeader`），讀不到的不刪；App 與背景工作都分兩步讀標頭：先 12 bytes，再剛好讀到標頭結尾，不讀滿 1 MiB（`LedgerBackup.headerExtent`、`BackupWorker.markOf`，評審 145 R145-1）；Kotlin 這邊鏡像 App 的常數（備份格式、Drive、行情、更新）由 `test/rules/kotlin_mirrors_test.dart` 綁住；刪舊份前讀回剛寫的那份，帳本版本與歷史都對才算完整（`readBack`）。舊份的標頭寫好後不會再變：讀過的帳本版本與歷史，依檔案 id 與最後修改時間記在 `delivered.json` 的 `marks`（同一個資料夾、同一組讀得懂的版本才沿用），之後只讀剛寫的與新出現或修改時間變了的檔，每次送出開檔從約 36 次降為約 3 次（`FolderMarks.kt`、`FolderMarksTest.kt`，評審 155 R155-6）。計畫裡舊版留下的 `fullLines`／`mostLines` 不再讀。

## App 內更新

每次發布時，`android.yml` 在 APK 旁邊放 `update.json`（`build` 為版本號 `BUILD_BASE` + run number，與 App 的 `APP_BUILD`、APK 的 versionCode 相同；另有 `version`、`commit`、`sha256`、`size`，以及 `notes`：`apps/expense_tracker/whats_new.txt` 的每一行，App 更新前在浮窗裡列出），release 在檔案都上傳後才公開，所以它說的版本一定下載得到。App（`lib/src/features/settings/model/app_update.dart`）從 `github.com/swz0103/ExpenseTracker-V2/releases/latest/download/update.json` 讀最新版的資訊（repo 是公開的，不需登入），再到那個版號的 release 下載 `v<版號>/ExpenseTracker-<版號>.apk`；背景的 `UpdateWorker.kt` 也讀同一個 `update.json`，下載到快取 `updates/`（啟動時清掉），`UpdateHandler.kt` 先核對（`UpdateGate.kt`）：大小不超過 150 MiB（`maxApkBytes`，Dart 端也在下載時擋）、SHA-256、APK 內的套件名等於本 App、版本碼嚴格大於已安裝的、簽章憑證的 SHA-256 與正在執行的 App 相同，任何一項不符就刪掉檔案不安裝，通過才以 `FileProvider` 交給系統安裝程式（`REQUEST_INSTALL_PACKAGES`；Android 8 以上第一次會開「安裝不明應用程式」設定）。Android 只在簽章相同時才覆蓋安裝，資料保留；側載的 App 不能在背景自動更新，每次都要使用者確認。

退回舊版：從 GitHub Releases 下載保留的前幾版 APK（簽章相同）。Android 不讓版本號較低的 APK 直接蓋過較新的，所以要先在 App 內備份（雲端硬碟或資料夾），解除安裝（會刪掉手機上的帳本），裝舊版，再從歡迎頁「還原備份」。新版寫出的備份，舊版不一定讀得懂；舊版本身留下的備份才確定能還原。

### 兩個建置版本

Android 有兩個 product flavor（`android/app/build.gradle.kts`，`pubspec.yaml` 的 `default-flavor` 是 `sideload`）：`sideload` 是發布在 GitHub Releases 的版本，有上面的自我更新；`play` 是預留給 Google Play 的版本（還沒上架，套件名目前相同；上架前要做的事見「上架 Google Play 前」），政策不允許 App 用 Play 以外的方式更新自己，所以它沒有 `REQUEST_INSTALL_PACKAGES`、沒有 `UpdateHandler`／`UpdateWorker`（`src/play` 只有空的 `SelfUpdate`）、沒有 `updates/` 的 FileProvider 路徑，也不會連網檢查更新，「關於」看不到更新的介面。Dart 端只在 `lib/src/core/platform/distribution.dart` 的 `canSelfUpdate` 判斷這件事。

`compileSdk`、`targetSdk`（36）與 `minSdk`（24）寫在 `build.gradle.kts`，不再跟著 Flutter 預設浮動。沒有 `android/key.properties` 時，release 的 APK 與 Bundle 建置會失敗並說明原因；要建 debug 簽章的 release（CI 就是，之後由 `sign` 換簽章）要明確加 `-PallowDebugSignedRelease=true`。

Android 函式庫的版本鎖在 Gradle lockfile（`android/app/gradle.lockfile` 與 buildscript 的 lockfile，CI-1，做法寫在 `build.gradle.kts`）。lockfile 由 `gradle-locks.yml` 產生：改到 Android 建置、App 的 `pubspec.lock` 或任何工作流程的 PR 都會自動跑，也可以手動執行；它把新的 lockfile 存成 artifact，與已提交的不同就失敗，下載後解壓到 `apps/expense_tracker/android` 再提交。Flutter 引擎本身（`io.flutter:*`）不鎖，但它的 Android embedding 帶進來的函式庫（`androidx.window`、`androidx.fragment` 等）有鎖，所以升級 Flutter（各工作流程的 `flutter-version`，必須全部相同，由 `tooling/architecture_checks/test/flutter_pin_test.dart` 檢查）也要一起更新 lockfile。

lockfile 也是「開源授權」頁的清單來源（`lib/src/app/bundled_licenses.dart`）：Flutter 只自動列出 Dart 套件的授權，SQLCipher、OpenSSL、SQLite、字型與 Android 函式庫的授權全文放在 `assets/licenses/`，由 App 啟動時以 `LicenseRegistry.addLicense` 註冊。`test/app/bundled_licenses_test.dart` 逐行讀 lockfile 的 release 依賴：新加的函式庫沒有對應的授權就失敗；Google 的函式庫（Play 服務、ML Kit 等）內含的開源元件授權由 `tool/google_notices.py` 從 AAR 讀出、寫成 `assets/licenses/google-third-party.json`，這些函式庫的版本一變，測試會要求重跑它（`python3 tool/google_notices.py`，在 `apps/expense_tracker`）。每個 release 函式庫的 NOTICE 檔（Apache-2.0 第 4(d) 條；Android 的建置會把 `META-INF/NOTICE*` 拿掉）由 `tool/notice_files.py` 讀出、寫成 `assets/licenses/notice-files.json`，有內容的會列在授權頁（2026-12 檢查時 83 個函式庫都沒有 NOTICE 檔）；lockfile 一變，測試同樣要求重跑。`gradle-locks.yml` 寫 lockfile 時會一起重跑這兩支腳本，結果放在 artifact `license-notices`；這兩支腳本先讀 Gradle 快取（`~/.gradle/caches/modules-2/files-2.1`：上一步解析 lockfile 時已下載每個 POM，快取也帶著各函式庫的 aar/jar；檔案內容要符合 Gradle 以 SHA-1 命名的資料夾才採用，所以和網路下載的位元組完全相同），快取沒有的才連網（`notice_files.py` 遇到忙碌的庫會照 Retry-After 有上限地重問，Maven Central 一直回 429 時改問它在 Google 上的鏡像 `maven-central.storage-download.googleapis.com`，鏡像沒有該檔就仍以 Central 的失敗結束；下載的檔案在傳輸中壞掉時只重抓一次；任何失敗都在 stderr 寫明原因再以 1 結束，不會無聲失敗），失敗時 lockfile 的 artifact `gradle-lockfiles` 照樣上傳（排在它們之前），lockfile 是否最新的比對也照樣執行。CI 的 `build` 也確認 APK 裡有這些檔案。

## 桌面小工具

「記一筆」（`QuickWidget.kt`）只有按鈕。「本月概況」（`SummaryWidget.kt`）顯示 App 寫在 `filesDir/widget.json` 的文字（`lib/src/features/overview/model/home_widget.dart`：帳本變動後 1 秒、或改了設定時重寫，再經 `refreshWidgets` 通知小工具；讀檔、解析與畫小工具都在主執行緒外依序做，兩種小工具共用一次解析，評審 155 R155-7），自己不讀帳本，所以帳本鎖著也能顯示。選「只顯示百分比」時檔案裡只有百分比；選「不顯示數字」時檔案刪除。每 3 小時重畫一次，月份不是這個月就請使用者打開 App。`widget.json` 不進雲端備份也不隨裝置轉移；`WidgetViewTest.kt` 驗證顯示規則。

Release 版經 R8 縮減：WorkManager 啟動時以名稱找 Room 產生的 `WorkDatabase_Impl`，`android/app/proguard-rules.pro` 保留它與各 worker 的建構子（少了它 App 一打開就停止運作）。CI 每次建置後都在模擬器上安裝這個 APK、打開、切到背景再打開（`.github/scripts/launch-check.sh`），閃退就失敗、不發布。

## 從設定還原

設定 › 備份與還原 › 從雲端硬碟還原或從檔案還原：先把目前的帳本連同照片寫到 `before-restore/`（只留最新 2 份，不進 Android 雲端備份），關閉帳本，解鎖畫面直接開在還原表單。選好檔案、雲端硬碟的備份或「還原前自動留下的帳本」後，先顯示備份時間與筆數再輸入密碼或救援碼。`LedgerVault.restore(replacing: true)` 才會覆蓋已存在的帳本：暫存資料庫通過完整性檢查前不動原帳本，失敗就保留原帳本。按返回回到原帳本。

## Android 自動備份

只帶一個檔。`allowBackup="true"`，備份規則（Android 12 以上 `res/xml/data_extraction_rules.xml`，11 以前 `res/xml/backup_rules.xml`）只包含 `files/cloud/`：裡面是帳本的加密備份（`記帳本.etbk`，不含照片，`LedgerFolder.cloudCopy`）。每次離開 App 且帳本有變，`EncryptedBackupManager.keepCloudCopy` 重寫一份；Android 約每天一次、在充電且連上 Wi-Fi 時把它送到使用者的 Google 帳戶，換手機的裝置轉移也只帶這個檔。帳本本身、無密碼帳本的金鑰（`quick-open.key`）、設定都不在備份裡。

重裝或換新手機時，Android 只放回這個檔；歡迎頁讀它的標頭（不需金鑰），顯示「還原 11 月 3 日的備份 · 1,234 筆紀錄」，點了才輸入密碼或救援碼還原，不會直接換掉帳本。選「建立新帳本」時，這份移到 `before-restore/`，不會被新帳本的備份蓋掉。無密碼帳本建立時就顯示一次救援碼，因為這份備份要用它打開。

`test/rules/backup_rules_test.dart` 檢查 manifest 與兩份規則都只包含 `files/cloud/`。

## 指紋或臉部解鎖

- `KeystoreHandler.kt` 在 Android Keystore 建立一把 AES-256-GCM 金鑰，每次使用都要指紋或臉部確認（`BIOMETRIC_STRONG`）；新增或刪除指紋後這把金鑰就失效。
- 第一次用密碼打開帳本時會請你確認一次指紋；之後可直接用指紋打開。拒絕後不再詢問；之後想用，在解鎖畫面點指紋即可。
- 指紋失效或換手機時，用密碼或救援碼打開。
- App 在背景超過「自動上鎖」選的時間（預設 5 分鐘），帳本會自動鎖上：App 還在背景時時間一到就鎖上、放掉帳本金鑰（選「立即」則離開就鎖），離開時的備份會先做完（最多等 15 秒，正在寫的備份仍會等它寫完）。超過 15 秒時，這次離開的 Android 雲端副本與交給背景工作的備份（outbox）可能沒有更新，會記在診斷紀錄，等下一次離開再補上；不會留下寫一半的檔案，帳本本身不受影響。15 秒之後，上鎖仍會等正在存的變更與已經在寫的備份寫完（`ledger.settled`、`_writing`），這段不設上限：它們是本機的檔案與資料庫寫入，切斷就等於在寫到一半時關閉帳本。重設金鑰途中要上鎖時，會等重設做完（或失敗）再鎖，不會在重設中關閉帳本：這段期間帳本在背景仍然開著，遮罩上寫「正在重設金鑰，完成後才會鎖上」。等待不設上限，因為強制關閉就是在重新加密到一半時關掉資料庫（review 135 LOW-1）；大帳本可能要數十秒。重設讀完帳本之後到換上新帳本之前，舊的資料庫不接受寫入（丟出錯誤，不會寫進即將丟掉的檔案）；這段期間回到 App 或過午夜也不套用通知上的確認、不補記到期的定期項目，等新帳本打開時再做，所以通知確認只會在紀錄進了留下來的帳本之後才從收件匣刪除（review 147 MED-2）。任何一組新的救援碼（建立帳本、重設金鑰、設定 › 新的救援碼、免密碼帳本第一次設密碼或第一次連結雲端硬碟／匯出、補發）在你按「存好了」之前都以帳本金鑰封存在帳本旁（`recovery-unseen`，不是明文），中途上鎖或 App 被關掉，下次解鎖會再顯示一次（重設的話也照樣列出舊金鑰的備份），還原或修復帳本後也一樣。新的封存先寫成 `recovery-unseen.next`（每次寫入用自己的暫存檔名，解鎖時清掉中斷留下的暫存檔），金鑰真的換了才取代原檔，所以失敗的重設不會蓋掉還沒看過、仍然有效的救援碼；換碼、重設與「存好了」一次只做一件、依序進行，所以同時換兩次時封存的就是有效的那組，按「存好了」也只刪除畫面上那一組的封存，之後才換出的那組留到下次解鎖（review 143 LOW-2）。免密碼帳本補發救援碼時，有還沒看過、仍然有效的那組就沿用它，不再換一次；解鎖時只有確定打不開或已經失效的封存才會刪除，讀不到等暫時性的錯誤會留到下次；判斷時看的是帳本存著的金鑰（`keyring.json`），不是這次開啟手上的，兩者不同時一律留著。每一種解鎖都先等進行中的換碼做完才讀金鑰；換碼途中上鎖時，還沒換到金鑰的那次就不換（舊的救援碼照樣能用、封存在下次解鎖時刪除），已經關閉的開啟也不能再寫入金鑰，所以不會把舊的金鑰寫回去（review 147 MED-1）。封存用的金鑰由資料庫金鑰衍生（`FileBox.recovery`），拿到資料庫金鑰的人在救援碼還沒看過的期間也拿得到救援碼；App 的每一種解鎖方式都先取得主金鑰，所以沒有實際的攻擊路徑。重設沒完成時，下次解鎖會說金鑰沒有換；金鑰已經換了、只是之後的小步驟（記下救援碼已交付、免密碼金鑰改名）失敗時，重設照樣算完成，只記在診斷紀錄。在背景才打開的帳本（例如還原在離開後才完成）也照同樣的時間鎖上；手機把 App 凍結而計時沒跑完時，回來那一刻再判斷一次。回來時的時間同時用手機時鐘與只會往前走的時鐘計算，把手機時間調回去會直接鎖上。
- 密碼打錯後的等待、「最近刪除」的計時，用手機開機後經過的時間（`SystemClock.elapsedRealtime`，含休眠）與開機次數（`Settings.Global.BOOT_COUNT`）計算（`LockHandler.kt` 的 `uptime`），調手機時間不影響，關掉 App 再打開也沿用。手機重新開機後無法得知中間經過多久：密碼等待從頭算，最近刪除算重新開機以來經過的時間，至少 1 天（兩次都由手機給開機次數時；經過時間比上次小表示重開過機）。手機不提供開機次數時，密碼等待改用手機時鐘，最近刪除則把每次啟動 App 當作重新開機（每次最多算 1 天，App 開著時用碼錶，只會少算）。
- 離開 App 時（含拉下通知欄）整個畫面，連同開著的表單與對話框，都蓋上只有「記帳本」字樣的遮罩，多工畫面看不到金額（`PrivacyCover`）。Android 13 以上 App 不提供多工畫面縮圖（`setRecentsScreenshotEnabled(false)`）；Android 12 以下，離開時（按主畫面或多工鍵的 `onUserLeaveHint`，以及 `onPause`）視窗先加上 `FLAG_SECURE`、回來（`onResume`）再依「禁止截圖」的設定，縮圖一律是空白，不必等遮罩畫出來（`LockHandler.kt` 的 `WindowGuard`）。

## Google 日曆

`CalendarBridge.kt` 用 Android 的 `CalendarContract` 寫事件，不需要 Google API 金鑰：手機上登入的 Google 帳號日曆會由 Google 日曆 App 同步。事件說明的最後一行是「記帳本#」加識別碼，App 只會改寫或刪除自己建立的事件。

刪掉舊事件與寫入新事件在同一批（`applyBatch`）、不設 yield point，日曆在一次交易內套用：中途失敗時日曆維持原樣。系統日曆一批少於 500 個操作，所以一次最多寫 450 個操作（每個事件 1 個，加上每個提醒 1 個）；放不下的是最遠的事件，等之後同步再寫。沒有提醒的事件不標記 `HAS_ALARM`。

## 正式簽章

1. 建立金鑰（只做一次；檔案和密碼要另外安全保存，遺失就無法更新 App）：

   ```bash
   keytool -genkey -v -keystore ~/expense-tracker.jks -keyalg RSA -keysize 2048 -validity 10000 -alias expense-tracker
   ```

2. 在 GitHub 的 Settings › Secrets and variables › Actions 新增下表的 4 個 Secrets（`.jks` 先 `base64 -w0` 轉成文字）。

   | 名稱 | 內容 |
   | --- | --- |
   | `ANDROID_PREVIEW_KEYSTORE_BASE64` | `.jks` 的 base64 |
   | `ANDROID_PREVIEW_STORE_PASSWORD` | keystore 密碼 |
   | `ANDROID_PREVIEW_KEY_ALIAS` | 金鑰別名 |
   | `ANDROID_PREVIEW_KEY_PASSWORD` | 金鑰密碼 |

  CI 的建置（`android.yml` 的 `build`）看不到這些 Secrets，產出的是 debug 簽章的 APK；只有 main 驗證通過後，另一個不取出程式碼的 `sign` job 用 `apksigner` 換上正式簽章、確認不是 debug 金鑰，再交給 `publish` 發布。
3. 本機建置時改建立 `apps/expense_tracker/android/key.properties`（已在 `.gitignore`）：

   ```properties
   storeFile=/home/you/expense-tracker.jks
   storePassword=…
   keyAlias=expense-tracker
   keyPassword=…
   ```

4. Google 雲端硬碟登入用的 Android OAuth 用戶端要填發佈簽章的 SHA-1：`keytool -list -v -keystore ~/expense-tracker.jks -alias expense-tracker`（設定步驟見上方「Google 雲端硬碟備份」）。

## 上架 Google Play 前（預留，現在不啟用）

現在只發布側載版；下面是上架 Google Play 時要做的事，已預留的設定都**預設關閉**，側載版的套件名 `io.github.swz0103.expensetracker`、簽章、`update.json` 更新流程與 CI 產出都不受影響（SEC-09）。

1. **套件名**：Play 採用 Play App Signing，Google 用自己的金鑰簽 Play 版，和側載版的簽章不同；兩者套件名相同時，手機上互相無法覆蓋，使用者只能先解除安裝（帳本在 App 的私有資料夾，會一起刪掉）。`build.gradle.kts` 的 `play` flavor 已預留 `applicationIdSuffix`，只在明確加 `-PplayApplicationIdSuffix=.play` 時生效（例如 Play 版成為 `io.github.swz0103.expensetracker.play`，可與側載版並存，使用者用備份檔搬過去）。啟用前還要一起處理：
   - `res/xml/shortcuts.xml` 的 `targetPackage` 寫死了套件名，Play 版要有自己的一份（放 `src/play/res/xml/shortcuts.xml`）。
   - Google Cloud 的 Android OAuth 用戶端綁套件名與簽章 SHA-1：Play 版要另建一個，填新套件名與 Play Console「應用程式簽署」頁的 SHA-1（不是上傳金鑰的）。
   - `android.yml` 的 `play` job 加上 `-PplayApplicationIdSuffix=.play`，並把檢查改成新套件名。
2. **簽章的位置**：Play 版的上傳金鑰（upload key）與側載版的正式金鑰分開，不要重用 `ANDROID_PREVIEW_*`。做法比照 `sign`：新增 GitHub Environment `play-signing`（需審核、只限 main），放 `ANDROID_PLAY_UPLOAD_KEYSTORE_BASE64`、`ANDROID_PLAY_UPLOAD_STORE_PASSWORD`、`ANDROID_PLAY_UPLOAD_KEY_ALIAS`、`ANDROID_PLAY_UPLOAD_KEY_PASSWORD`，由一個不取出程式碼的 `play-sign` job 用 `jarsigner` 簽 `play` job 產出的 `.aab` 再上傳。這些 Secrets 與 job 目前都不存在；`build.gradle.kts` 的 release 簽章仍只讀 `key.properties`。
3. **精準鬧鐘的申報**：主清單宣告了 `SCHEDULE_EXACT_ALARM`（「準時提醒」，使用者在提醒設定開啟、並到系統設定允許後才用）。Google Play 只讓核心功能是鬧鐘或行事曆的 App 預設使用精準鬧鐘，其他 App 要在 Play Console 的「應用程式內容 › 敏感權限」申報用途，或不宣告。兩個選擇：
   - 申報：用途寫「使用者自己開啟的卡費與定期扣款到期提醒，需在指定的分鐘響」；Android 14 起新安裝預設不允許，App 已會引導到系統設定，被拒時照樣用不精準的鬧鐘。
   - 不宣告：在 `src/play/AndroidManifest.xml` 用 `tools:node="remove"` 拿掉 `SCHEDULE_EXACT_ALARM`；`Reminders.kt` 在 `canScheduleExactAlarms()` 為否時已改用 `setAndAllowWhileIdle`（不精準，Android 可能延後幾分鐘），「準時提醒」在 Play 版要隱藏或註明。
   不論哪一種，`REQUEST_INSTALL_PACKAGES` 都不在 Play 版裡（`play` job 已檢查）。
4. **資料安全表單與隱私權政策**：Play Console 的資料安全表單照 [privacy.md](privacy.md) 的資料流表逐項填（開發者沒有伺服器；送到證交所等的股票代號、使用者開啟的雲端硬碟與日曆同步要依 Google 的定義判斷是否算「收集」或「分享」），隱私權政策網址填 `docs/privacy.md` 在 GitHub 的網址。

## 分支保護

main 只能經由通過檢查的 PR 改變，正式簽章的 APK 才只會從驗證過的程式建出來。在 GitHub 的 Settings › Rules › Rulesets › New branch ruleset：

1. **Ruleset Name** 隨意（例如 `main`），**Enforcement status** 選 Active。
2. **Bypass list**：Add bypass › Repository admin，模式改成 **For pull requests only**。整合驗證（`dart`、`flutter-host`）只在改到程式（`apps/`、`packages/`、`infrastructure/`、`tooling/`、`.github/`）時才跑；只改文件的 PR 只有 `links`（`docs.yml`，每個 PR 都跑，檢查連結、標題錨點與摘要），等它通過後再靠這個例外在 PR 頁勾「略過規則」合併；直接推到 main 仍然被擋。
3. **Target branches**：Add target › Include default branch。
4. **Rules** 勾選：
   - Restrict deletions、Block force pushes（預設已勾）。
   - Require a pull request before merging：Required approvals 設 0（只有一個人時，作者不能核准自己的 PR），其餘子選項不勾。
   - Require status checks to pass：不勾「Require branches to be up to date」；Add checks 加入 `dart`、`flutter-host`、`build`、`links`（名字要 CI 跑過才搜得到；`build` 有 App 與網頁預覽兩個，都要過）。
5. 不要勾 Restrict creations／updates（會擋到 CI 與工作分支）、Require linear history（合併 commit 會被擋）、Require signed commits、Require deployments、code scanning 與 Copilot 審查。
6. 按 Create。之後 PR 頁會列出這幾項必過的檢查，沒全綠前合併按鈕不能按。

## 本機建置

```bash
cd apps/expense_tracker
flutter build apk --release --flavor sideload -PallowDebugSignedRelease=true \
  --target-platform android-arm64 \
  --split-debug-info=build/symbols   # 和 CI 相同；或 flutter run --release
```

`--target-platform` 不加也能建置，只是多編譯兩種架構的程式碼，release 仍只打包 arm64。
