# Android

> Android 端的建置與發布、App 內更新、兩個建置版本、函式庫與授權、簽章與換金鑰、Google 的開發者驗證、上架 Google Play 前要做的事與分支保護；手機上的功能（權限、通知、小工具、解鎖、日曆）與備份各有一頁。

`apps/expense_tracker/android/` 由 Flutter 3.47.5 的範本產生，再加上下面幾項。

| 頁 | 寫什麼 |
| --- | --- |
| [手機上的功能](android/device.md) | application ID、權限、收件匣、通知、收據照片、桌面小工具、生物辨識解鎖與自動上鎖、Google 日曆 |
| [備份與還原](android/backup.md) | 雲端硬碟、手機資料夾、不打開 App 的背景備份、從設定還原、Android 自動備份 |
| 這一頁 | 下載安裝檔、App 內更新、兩個建置版本、函式庫與授權、正式簽章、開發者驗證、上架 Google Play 前、分支保護、本機建置 |

## 下載安裝檔

**什麼時候發布**：

- 每次 main 有變更，`V2 integration validation` 跑完且全部通過後，`Android APK` 工作流程（`.github/workflows/android.yml`）建置同一個 commit。
- 發布在這個版號自己的 release `v<版號>`：`ExpenseTracker-<版號>.apk`，旁邊有 `update.json` 與測試帳本 `test-ledger.etbk`，並標成 GitHub 的最新版。
- 驗證每次 push 只跑一次：驗證進行中又有好幾次 push 時，GitHub 只留最新一次排隊，中間的 commit 不會各自驗證與發布。
- PR 與手動執行只檢查能否建置；PR 的建置有新 push 時會取消舊的。每次建置都檢查 16 KB 分頁對齊。

**四個工作**：

| 工作 | 做什麼 |
| --- | --- |
| `play` | 另外建置給 Google Play 的 `play` 版（App Bundle，不上傳到任何地方），確認它的清單沒有 `REQUEST_INSTALL_PACKAGES`、程式裡沒有自我更新的程式碼；`publish` 也要等它通過 |
| `build` | 只有讀取權限、看不到簽章 Secrets；建置 `sideload` 版的 APK 並存下（沒有金鑰，要明確加 `-PallowDebugSignedRelease=true` 才會用 debug 金鑰簽署，否則 release 建置會失敗） |
| `sign` | 只在驗證過的 main 執行；簽章金鑰放在 GitHub Environment `release-signing` 的 Secrets（需審核才能使用）。不取出程式碼，用 `apksigner` 換上正式簽章、確認不是 debug 金鑰，並寫出 `update.json` |
| `publish` | 唯一能寫 release 的工作，只取出 `.github/scripts` 的發布腳本（不建置、不執行其他程式碼） |

`publish` 有自己的 concurrency 群組且不取消進行中的執行，所以之後完成的驗證（即使失敗或略過）或建置都不會把它中途打斷；main 的建置也依序排隊，發布順序與 commit 順序一致。

**release 與標籤**：

- `publish` 先打標籤 `v<版號>`（打了就不移動，也不刪除），再建立這個版號的 release。
- release 先建成草稿，三個檔案都上傳後才公開並標成最新版，所以沒有人（包括 App）會看到缺安裝檔的 release。說明列出 `whats_new.txt` 的每一行與 APK 的 SHA-256。
- 版號只在要發布時升，所以同一個版號只發布一次。重跑時發現這個版號已經公開發布（不是草稿）而且有 APK 就不再動它；上一次在上傳之後失敗留下的草稿即使已有 APK，重跑也會把它標好、公開。
- GitHub 上保留最近 5 個 release（依版號，各自連同 APK），新版出問題時可以退回前幾版；更早的 release 在發布後由 `publish` 的最後一步刪掉，標籤都保留（保留幾個是那一步的 `KEEP`）。
- App 讀 `releases/latest`，任何舊版手機都找得到最新的那一版。各版寫出的帳本與備份樣本留在 repo 的 `apps/expense_tracker/test/fixtures/books`，不靠標籤。

**版本號**（versionCode）：

