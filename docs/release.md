# 發版與維運

> 給維護者：版號怎麼升、一版怎麼發出去、安裝檔怎麼簽章、金鑰怎麼備份與更換、Google 那邊的設定與規定、main 的分支保護。開發環境與 CI 見 [development.md](development.md)。

## 發布一版

要發布時，同一個 PR 做完下面幾項再合併。沒升版號的 PR 合併後不發布，等下一個升版的 PR 一起發。

1. **版號**：改 `apps/expense_tracker/pubspec.yaml`，升哪一碼見下方。
2. **更新說明**：`apps/expense_tracker/whats_new.txt` 寫給使用者看的三行以內，會出現在 App 的更新浮窗；沒改就會顯示上一版的。
3. **[CHANGELOG](CHANGELOG.md)**：把「未發布」段改成這一版的標題（版號與一句話），上面留一個空的「未發布」。
4. **帳本樣本**（升次版號時）：在 `apps/expense_tracker` 跑 `MAKE_FIXTURES=1 flutter test test/scenarios/ledger/persistence/old_books_test.dart`，把這一版寫出的帳本與備份放進版控，之後不再改。少了它 `old_books_test` 會失敗。
5. **套件**：照[套件升級](development.md#套件升級)做一次。
6. **README 的截圖**：這一版改到截圖裡的頁面時重產 `docs/images` 的六張圖。在 `apps/expense_tracker` 跑 `SHOTS_ONLY=<頁名,…> flutter test tool/screenshots`，再照 `tool/screenshots/frame_readme.py` 開頭寫的頁面與顏色框起來。

合併前看一眼 `Android versions` 過了沒有：它在 Android 7 與 16 上打開 App、從上一版更新過來看帳本還在（`.github/scripts/update-check.sh`），再跑 Android 測試；改版號的 PR 都會跑。發布**不等**它，也不是必過的檢查，因為模擬器偶爾開不起來；沒過就先看是 App 的問題還是模擬器的。

合併到 main、驗證通過後，CI 自動建置、簽章、發布，手機在 App 內就能更新。

### 版號

版號寫成 `主.次.修`，只在要發布時升：一次發布可以包含好幾個 PR，照最高的那碼升一次，後面的碼歸零。只升不降，否則驗證失敗。

| 哪一碼 | 什麼時候升 |
| --- | --- |
| 主版號 | 舊版 App 讀不了新版寫出的資料，或有人從此不能更新：帳本、備份或加密的格式改版，最低 Android 版本提高，拿掉使用者在用的功能。1.0.0 之前固定是 0，改升次版號並在 CHANGELOG 寫明 |
| 次版號 | 使用者看得到新的或不一樣的東西：新功能、新畫面或設定、算法或預設值改變、新增權限 |
| 修訂號 | 使用者看不到刻意的改變：修錯誤、效能、整理程式、更新套件 |

拿不準升哪一碼時取較高的；拿不準要不要發布時先不升，等下一批。

### 什麼時候定 1.0.0

從 2027-01-01 起，連續三輪沒有嚴重問題就發 1.0.0。一輪是正常記帳七天，加上照[手機實測清單](phone-checklist.md)走一次。

- **嚴重問題**：數字算錯、資料不見、閃退、打不開帳本。修好後從第一輪重算。
- **中間照常更新**：新功能、小修改照做，天數照算，不重算。
- **至少跨過一次月底**，走到月結、固定收支與卡費。
- **備份還原一次**到測試版，數字和正式版一樣。

### 手機上才看得到的

模擬器與測試蓋不到的，有手機時順手確認，不是發版門檻：

- 指紋或臉部的確認視窗；自動上鎖的五種時間。
- Android 12 以下，多工畫面看不到帳本內容。
- 桌面小工具過了午夜會換日，按鈕好按；Android 13 以上的主題圖示。
- 掃發票時沒有送出使用統計（沒有連到 `firebaselogging*.googleapis.com`）。
- 雲端硬碟備份與從 Gmail 帶入用兩個不同的 Google 帳號。

手機接上電腦時（USB 偵錯），在 `apps/expense_tracker/android` 跑 `./gradlew :app:connectedSideloadDebugAndroidTest`，就是模擬器的同一套 Android 測試。

**手機上有正式版的帳本時**：debug 與 profile 建置的套件名結尾是 `.dev`，和正式版並存，測試只動得到它。release 建置的套件名和正式版相同，不要對那支手機跑 `flutter run --release` 或 `flutter install`：簽章不同裝不上時，Flutter 會先移除舊的 App，帳本跟著不見。正式版只用 `adb install -r <簽章過的 APK>` 更新。

## 發布流程

每次 main 有變更，`V2 integration validation` 全部通過後，`Android APK`（`.github/workflows/android.yml`）建置同一個 commit。PR 與手動執行只檢查能否建置。

| 工作 | 做什麼 |
| --- | --- |
| `build` | 只有讀取權限，看不到簽章 Secrets。建置側載版 APK，沒有正式簽章；檢查 16 KB 分頁對齊；在模擬器上安裝、打開、切到背景再打開（`.github/scripts/launch-check.sh`），閃退就不發布 |
| `play` | 建置給 Google Play 的 App Bundle，不上傳到任何地方；確認它沒有 `REQUEST_INSTALL_PACKAGES` 與 `SYSTEM_ALERT_WINDOW`、沒有自我更新的程式碼 |
| `sign` | 只在驗證過的 main 執行，不取出程式碼，[不等人核准](#簽章前的核准)。用 `apksigner` 換上正式簽章、確認不是 debug 金鑰、附上建置來源證明，寫出 `update.json`；缺 Secrets 就失敗，不會發出無法覆蓋安裝的版本 |
| `publish` | 唯一能寫 release 的工作，只取出 `.github/scripts` 的發布腳本，不建置 |

main 的建置依序排隊，`publish` 不會被後來的執行中途打斷，所以發布順序和 commit 順序一致。版號檢查、標最新版與清理舊 release 的腳本由 `release_workflow_test` 用假的 `gh` 實際執行。

### release 與標籤

- 每個版號一個 release `v<版號>`：`ExpenseTracker-<版號>.apk`、`update.json` 與測試帳本 `test-ledger.etbk`。說明列出 `whats_new.txt` 的每一行與 APK 的 SHA-256。
- 先建成草稿，三個檔案都上傳後才公開並標成最新版，所以沒有人會看到缺安裝檔的 release。
- 同一個版號只發布一次：重跑時已經公開而且有 APK 的就不動；上次失敗留下的草稿會標好、公開。
- GitHub 上保留最近 30 天發布的每一版，而且至少 5 版（`publish` 最後一步的 `KEEP_DAYS` 與 `KEEP`），其餘的刪掉。不只照數量算，因為一天可能發好幾版，前一天手機上的那一版也要退得回去。標籤都保留，工作流程不移動也不刪；要連手動的也擋住，見[保護標籤與 release](#保護標籤與-release)。
- 每次建置把 APK 大小寫進工作流程的摘要（約 31 MB），除錯符號與 R8 的 `mapping.txt` 另存成 artifact `symbols-<commit>`，保留 90 天。

### 版本號（versionCode）

- 版本號是 `BUILD_BASE`（`android.yml` 開頭）加上工作流程的執行次數。工作流程改名、重建或搬家時執行次數會從 1 重算，所以加上基數。
- `build` 的第一步讀最新 release 與其他留著的 release 的 `update.json`，新的版本號不大於其中最大的，main 的建置就失敗；遇到時把 `BUILD_BASE` 再加 10000。取最大值，是因為手機可能裝了留著的任何一版。
- 都讀不到版本號時也失敗：替最新的 release 補上 `update.json`，再重跑。手動建立的 release 不要附 APK，除非也附上寫了版本號的 `update.json`：否則裝了它的手機可能拒絕之後的新版。
- 版本名稱、版本號與 commit 以 `APP_VERSION`、`APP_BUILD`、`APP_COMMIT` 傳進 App，顯示在「設定 › 關於」。

### 退回舊版

Android 不讓版本號較低的 APK 蓋過較新的。要退回時：先在 App 內備份到雲端硬碟或資料夾，解除安裝（會刪掉手機上的帳本），從 GitHub Releases 裝舊版，再從歡迎頁「還原備份」。新版寫出的備份，舊版不一定讀得懂；舊版自己留下的備份才確定能還原。

## 正式簽章

Android 只在簽章相同時讓新版蓋過舊版。金鑰放在 GitHub 的四個 Secrets，**不可刪除**：少了它，手機上的 App 就再也無法更新。

| 名稱 | 內容 |
| --- | --- |
| `ANDROID_PREVIEW_KEYSTORE_BASE64` | keystore 檔的 base64（`base64 -w0`） |
| `ANDROID_PREVIEW_STORE_PASSWORD` | keystore 密碼 |
| `ANDROID_PREVIEW_KEY_ALIAS` | 金鑰別名 |
| `ANDROID_PREVIEW_KEY_PASSWORD` | 金鑰密碼 |

- 只有 `sign` 用得到它們，簽完就刪掉寫出的檔案；建置過程裡的 Gradle 外掛與套件程式碰不到。
- `sign` 在 GitHub Environment `release-signing` 執行，只有寫明它的工作拿得到這四個 Secrets。
- 要在本機簽章時，建立 `apps/expense_tracker/android/key.properties`（已在 `.gitignore`），寫 `storeFile`、`storePassword`、`keyAlias`、`keyPassword`。沒有它時 release 建置會失敗並說明原因；只想試裝就加 `-PallowDebugSignedRelease=true`，用 debug 金鑰簽，不能覆蓋正式版。

### 簽章前的核准

**現在不等人按核准**：main 驗證通過後，`sign` 接著 `build` 直接簽章，`publish` 就發布。擋在前面的是[分支保護](#分支保護)與自動檢查。

要多一道人工確認，或只讓 main 簽得了章，都在 Settings › Environments › `release-signing` 設定。版本庫看不到這些設定，也沒有檢查會提醒，想知道現在怎樣就打開那一頁看：

1. **Deployment branches and tags** 選 Selected branches and tags，只加 `main`。別的分支上的工作流程就拿不到金鑰；平常的發布都從 main 執行，不受影響。建議設。
2. **Required reviewers** 勾選並加上自己，「Prevent self-review」不要勾，否則自己合併的自己不能核准。設了以後每一版都停在 `sign` 等你到 Actions 按 Approve，30 天沒按就算失敗，可以重跑。要不要設看你想不想每次多按一下。
3. Settings › Secrets and variables › Actions 的 **Repository secrets** 裡不要有 `ANDROID_PREVIEW_*`：放在那裡的每個工作流程都讀得到，上面兩項就管不到。

### 離線備份

Secrets 只能寫入、不能讀出，所以備份要由工作流程加密後交出來。repo 是公開的，產出的檔案別人也下載得到，**一定要先用只有擁有者解得開的憑證加密**。keystore 的密碼與別名要一起備份：少了密碼，keystore 打不開。

1. 在自己的電腦做一組只用來收備份的金鑰，會問一個密碼；`backup-key.pem` 不放進任何雲端或工作流程。Windows 在 PowerShell 用 Git 附的 `& "C:\Program Files\Git\usr\bin\openssl.exe"` 代替 `openssl`；不要在 Git Bash 做，`/CN=` 會被當成路徑改掉。

   ```bash
   openssl req -x509 -newkey rsa:4096 -days 36500 -subj "/CN=backup" \
     -keyout backup-key.pem -out backup-cert.pem
   ```

2. 用一個在 main 上手動執行、`environment: release-signing` 的一次性工作流程，把 keystore 與寫著別名、密碼的 `passwords.txt` 包成 tar，用 `backup-cert.pem` 加密（`openssl cms -encrypt -aes-256-cbc -binary -outform DER`），存成保留 1 天的 artifact。加密前先核對 keystore 的憑證就是已發布 APK 的那一張。做完把工作流程與 artifact 刪掉，四個 Secrets 不動。
3. 下載後在同一台電腦解開。用 `passwords.txt` 的密碼打得開，而且憑證的 SHA-256 與發布的 APK 相同（`apksigner verify --print-certs`），才算備份好：

   ```bash
   openssl cms -decrypt -binary -inform DER -in release-key.enc -inkey backup-key.pem -out backup.tar
   tar -xf backup.tar
   keytool -list -v -keystore release.jks
   ```

4. 核對完把解開的檔案刪掉，只留 `release-key.enc`、`backup-key.pem` 與 `backup-cert.pem`。

**分開放，至少兩份。** 都在同一台電腦上時，那台壞了、丟了或中了勒索軟體，備份跟著沒有；GitHub 的 Secrets 又讀不出來，就再也發不出能更新的版本。

| 東西 | 放在哪裡 |
| --- | --- |
| `release-key.enc`、`backup-cert.pem` | 電腦一份、雲端硬碟一份。沒有 `backup-key.pem` 打不開，放雲端沒關係 |
| `backup-key.pem` | 平常不插著的隨身碟，兩支，放在不同的地方；不放雲端，不和 `release-key.enc` 放同一支 |
| `backup-key.pem` 的密碼 | 密碼管理程式，或寫在紙上，不和隨身碟放一起 |

**每年試一次**：每年 1 月，與換電腦、換隨身碟之後，照第 3 步用隨身碟上的那份解開一次，核對憑證的 SHA-256 再刪掉。打不開的那份趁另一份還在時重做；兩份都打不開，而 Secrets 還在，就從第 1 步重做。

### 換金鑰

金鑰外洩或要換新時，用 APK 簽章 v3 的「交接」：舊金鑰簽名證明新金鑰是自己人，手機照樣覆蓋更新、資料保留。

- **先決條件**：手機上的 App 是 0.26.0 以後的版本（`UpdateGate.kt` 認得交接）；更早的會在 App 內拒絕新金鑰，只能自己下載 APK 安裝。
- **舊金鑰仍要留著**：Android 13 以上看新金鑰，12 以下仍看舊金鑰，每次簽章兩把都要用。

```bash
apksigner rotate --out lineage --old-signer --ks old.jks --new-signer --ks new.jks
apksigner sign --ks old.jks --next-signer --ks new.jks --lineage lineage app.apk
apksigner verify --verbose --print-certs app.apk   # 13 以上是新憑證，12 以下是舊憑證
```

之後要跟著改：`sign` 多一組新金鑰的 Secrets 與 `lineage`、Google Cloud 的 Android 用戶端加上新的 SHA-1、開發者驗證登記新的 SHA-256。

## Google 的開發者驗證

Google 在通過認證、Android 8 以上的手機上，只讓「開發者已登記」的 App 直接安裝與更新，不從 Google Play 下載的也算（[說明](https://developer.android.com/developer-verification)、[常見問題](https://developer.android.com/developer-verification/guides/faq)）。已經裝好的 App 照常能用，但沒登記就不能直接更新。

| 什麼時候 | 哪裡 |
| --- | --- |
| 2026 年 9 月 30 日起 | 巴西、印尼、新加坡、泰國，從參與的商店安裝 |
| 2027 年 1 月起 | 全球，先從 Google Play、三星、小米、OPPO、vivo、榮耀與傳音的商店開始 |
| 2027 年 3 月 1 日（Google 的目標日） | 全球，其他所有安裝來源，這個 App 從 GitHub 安裝也算（[時程](https://developer.android.com/developer-verification/guides/distributor-resources)） |

Google 沒有另外公布台灣的日期，以全球的時程準備。

**現在沒有登記。** 沒登記時手機上會怎樣：App 更新失敗，Android 16.1 起說「還沒向 Google 登記」，更早的版本只說得出「手機的防護功能擋下了更新」；帳本不受影響。要繼續更新，在手機的開發人員選項打開進階安裝流程（要重新開機、確認身分，並等一天），或從電腦用 `adb install -r` 安裝。

### 登記的步驟

只有持有正式金鑰的人做得到，要趕在 2027 年 3 月 1 日之前做完。審查要多久 Google 沒有保證，越早開始越好。

1. 準備：政府核發的身分證件、地址證明、收得到驗證碼的私人電子郵件與電話（Google 用來聯絡，不公開），以及 25 美元的刷卡費用。
2. 到 [Android Developer Console](https://developer.android.com/developer-verification/guides/android-developer-console) 開**完整散布**的帳號，照畫面驗證身分、電子郵件與電話，付一次性的 25 美元。
3. 在 Packages 頁登記套件名 `io.github.swz0103.expensetracker`。
4. 加上正式簽章憑證的 SHA-256：`apksigner verify --print-certs` 對已發布的 APK 印出來的那一個。
5. 證明金鑰是自己的：把畫面上給的那段文字存成 APK 裡的 `assets/adi-registration.properties`，用正式金鑰簽好，上傳到同一頁。
6. 等狀態變成 Registered（Google 會寄信），再用一支沒有接電腦的手機，從 App 內更新一次確認。

- 免費的[有限散布](https://developer.android.com/developer-verification/guides/limited-distribution)不能用：它只收從來沒在 Android 上出現過的套件名，而這個 App 早就發布過。
- 同一個套件名用不同金鑰簽過時，安裝數過半的金鑰優先；沒有過半的，由安裝數 50 以上的登記；都不到 50 時，先登記的人拿到。這也是早點登記的理由。
- 第 5 步的 APK 只上傳給 Google，不要發布到 GitHub Releases。
- 之後[換金鑰](#換金鑰)時，新金鑰的 SHA-256 也要用同樣的步驟加進去，加好再發布用新金鑰簽的版本。

## Google Cloud 的設定

雲端硬碟備份與從 Gmail 帶入用**同一個** Google Cloud 專案，不要另開：`drive.file` 只看得到同一個專案存的檔。不需要 Firebase、`google-services.json` 或伺服器用戶端 ID。

1. 在 [Google Cloud Console](https://console.cloud.google.com/) 建專案，啟用 **Google Drive API** 與 **Gmail API**。剛啟用要等幾分鐘；沒啟用時 App 會寫「Google 專案還沒開啟 Gmail API」。
2. Google Auth Platform：填品牌（App 名稱、聯絡信箱），目標對象選「外部」，發布狀態要是「實際運作中」。停在「測試」時每 7 天要重新同意一次。
3. 用戶端：類型 Android，套件名稱 `io.github.swz0103.expensetracker`，SHA-1 用正式簽章的（`keytool -list -v -keystore <jks> -alias <alias>`）。換簽章要再加一個用戶端。

`drive.file` 是非敏感權限，不需審查。`gmail.readonly` 是受限範圍，只給自己用就不送審：第一次同意時 Google 會說這個應用程式未經驗證，按「進階」，再按「前往」開頭的那一行繼續；下一頁有「查看電子郵件」的勾選框時要勾起來。同一個專案最多 100 個人能這樣同意。

## 分支保護

main 只能經由通過檢查的 PR 改變，正式簽章的 APK 才只會從驗證過的程式建出來。設定在 GitHub 的 Settings › Rules › Rulesets，不在版本庫裡；下面改了，就到那裡照改。

| 欄位 | 設定 |
| --- | --- |
| Enforcement status | Active |
| Bypass list | Repository admin，模式 **For pull requests only** |
| Target branches | Include default branch |
| 要勾的規則 | Restrict deletions、Block force pushes、Require a pull request before merging（Required approvals 設 0，子選項不勾）、Require status checks to pass |
| 必過的檢查 | `dart`、`flutter-host`、`build`、`links`、`baseline-protection` |
| 不要勾 | Require branches to be up to date、Restrict creations／updates、Require linear history、Require signed commits、Require deployments、code scanning 與 Copilot 審查 |

- `flutter-host` 代表同時跑的 `flutter-modules` 與 App 的四個工作（`flutter-app`、分三份的 `flutter-app-tests`、把三份覆蓋率合起來判斷的 `flutter-app-coverage`、計時與記憶體的 `flutter-app-gates`），每一個都過它才過；失敗、取消或沒跑到都不算過。`build` 有 App 與網頁預覽兩個，有跑的都要過。手動啟動的檢查不算數。
- 必過的檢查每個 PR 都跑，只改文件的也是：等不到的檢查會讓 PR 一直不能合併，而且有的測試會讀文件（README 的連線說明、發版步驟）。所以平常不需要「略過規則」，要用它就是出了問題。
- `osv` 與 `locks` 只在改到鎖檔時才跑，所以不列為必要；它們是紅燈時一樣不要合併。

### 保護標籤與 release

標籤說明一個 APK 是哪一份程式碼建的，要固定不動才有意義。上面的規則只管 main，標籤與 release 各有自己的設定，**都還沒有設**，所以現在有寫入權限的人仍改得動。建議兩個都設：

1. **標籤**：Settings › Rules › Rulesets › New ruleset › New tag ruleset。Enforcement 選 Active，Bypass list 留空，Target tags 用 Include by pattern 加 `v*`，勾 Restrict updates、Restrict deletions、Block force pushes。**不要勾 Restrict creations**：`publish` 每一版都要打新標籤。
2. **release**：Settings › General 的 Releases 一節勾 Enable release immutability。之後公開的 release 不能再換檔案，標籤也跟著鎖住；說明文字仍可改。只管之後的 release，已經公開的不變。

兩個都不影響發布：`publish` 先建草稿、檔案放齊才公開，清掉舊 release 時也不動標籤。設了第二項以後，公開的 release 漏放檔案就補不上，要發下一個版號。

## 出事時

先做到「不要更糟」，再修。停止發布最快的方法：GitHub 的 Actions › Android APK › 右上的選單 › Disable workflow。修好再打開；中間合併的 commit 不會補發，要有下一次合併才發布。

| 情況 | 先做什麼 | 再做什麼 |
| --- | --- | --- |
| 新版閃退、數字算錯 | [讓前一版變回最新](#讓前一版變回最新) | 寫一個會重現的測試、修好，發**更高**的版號。不改已發布的檔案，不重用版號 |
| 帳本打不開 | **不要解除安裝、不要清除資料** | 從「還原備份」用最近的一份還原；連 App 都打不開時，在電腦上用 `tooling/backup_reader/read_backup.py` 讀出備份 |
| 備份說有損壞 | 按「還原其餘的」，或換前一份 | [備份檔的格式](architecture/backup-format.md#壞掉時)說明每一種壞法少了什麼 |
| 簽章金鑰外洩 | 停止發布 | [換金鑰](#換金鑰)，用新金鑰發一版，並在 release 說明寫清楚 |
| 四個 Secrets 不見了 | 停止發布 | 從[離線備份](#離線備份)解開，重新填進 `release-signing`。備份也沒有時，只能換一把不相干的金鑰：每個人都要先備份、解除安裝、裝新的、再還原 |
| release、標籤或 main 被別人動過 | 停止發布；換掉 GitHub 的密碼，撤銷所有權杖與登入 | 用 `gh attestation verify` 核對每個 APK（[SECURITY.md](../SECURITY.md#驗證下載的-apk)），對不上的刪掉；金鑰可能被用過就當作外洩 |
| 收盤價、匯率或中獎號碼抓不到 | 不急：App 用上次的數字並標日期，也可以手動輸入 | 看[來源](architecture/storage.md#外部資料)改了什麼，改 `infrastructure/market` 的讀法 |
| 雲端硬碟或 Gmail 說沒有授權 | 改用手機資料夾備份 | 看 [Google Cloud 的設定](#google-cloud-的設定)：發布狀態、API 有沒有啟用、SHA-1 對不對 |
| 有人回報安全漏洞 | 照 [SECURITY.md](../SECURITY.md) 回覆，不在公開的地方討論 | 在 GitHub 的 Security advisory 草稿裡修好、發新版，再公開 |

### 讓前一版變回最新

App 只看 GitHub 標成 Latest 的那個 release，所以還沒更新的手機不會再看到壞的那一版：

1. 打開前一版的 release › Edit，勾「Set as the latest release」，儲存。
2. 壞的那一版留著不刪：已經裝了它的手機還在用，下一版的版本號也要和它比。
3. 已經更新的手機不會自己退回，要等修好的那一版；真的不能用時照[退回舊版](#退回舊版)做。

### 接手時要有什麼

程式與流程都在版本庫裡，下面這些不在：

| 東西 | 在哪裡 | 少了會怎樣 |
| --- | --- | --- |
| 版本庫的管理權限 | GitHub | 改不了[分支保護](#分支保護)、Environment 與 Secrets |
| 正式簽章的金鑰與密碼 | `release-signing` 的四個 Secrets，與[離線備份](#離線備份) | 手機上的 App 再也不能更新 |
| Google Cloud 專案的擁有者權限 | Google Cloud Console | 雲端硬碟備份與從 Gmail 帶入修不了；另開專案看不到以前的備份 |

第一天照[開發](development.md)把測試跑過一次，再讀[架構](architecture.md)、[安全模型](architecture/security-model.md)與這一頁。

## 上架 Google Play 前

現在只發布側載版。下面是上架時要做的事；已預留的設定都**預設關閉**，不影響側載版。

1. **套件名**：Play 用 Google 的金鑰簽章，和側載版不同；套件名相同時互相無法覆蓋，使用者只能先解除安裝，帳本會一起刪掉。
   - `build.gradle.kts` 的 `play` 版加上 `-PplayApplicationIdSuffix=.play` 就有自己的套件名，兩版並存，使用者用備份檔搬過去。`android.yml` 的 `play` 工作要跟著加，檢查改成新套件名。
   - 長按圖示的捷徑（`shortcuts.xml`）已跟著套件名走。Google Cloud 要另建一個 Android 用戶端，填新套件名與 Play Console「應用程式簽署」頁的 SHA-1。
2. **簽章**：上傳金鑰和側載版的正式金鑰分開，不重用 `ANDROID_PREVIEW_*`。新增 Environment `play-signing`，放 `ANDROID_PLAY_UPLOAD_KEYSTORE_BASE64`、`ANDROID_PLAY_UPLOAD_STORE_PASSWORD`、`ANDROID_PLAY_UPLOAD_KEY_ALIAS`、`ANDROID_PLAY_UPLOAD_KEY_PASSWORD`，由一個不取出程式碼的工作用 `jarsigner` 簽 `.aab` 再上傳。
3. **精準鬧鐘**（`SCHEDULE_EXACT_ALARM`，「準時提醒」用）：Play 只讓鬧鐘或行事曆類 App 預設使用。
   - 申報：在「應用程式內容 › 敏感權限」寫「使用者自己開啟的卡費與定期扣款到期提醒，需在指定的分鐘響」。
   - 或不宣告：在 `src/play/AndroidManifest.xml` 拿掉它，並在 Play 版隱藏「準時提醒」；沒有它時 `Reminders.kt` 已改用不精準的鬧鐘。
4. **自動帶入**：
   - 通知存取權：兩個版本都宣告了。Play 要求在要求權限前，App 內先說明讀什麼、做什麼用；「讀刷卡通知」的面板已經這樣寫，上架時照當時的規定再核對一次。
   - Gmail 唯讀：Play 版沒有這個功能。要開放給大家，得先通過 Google 驗證，通常還要第三方安全評估，並遵守「有限使用」規定。
5. **隱私權政策網址**：`https://github.com/swz0103/ExpenseTracker-V2/blob/main/docs/privacy.md`，Play Console 與 OAuth 同意畫面都填這個；App 內連的也是它。
6. **資料安全表單**：照下面填。

### 資料安全表單

依據是[隱私權政策的連線表](privacy.md#哪些功能會連網送出什麼)與程式實際的連線。Google 的定義：資料離開手機就算「收集」，交給開發者以外的第三方就算「分享」；使用者自己發動、預期會送出的，以及只有使用者解得開的加密資料，不必申報。送出前以 Google 當時的說明再核對一次。

- 是否收集或分享必須申報的使用者資料：**是**，下面兩項。
- 所有資料在傳輸時都加密：**是**，每個連線都拒絕非 HTTPS。
- 是否提供要求刪除資料的方式：**否**，開發者沒有伺服器，收不到也存不了任何資料。
- 沒有經過獨立的安全審查；App 不針對兒童。

| Play 的資料類型 | 是什麼 | 收集 | 分享 | 必要或選用 | 理由 |
| --- | --- | --- | --- | --- | --- |
| 財務資訊 › 其他財務資訊 | 持股的股票代號 | 是 | 是（證交所、櫃買中心） | 選用 | 走勢圖是使用者自己打開的，但清單還沒有當天的收盤價時，App 會自動送出那幾檔的代號去查，所以保守申報為分享 |
| 裝置或其他 ID | 雲端硬碟備份檔屬性裡的帳本識別碼與歷史代碼 | 是 | 否 | 選用 | App 產生的隨機值，存在使用者自己的雲端硬碟，用來分辨備份屬於哪本帳本 |

用途都是「App 功能」。不申報的與理由：

- **雲端硬碟與 Android 系統備份的內容**：送出前已加密，只有使用者解得開。
- **日曆事件**：App 只寫進手機上的日曆，同步到 Google 是 Android 做的。
- **掃發票的畫面**：在手機上的 Google Play 服務裡辨識。
- **Google 帳戶的地址、診斷紀錄、刷卡通知**：只留在手機上。
- **檢查新版、匯率、中獎號碼、休市日**：只下載；看某個幣別的走勢會送出那個幣別，是使用者自己打開的。
- **IP 位址**：對方看得到，但 App 與開發者都不取得或保存。