- 版本名稱取自 `pubspec.yaml`；版本號是 `BUILD_BASE`（`android.yml` 開頭）加上工作流程的執行次數（run number）。run number 只在同一個工作流程檔內遞增，工作流程改名、重建或 repo 搬家都會從 1 重算，所以加上基數。
- `build` 的第一步「The build number is above the latest release's」讀最新 release 與其他還留著的版本 release（草稿不算）的 `update.json`，取其中最大的版本號。新的版本號不大於它時，main 的建置直接失敗（PR 與手動執行只警告），錯誤訊息寫出是哪一版的哪個版本號；遇到時把 `BUILD_BASE` 再加 10000。
- 一律取最大值，是因為手機可能已裝了留著的任何一版：把較舊的 release 手動標成最新版來退回之後，較新的那版仍留著。`publish` 也照同一個最大值決定要不要標成最新版。
- 最新的 release 沒有 `update.json`（例如有人手動建的）或其中沒有版本號時，`build` 與 `publish` 都警告，只和其他留著的版本 release 比；一個都沒有版本號時，main 的建置與 `publish` 都失敗（PR 只警告），要手動替最新的 release 補上 `update.json` 或刪掉它，再重跑。
- 手動建立的 release 不要附 APK，除非也附上寫了版本號的 `update.json`：版本號無從得知的 release 不會被比較，有人下載安裝了它，之後版本號較小的新版就會被那支手機拒裝。
- 版本號一律以十進位讀（前導 0 不會被當成八進位）；`update.json` 的版本號不是數字時，main 也失敗。從 GitHub 讀到的標籤與版本號只留英數字和 `.`、`_`、`+`、`-` 才印進記錄，不會被當成工作流程指令。
- 0.22.0 以前直接用 run number（0.22.0 是 478），基數讓之後的每一版都比它大。版本名稱、版本號與 commit 也以 `--dart-define`（`APP_VERSION`、`APP_BUILD`、`APP_COMMIT`）傳進 App，顯示在「設定 › 關於」。
- 版號檢查、標最新版與清理舊 release 的邏輯在 `.github/scripts/`，由 `tooling/architecture_checks/test/release_workflow_test.dart` 以假的 `gh` 實際執行（只改這些腳本的 PR 也會觸發驗證與 Android 建置）。

**安裝檔的內容與簽章**：

- APK 只含 arm64（現行手機都是）：CI 用 `--target-platform android-arm64` 建置，`build.gradle.kts` 的 release 也只收 `arm64-v8a`（debug 與 profile 不限，模擬器才能跑 x86_64）。大小約 31 MB，`build` 每次把大小寫進工作流程的摘要。
- 除錯符號不放進安裝檔，每次建置另存成工作流程的 artifact `symbols-<commit>`（保留 90 天），用 `flutter symbolize` 還原當機堆疊。artifact 以實際建置的 commit 命名：main 是驗證過的 commit，PR 是 GitHub 測試用的合併 commit。
- 中文字型只帶常用字（`tool/subset_fonts.py`），做法與大小見 [App 的 README](../apps/expense_tracker/README.md)。
- 正式金鑰的原始備份已不可得，GitHub 的四個 `ANDROID_PREVIEW_*` secret 可能是唯一一份，**不可刪除**：少了它，手機上的 App 就再也無法更新。
- main 的安裝檔一定用正式金鑰簽章：缺 Secrets 時工作流程直接失敗，不會發出無法覆蓋安裝的版本。正式金鑰只在 `sign` 工作裡寫出（簽完即刪除），建置過程（Gradle 外掛與套件的程式）碰不到它。
- PR 與手動執行一律用 debug 金鑰；debug 簽章的安裝檔只供試用，不能覆蓋正式版。

**發布前在模擬器打開一次**：Release 版經 R8 縮減。WorkManager 啟動時以名稱找 Room 產生的 `WorkDatabase_Impl`，`android/app/proguard-rules.pro` 保留它與各 worker 的建構子（少了它 App 一打開就停止運作）。CI 每次建置後都在模擬器上安裝這個 APK、打開、切到背景再打開（`.github/scripts/launch-check.sh`），閃退就失敗、不發布；測試版也同樣打開一次，並留下一張畫面。

## App 內更新

**`update.json`**：每次發布時，`android.yml` 在 APK 旁邊放它：

- `build` 為版本號（`BUILD_BASE` + run number，與 App 的 `APP_BUILD`、APK 的 versionCode 相同）；另有 `version`、`commit`、`sha256`、`size`。
- `notes` 是 `apps/expense_tracker/whats_new.txt` 的每一行，App 更新前在浮窗裡列出。
- release 在檔案都上傳後才公開，所以它說的版本一定下載得到。

**App 怎麼更新**：

- App（`lib/src/features/settings/model/app_update.dart`）從 `github.com/swz0103/ExpenseTracker-V2/releases/latest/download/update.json` 讀最新版的資訊（repo 是公開的，不需登入），再到那個版號的 release 下載 `v<版號>/ExpenseTracker-<版號>.apk`。
- 背景的 `UpdateWorker.kt` 也讀同一個 `update.json`，下載到快取 `updates/`（啟動時清掉）。
- `UpdateHandler.kt` 先核對（`UpdateGate.kt`）：大小不超過 150 MiB（`maxApkBytes`，Dart 端也在下載時擋）、SHA-256、APK 內的套件名等於本 App、版本碼嚴格大於已安裝的、簽章憑證的 SHA-256 與正在執行的 App 相同（或是由那把金鑰交接出來的新金鑰，見[換金鑰](#換金鑰)）。任何一項不符就刪掉檔案不安裝。
- 通過才以 `FileProvider` 交給系統安裝程式（`REQUEST_INSTALL_PACKAGES`；Android 8 以上第一次會開「安裝不明應用程式」設定）。Android 只在簽章相同時才覆蓋安裝，資料保留；側載的 App 不能在背景自動更新，每次都要使用者確認。
- Android 沒有裝上時，App 說得出原因：還沒向 Google 登記、查不到開發者（沒有網路）、被手機的防護擋下、空間不足（`InstallSession.kt`）；原因也記在診斷裡。

**退回舊版**：

- 從 GitHub Releases 下載保留的前幾版 APK（簽章相同）。
- Android 不讓版本號較低的 APK 直接蓋過較新的，所以要先在 App 內備份（雲端硬碟或資料夾），解除安裝（會刪掉手機上的帳本），裝舊版，再從歡迎頁「還原備份」。
- 新版寫出的備份，舊版不一定讀得懂；舊版本身留下的備份才確定能還原。

## 兩個建置版本

Android 有兩個 product flavor（`android/app/build.gradle.kts`；`pubspec.yaml` 的 `default-flavor` 是 `sideload`）：

- `sideload` 是發布在 GitHub Releases 的版本，有上面的自我更新。
- `play` 是預留給 Google Play 的版本（還沒上架，套件名目前相同；上架前要做的事見「上架 Google Play 前」）。政策不允許 App 用 Play 以外的方式更新自己，所以它沒有 `REQUEST_INSTALL_PACKAGES`、沒有 `UpdateHandler`／`UpdateWorker`（`src/play` 只有空的 `SelfUpdate`）、沒有 `updates/` 的 FileProvider 路徑，也不會連網檢查更新，「關於」看不到更新的介面。
- Dart 端只在 `lib/src/core/platform/distribution.dart` 的 `canSelfUpdate` 判斷這件事。
- 兩個 flavor 的 debug 與 profile 建置，套件名結尾都多 `.dev`、名稱是「Extra（測試）」：從電腦跑的測試只動得到它，動不到手機上的正式版。從 `lib/main_dev.dart` 建置的測試版，第一次打開就有一本假帳可以看。

`compileSdk`（36.1，androidx.biometric 1.4.0 要求的次版本）、`targetSdk`（36）與 `minSdk`（24）寫在 `build.gradle.kts`，不跟著 Flutter 預設浮動。沒有 `key.properties`（在 `apps/expense_tracker/android/` 下）時，release 的 APK 與 Bundle 建置會失敗並說明原因；要建 debug 簽章的 release（CI 就是，之後由 `sign` 換簽章）要明確加 `-PallowDebugSignedRelease=true`。

## 函式庫與授權

**Gradle lockfile**：Android 函式庫的版本鎖在 `android/app/gradle.lockfile` 與 buildscript 的 lockfile（做法寫在 `build.gradle.kts`）。

- lockfile 由 `gradle-locks.yml` 產生：改到 Android 建置、App 的 `pubspec.lock` 或任何工作流程的 PR 都會自動跑，也可以手動執行。
- 它把新的 lockfile 存成 artifact，與已提交的不同就失敗；下載後解壓到 `apps/expense_tracker/android` 再提交。
- Flutter 引擎本身（`io.flutter:*`）不鎖，但它的 Android embedding 帶進來的函式庫（`androidx.window`、`androidx.fragment` 等）有鎖。所以升級 Flutter（各工作流程的 `flutter-version`，必須全部相同，由 `tooling/architecture_checks/test/flutter_pin_test.dart` 檢查）也要一起更新 lockfile。

**「開源授權」頁**（`lib/src/app/bundled_licenses.dart`）的清單也來自 lockfile：

- Flutter 只自動列出 Dart 套件的授權；SQLCipher、OpenSSL、SQLite、字型與 Android 函式庫的授權全文放在 `assets/licenses/`，由 App 啟動時以 `LicenseRegistry.addLicense` 註冊。
- `test/app/bundled_licenses_test.dart` 逐行讀 lockfile 的 release 依賴：新加的函式庫沒有對應的授權就失敗。
- Google 的函式庫（Play 服務、ML Kit 等）內含的開源元件授權由 `tool/google_notices.py` 從 AAR 讀出、寫成 `assets/licenses/google-third-party.json`；這些函式庫的版本一變，測試會要求重跑它（`python3 tool/google_notices.py`，在 `apps/expense_tracker`）。
- 每個 release 函式庫的 NOTICE 檔（Apache-2.0 第 4(d) 條；Android 的建置會把 `META-INF/NOTICE*` 拿掉）由 `tool/notice_files.py` 讀出、寫成 `assets/licenses/notice-files.json`，有內容的會列在授權頁；lockfile 一變，測試同樣要求重跑。
- CI 的 `build` 也確認 APK 裡有這些檔案。

`gradle-locks.yml` 寫 lockfile 時會一起重跑這兩支腳本，結果放在 artifact `license-notices`：

- 兩支腳本先讀 Gradle 快取（`~/.gradle/caches/modules-2/files-2.1`）：上一步解析 lockfile 時已下載每個 POM 與各函式庫的 aar/jar。檔案內容要符合 Gradle 以 SHA-1 命名的資料夾才採用，所以和網路下載的位元組完全相同。
- 快取沒有的才連網。`notice_files.py` 遇到忙碌的庫會照 Retry-After 有上限地重問；Maven Central 一直回 429 時改問它在 Google 上的鏡像 `maven-central.storage-download.googleapis.com`，鏡像沒有該檔就仍以 Central 的失敗結束。下載的檔案在傳輸中壞掉時只重抓一次。
- 任何失敗都在 stderr 寫明原因再以 1 結束，不會無聲失敗。失敗時 lockfile 的 artifact `gradle-lockfiles` 照樣上傳（排在它們之前），lockfile 是否最新的比對也照樣執行。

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

4. Google 雲端硬碟登入用的 Android OAuth 用戶端要填發佈簽章的 SHA-1：`keytool -list -v -keystore ~/expense-tracker.jks -alias expense-tracker`（設定步驟見 [備份與還原](android/backup.md#google-雲端硬碟備份)）。

### 離線備份

GitHub 的 Secrets 只能寫入、不能讀出，所以備份要由工作流程加密後交出來。repo 是公開的，產出的檔案別人也下載得到，**一定要先用只有擁有者解得開的憑證加密**。keystore 的兩個密碼與別名也只存在 Secrets，要一起備份：少了密碼，keystore 打不開。

1. 在自己的電腦做一組只用來收備份的金鑰，會問一個密碼；`backup-key.pem` 不要離開這台電腦。Windows 在 PowerShell 用 Git 附的 `& "C:\Program Files\Git\usr\bin\openssl.exe"` 代替 `openssl`（不要在 Git Bash 做，`/CN=` 會被當成路徑改掉）：

   ```bash
   openssl req -x509 -newkey rsa:4096 -days 36500 -subj "/CN=backup" \
     -keyout backup-key.pem -out backup-cert.pem
   ```

2. 用一個手動執行、`environment: release-signing` 的一次性工作流程，把 keystore 與寫著別名、密碼的 `passwords.txt` 包成一個 tar，用 `backup-cert.pem` 加密（`openssl cms -encrypt -aes-256-cbc -binary -outform DER`）後存成保留 1 天的 artifact。加密前先核對 keystore 的憑證就是已發布 APK 的那一張。做完就把這個工作流程與 artifact 刪掉；四個 Secrets 都不動。
3. 下載後在同一台電腦解開，用 `passwords.txt` 裡的密碼打得開，而且憑證的 SHA-256 與發布的 APK 相同（`apksigner verify --print-certs`）才算備份好：

   ```bash
   openssl cms -decrypt -binary -inform DER -in release-key.enc -inkey backup-key.pem -out backup.tar
   tar -xf backup.tar
   keytool -list -v -keystore release.jks
   ```

4. keystore 與密碼分開放在兩個不同的地方（例如一支收起來的隨身碟與密碼管理員），再把電腦上解開的檔案刪掉。

### 換金鑰

金鑰外洩或要換新時，用 APK 簽章 v3 的「交接」：舊金鑰簽名證明新金鑰是自己人，手機照樣覆蓋更新、資料保留。

- **先決條件**：手機上的 App 已經是認得交接的版本（0.26.0 起，`UpdateGate.kt`）；更早的版本會在 App 內拒絕新金鑰，只能從 GitHub 下載 APK 自己安裝。所以發布 0.26.0 後，等大家都更新過再換。
- **舊金鑰仍要留著**：Android 13 以上用新金鑰，12 以下仍然看舊金鑰，所以每次簽章兩把都要用。

```bash
apksigner rotate --out lineage --old-signer --ks old.jks --new-signer --ks new.jks
apksigner sign --ks old.jks --next-signer --ks new.jks --lineage lineage app.apk
apksigner verify --verbose --print-certs app.apk   # 13 以上是新憑證，12 以下是舊憑證
```

之後要跟著改的：`sign` 工作多一組新金鑰的 Secrets 與 `lineage`、Google Cloud 的 Android OAuth 用戶端加上新的 SHA-1、[開發者驗證](#開發者驗證)登記新的 SHA-256。

## 開發者驗證

Google 從 2027 年起，在通過認證的 Android 手機上只讓「開發者已登記」的 App 直接安裝與更新，不從 Google Play 下載的也算（[說明](https://developer.android.com/developer-verification)、[常見問題](https://developer.android.com/developer-verification/guides/faq)；各地上路的時間以 Google 公告為準）。已經裝好的 App 照常能用，只是沒登記就更新不了。

**登記**（只有持有正式金鑰的人做得到）：

1. 選帳號：自己與親友用，選[有限散布](https://developer.android.com/developer-verification/guides/limited-distribution)（免費、不用交證件，要 Google 帳號與兩步驟驗證，最多 50 台裝置）；要給任何人下載，選完整散布（一次 25 美元，要驗證身分）。
2. 到 [Android Developer Console](https://developer.android.com/developer-verification/guides/android-developer-console) 填套件名 `io.github.swz0103.expensetracker` 與正式簽章的 SHA-256（`apksigner verify --print-certs ExpenseTracker-<版號>.apk`）。
3. 照畫面指示，把 Google 給的內容包進一個 APK，用正式金鑰簽好上傳，證明金鑰是自己的。

**還沒登記的手機**：App 會說「還沒向 Google 登記」，帳本不受影響。要繼續更新，在手機的開發人員選項打開進階安裝流程（要重新開機、確認身分，並等一天），或從電腦用 `adb install -r` 安裝。

## 上架 Google Play 前（預留，現在不啟用）

現在只發布側載版；下面是上架 Google Play 時要做的事。已預留的設定都**預設關閉**，側載版的套件名 `io.github.swz0103.expensetracker`、簽章、`update.json` 更新流程與 CI 產出都不受影響。

1. **套件名**：Play 採用 Play App Signing，Google 用自己的金鑰簽 Play 版，和側載版的簽章不同；兩者套件名相同時，手機上互相無法覆蓋，使用者只能先解除安裝（帳本在 App 的私有資料夾，會一起刪掉）。
   - `build.gradle.kts` 的 `play` flavor 已預留 `applicationIdSuffix`，只在明確加 `-PplayApplicationIdSuffix=.play` 時生效（例如 Play 版成為 `io.github.swz0103.expensetracker.play`，可與側載版並存，使用者用備份檔搬過去）。
   - 長按圖示的捷徑（`shortcuts.xml`）已跟著套件名走：範本在 `src/main/shortcuts/shortcuts.xml`，Gradle 每個建置把自己的 `applicationId` 填進 `targetPackage` 再產生 `res/xml/shortcuts.xml`，不用另做 Play 版的一份。
   - Google Cloud 的 Android OAuth 用戶端綁套件名與簽章 SHA-1：Play 版要另建一個，填新套件名與 Play Console「應用程式簽署」頁的 SHA-1（不是上傳金鑰的）。
   - `android.yml` 的 `play` job 加上 `-PplayApplicationIdSuffix=.play`，並把檢查改成新套件名。
2. **簽章的位置**：Play 版的上傳金鑰（upload key）與側載版的正式金鑰分開，不要重用 `ANDROID_PREVIEW_*`。
   - 做法比照 `sign`：新增 GitHub Environment `play-signing`（需審核、只限 main），放 `ANDROID_PLAY_UPLOAD_KEYSTORE_BASE64`、`ANDROID_PLAY_UPLOAD_STORE_PASSWORD`、`ANDROID_PLAY_UPLOAD_KEY_ALIAS`、`ANDROID_PLAY_UPLOAD_KEY_PASSWORD`。
   - 由一個不取出程式碼的 `play-sign` job 用 `jarsigner` 簽 `play` job 產出的 `.aab` 再上傳。
   - 這些 Secrets 與 job 目前都不存在；`build.gradle.kts` 的 release 簽章仍只讀 `key.properties`。
3. **精準鬧鐘的申報**：主清單宣告了 `SCHEDULE_EXACT_ALARM`（「準時提醒」，使用者在提醒設定開啟、並到系統設定允許後才用）。Google Play 只讓核心功能是鬧鐘或行事曆的 App 預設使用精準鬧鐘，其他 App 要在 Play Console 的「應用程式內容 › 敏感權限」申報用途，或不宣告。兩個選擇：
   - 申報：用途寫「使用者自己開啟的卡費與定期扣款到期提醒，需在指定的分鐘響」；Android 14 起新安裝預設不允許，App 已會引導到系統設定，被拒時照樣用不精準的鬧鐘。
   - 不宣告：在 `src/play/AndroidManifest.xml` 用 `tools:node="remove"` 拿掉 `SCHEDULE_EXACT_ALARM`；`Reminders.kt` 在 `canScheduleExactAlarms()` 為否時已改用 `setAndAllowWhileIdle`（不精準，Android 可能延後幾分鐘），「準時提醒」在 Play 版要隱藏或註明。
   - 不論哪一種，`REQUEST_INSTALL_PACKAGES` 都不在 Play 版裡（`play` job 已檢查）。
4. **資料安全表單與隱私權政策**：Play Console 的資料安全表單照 [privacy.md 的「Google Play 資料安全表單」](privacy.md#google-play-資料安全表單)逐項填，那裡寫了每一項的答案與理由（股票代號、雲端硬碟、日曆同步怎麼判斷）。隱私權政策網址見同一份的[「這份政策的公開網址」](privacy.md#這份政策的公開網址)。
5. **自動帶入要的權限**：
   - **通知存取權**（`BIND_NOTIFICATION_LISTENER_SERVICE`，讀刷卡通知；兩個版本的 `CardNotices` 都宣告了）：使用者在系統設定自己開。打開系統設定前，「讀刷卡通知」的面板先寫讀什麼、不留什麼、存在哪裡。Play Console 的「敏感權限」申報清單目前沒有它，但 Play 的使用者資料政策要求在要求權限前，App 內先清楚說明讀什麼、做什麼用（顯著揭露）並取得同意；上架時照 Google 當時的說明再核對一次。
   - **Gmail 唯讀**（`gmail.readonly`，讀銀行的消費彙整信）：Google 的受限範圍。只供自己用，不送審，所以上架版沒有這個開關（`LifecycleServices.mail` 只在 `canSelfUpdate` 時建立）；要開放給大家，OAuth 同意畫面得先通過 Google 驗證，通常還要第三方安全評估，並遵守「有限使用」規定。設定步驟見 [backup.md](android/backup.md#gmail-唯讀自己用)。
   - **`POST_NOTIFICATIONS`** 已宣告（提醒用），Play 不需要另外申報。

## 分支保護

main 只能經由通過檢查的 PR 改變，正式簽章的 APK 才只會從驗證過的程式建出來。在 GitHub 的 Settings › Rules › Rulesets › New branch ruleset：

1. **Ruleset Name** 隨意（例如 `main`），**Enforcement status** 選 Active。
2. **Bypass list**：Add bypass › Repository admin，模式改成 **For pull requests only**。
   - 整合驗證（`dart`、`flutter-host`）只在改到程式（`apps/`、`modules/`、`packages/`、`infrastructure/`、`tooling/`、`.github/`）時才跑。
   - 這份清單由 `tooling/architecture_checks/test/workflow_paths_test.dart` 對照磁碟上的頂層資料夾檢查：有套件或 Gradle 建置檔的頂層資料夾都要在清單裡，新增的資料夾不會被漏掉。
   - 這個例外只在 PR 頁只列出 `links`、而且 PR 只改文件時使用；改到程式的 PR 一律等整合驗證通過。
   - 只改文件的 PR 只有 `links`（`docs.yml`，每個 PR 都跑，檢查連結、錨點、摘要、反引號裡的路徑與段落長度），等它通過後再靠這個例外在 PR 頁勾「略過規則」合併；直接推到 main 仍然被擋。
3. **Target branches**：Add target › Include default branch。
4. **Rules** 勾選：
   - Restrict deletions、Block force pushes（預設已勾）。
   - Require a pull request before merging：Required approvals 設 0（只有一個人時，作者不能核准自己的 PR），其餘子選項不勾。
   - Require status checks to pass：不勾「Require branches to be up to date」；Add checks 加入 `dart`、`flutter-host`、`build`、`links`、`baseline-protection`（名字要 CI 跑過才搜得到；`baseline-protection` 只在 PR 跑，擋住沒寫 `Baseline-Change:` 就改基準測試或放寬棘輪的 PR；`build` 有 App 與網頁預覽兩個，有跑的都要過，網頁預覽的在同樣的範圍都會跑，所以改到程式的 PR 一定有；手動啟動的檢查不算數；`flutter-host` 代表同時跑的 `flutter-modules` 與 `flutter-app`，兩者都過它才過，所以這兩個不必另加）。
5. 不要勾 Restrict creations／updates（會擋到 CI 與工作分支）、Require linear history（合併 commit 會被擋）、Require signed commits、Require deployments、code scanning 與 Copilot 審查。
6. 按 Create。之後 PR 頁會列出這幾項必過的檢查，沒全綠前合併按鈕不能按。
7. 不列為必要的檢查：`osv`（`supply-chain.yml`）與 `locks`（`gradle-locks.yml`）只在改到鎖檔時才跑，列為必要會讓沒改鎖檔的 PR 永遠等不到它們；它們失敗時 PR 頁照樣是紅的，不要在紅燈時合併。`emulator` 與夜間的變異測試不在 PR 上跑。
8. 這份設定存在 GitHub，不在版本庫裡；改了上面的清單，就照這裡在 Settings › Rules › Rulesets 改那條 ruleset 的 Required status checks。

## 本機建置

```bash
cd apps/expense_tracker
flutter build apk --release --flavor sideload -PallowDebugSignedRelease=true \
  --target-platform android-arm64 \
  --split-debug-info=build/symbols   # 和 CI 相同；或 flutter run --release
```

`--target-platform` 不加也能建置，只是多編譯兩種架構的程式碼，release 仍只打包 arm64。

Kotlin 的單元測試：先建置一次（Flutter 才寫出 `gradlew`），再在 `apps/expense_tracker/android` 下跑 `./gradlew :app:testSideloadDebugUnitTest :app:testPlayDebugUnitTest`，與 CI 的 `build` 相同。
