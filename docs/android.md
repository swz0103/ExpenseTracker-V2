# Android

> Android 那一側怎麼做：建置版本、權限、App 內更新、函式庫與授權、收件匣、通知、桌面小工具、解鎖與上鎖、日曆。發版與簽章見 [release.md](release.md)，備份見[備份與還原](architecture/backup.md)。

Kotlin 在 `apps/expense_tracker/android/app/src/main/kotlin/io/github/swz0103/expensetracker/`，每塊能力一個 `ChannelHandler`。帳本放在 App 的私有資料夾（`Context.filesDir`），其他 App 讀不到。

## 建置版本

| 版本 | 是什麼 |
| --- | --- |
| `sideload` | 發布在 GitHub Releases 的版本（`pubspec.yaml` 的 `default-flavor`），有 App 內更新與從 Gmail 帶入 |
| `play` | 預留給 Google Play，還沒上架。Play 不允許 App 用別的方式更新自己，所以沒有 `REQUEST_INSTALL_PACKAGES` 與 `SYSTEM_ALERT_WINDOW`、沒有更新的程式碼（`src/play` 只有空的 `SelfUpdate`），也不連網檢查更新 |

- 套件名是 `io.github.swz0103.expensetracker`，發布後就固定了。兩個版本的 debug 與 profile 建置多一個 `.dev`，名稱是「Extra（測試）」，和正式版並存。
- Dart 端只在 `lib/src/core/platform/distribution.dart` 的 `canSelfUpdate` 判斷是哪個版本。
- `compileSdk`（36.1）、`targetSdk`（36）與 `minSdk`（24）寫在 `build.gradle.kts`，不跟著 Flutter 的預設浮動。
- release 只收 arm64；debug 與 profile 不限，模擬器才能跑 x86_64。
- release 經 R8 縮減。WorkManager 啟動時以名稱找 `WorkDatabase_Impl`，`android/app/proguard-rules.pro` 保留它與各 worker 的建構子，少了它 App 一打開就停止運作。例外的類別也保留名稱：背景工作失敗時，錯誤紀錄只寫它的類別名。

## 權限

| 權限 | 為什麼 |
| --- | --- |
| `INTERNET` | 收盤價、匯率、中獎號碼、檢查新版；使用者開了才連 Google（連到哪些網站見[隱私權政策](privacy.md)） |
| `ACCESS_NETWORK_STATE` | 判斷是否連上 Wi-Fi：雲端硬碟的收據照片只在 Wi-Fi 上傳 |
| `USE_BIOMETRIC` | 指紋或臉部解鎖 |
| `POST_NOTIFICATIONS` | 提醒（Android 13 以上第一次開提醒時詢問） |
| `SCHEDULE_EXACT_ALARM` | 只在打開「準時提醒」時使用，要使用者在系統設定允許，沒允許時退回一般鬧鐘。不申請 `USE_EXACT_ALARM`：Play 只給鬧鐘、行事曆類 App |
| `RECEIVE_BOOT_COMPLETED` | 重開機後重新排定提醒；App 更新、改時間與改時區時也重排（`RestartReceiver`） |
| `READ_CALENDAR`、`WRITE_CALENDAR` | 把到期提醒寫進使用者選的日曆；連結日曆時才詢問 |
| `VIBRATE` | 按鈕的輕震，用手機自己的點擊效果（`HapticsHandler.kt`）；手機關掉觸控震動時一起停 |
| 通知存取權（`BIND_NOTIFICATION_LISTENER_SERVICE`） | 讀刷卡通知；要使用者到系統設定自己開，App 只能帶過去。Android 13 起側載的 App 要先在 App 資訊選「允許受限制的設定」 |
| `REQUEST_INSTALL_PACKAGES` | App 內更新，只有側載版 |
| `SYSTEM_ALERT_WINDOW`（顯示在其他應用程式上層） | 只有側載版，只用在「更新後自動打開」：Android 10 起有這項權限的 App 才能自己回到畫面上。預設關，使用者打開開關時才帶到系統設定允許。Android 15 起側載的 App 要先在 App 資訊選「允許受限制的設定」。App 不在別的 App 上面顯示任何東西，由 `play_reservation_test.dart` 檢查 |

## App 內更新

1. App（`lib/src/features/settings/model/app_update.dart`）與背景的 `UpdateWorker.kt` 讀 GitHub 上最新 release 的 `update.json`：版本號 `build`、版號、commit、`sha256`、`size`，與更新浮窗要列的 `notes`（`whats_new.txt` 的每一行）。
   背景每天看一次，有新版就通知一次；在 App 裡略過的那一版、按了「晚一點再說」的當天都不通知，通知關著時也不算通知過。
2. 下載那個版號的 APK 到快取 `updates/`，啟動時清掉。
3. `UpdateGate.kt` 核對：大小不超過 150 MiB、SHA-256、套件名是本 App、版本號嚴格大於已安裝的、簽章與正在執行的 App 相同（或是由那把金鑰[交接](release.md#換金鑰)出來的）。任何一項不符就刪掉檔案。
4. 通過才交給系統安裝程式；Android 8 以上第一次要允許「安裝不明應用程式」。每次更新都請使用者按一次「安裝」，這是 App 的選擇：Android 12 起，裝了自己的 App 更新自己時可以申請不再詢問，這裡不申請。
   使用者按了安裝以後，系統畫面會先消失，App 要過幾秒才被換掉；這段時間浮窗顯示「安裝中」，直到 App 被關閉，或 `InstallSession.kt` 回報結果。
   沒有裝上的話檔案還留著，浮窗只剩「安裝」和「晚一點再說」，不再問要不要略過，按「安裝」也不用重新下載。
5. 沒有裝上時說得出原因：還沒向 Google 登記、查不到開發者、被手機的防護擋下、空間不足（`InstallSession.kt`）。
   前兩種只有 Android 16.1 起才分得出來，更早的版本一律說被手機的防護擋下。Android 把這種擋下和使用者按取消回報成同一個代碼，靠它附的那句英文（`INSTALL_FAILED_VERIFICATION_` 開頭）分辨。
6. 裝好之後（`AfterUpdate.kt`）：更新會關掉執行中的 App，Android 不會自己再打開它。
   Android 9 以下由新版自己打開；Android 10 起 App 不能從背景跳到畫面上，改發一則通知，點了就打開，除非開了「更新後自動打開」也給了權限。手機鎖著或通話中也只發通知，沒有通知權限就什麼都不做。安裝中的那行字照同一個規則說接下來會怎樣。
   只處理 App 自己裝的更新，從電腦（adb）或檔案管理員裝的不動。有些廠牌會另外擋住自己打開的 App，所以 6 秒內沒有真的出現在畫面上，一樣發通知；App 一出現，通知就收掉。
7. 開關「更新後自動打開」在「關於」，Android 10 起預設關，Android 9 以下不用權限、預設開。開關顯示為開，要使用者開了、系統也允許才算，每次回到 App 都再問一次系統。關掉後立刻不再自動打開；權限只能在系統設定收回，卡片下面有按鈕帶過去。選擇存在手機自己的設定，經 `background.json` 交給 Kotlin，不進帳本也不進備份。

## 函式庫與授權

**版本鎖在 lockfile**：`android/app/gradle.lockfile` 與 buildscript 的 lockfile，由 `gradle-locks.yml` 產生。

- 改到 Android 建置、App 的 `pubspec.lock` 或工作流程的 PR 會自動重產，和已提交的不同就失敗；下載 artifact `gradle-lockfiles`，解壓到 `apps/expense_tracker/android` 再提交。
- Flutter 引擎本身不鎖，但它帶進來的函式庫（`androidx.window` 等）有鎖，所以升級 Flutter 時要一起更新。各工作流程的 `flutter-version` 必須相同，由 `flutter_pin_test` 檢查。

**「開源授權」頁**（`lib/src/app/bundled_licenses.dart`）：

- Flutter 自動列出 Dart 套件的授權；SQLCipher、OpenSSL、SQLite、字型與 Android 函式庫的授權全文在 `assets/licenses/`。新加的函式庫沒有對應的授權，`bundled_licenses_test` 就失敗。
- Google 函式庫內含的開源元件由 `tool/google_notices.py` 讀出，每個函式庫的 NOTICE 檔（Apache-2.0 第 4(d) 條）由 `tool/notice_files.py` 讀出。lockfile 一變，測試會要求重跑；`gradle-locks.yml` 也會一起產生，放在 artifact `license-notices`。
- 兩支腳本先讀 Gradle 快取，沒有的才連網；失敗時寫明原因再以 1 結束。

## 收件匣

通知與小工具上的按鈕在帳本鎖著時也能按：內容用 `filesDir/inbox.pub` 的公鑰加密，寫進 `filesDir/inbox/`，下次打開帳本時才讀出入帳（`AlertButtons.kt`、`InboxWriter.kt`）。

- 「全部入帳」每一筆各寫一項；「記 早餐店 65」寫一項「照那一筆再記一次」。按過之後，通知安靜地換成「記好了」和「復原」；App 已經讀走了，就換 App 裡的「復原」。
- 檔名由那則通知決定，紀錄的 id 由檔名決定：同一則按兩次、或 App 讀到一半被關掉再讀一次，都只記一筆。
- 收到按鈕的 receiver 都不對外開放，別的 App 按不到。
- 加密用 Tink 的 X25519 與 HKDF，加上系統的 AES-GCM；`InboxWriterTest.kt` 驗證與 Dart 端相同的範例。

**刷卡通知**也走同一個收件匣（`CardNotices.kt`）：

- 只看 `APPS` 列的銀行 App，而且通知要有那家的標記（國泰是「【刷卡通知】」）；從標記開始留，最多 500 字。其他通知不寫任何東西。
- 檔名由手機給那則通知的 key 與內容算出，同一則再跳一次或重讀都落在同一個檔。服務重連時會把還掛著的通知再看一遍，補上漏掉的。
- 開帳時由 `app/inbox_notices.dart` 分出來，進「通知匣」。

## 通知

什麼時候發什麼由 App 決定（`reminder_rules.dart`）：早上 8:00 一則彙整、預算跨過門檻時一則、晚上在使用者選的時間一則。手機（`Reminders.kt`）只負責準時發、補發和收回。

- **時區**：每則提醒記手機當地的日期與時、分。重開機、改時間或改時區時重新算出時間點，所以 8:00 到了別的時區仍是當地 8:00；過了寬限時間的取消。
- **安靜時段**（22:00–08:00）：落在這段時間的改到 8:00 發。每日記帳提醒是使用者自己選的時間，與測試通知一樣不受限。
- **準不準時**：預設用 `setAndAllowWhileIdle`，手機休眠時可能晚幾分鐘；三星會把鎖著時的 App 凍結，要等到解鎖才跳。打開「準時提醒」且系統允許時改用 `setExactAndAllowWhileIdle`。
- **收回**：每則帶標籤（`nudge`、`due:<日期>`、`budget:<代碼>`）。重排時收回已跳出但不再適用的；還適用、只是內容變了的在原地改寫，不再響。同一個預算只留最新的那一則。
- **存在手機上的文字**：標題、內文與按鈕存在 SharedPreferences（`reminders`），重開機後才能重排；用 Keystore 裡一把不需生物辨識的金鑰加密（`ReminderStore.kt`）。鬧鐘只帶編號，響的時候才解開。關掉通知後，下次同步就清空。

## 收據照片

相機寫到快取的 `camera/`（`FileProvider`，`res/xml/file_paths.xml`），縮小、加密存進 `receipts/` 後刪掉原檔。

## 桌面小工具

| 名稱 | 檔案 | 大小 |
| --- | --- | --- |
| 本月概況 | `SummaryWidget.kt` | 大，可縮成一列或方形 |
| 預算剩多少 | `QuickWidget.kt` | 一列高 |
| 今天還能花 | `TodayWidget.kt` | 小 |
| 一鍵記 | `UsualWidget.kt` | 一到兩列高，一排最多四筆 |
| 今天和本月 | `CombinedWidget.kt` | 大，可縮到兩列高 |

- **資料**：小工具只顯示 App 寫在 `filesDir/widget.json` 的文字，不讀帳本，所以帳本鎖著也能顯示。App 在帳本變動後 1 秒、改了設定或回到 App 時重寫並通知小工具（`lib/src/features/overview/model/home_widget.dart`）。這個檔不進系統備份。
- **寫多少進去**：選「只顯示百分比」時只有百分比；選「不顯示數字」時沒有數字。常記的店名只有「一鍵記」或「今天和本月」放在桌面上時才寫，寫之前先問手機（`placedWidgets`）。
- **沒有數字時**寫「已隱藏金額」，點它開到「外觀與操作 › 桌面小工具」選要顯示什麼；已經選過、是 App 裡「隱藏金額」藏起來的，就開首頁。
- **放不下時**：整塊收起來，不切掉半行字。Android 12 起一次給桌面好幾種大小的版面，由桌面挑；每種要多高、多寬寫在 `WidgetRoom.kt`，跟著手機的字級變大。
- **加到桌面**：走 `requestPinAppWidget`（Android 8 起），桌面不支援時 App 改說怎麼手動放。
- **一鍵記**（`WidgetTaps.kt`）：把「再記一次這筆」放進收件匣，不用解鎖，打開 App 時才進帳本。小工具靠檔名說「記好了」、算筆數，「復原」刪掉那個檔。同一筆 1 秒內再按算同一下。
- **過了午夜**重畫一次（`WidgetMidnight.kt`）：用一個不精確、不喚醒手機的鬧鐘，有小工具時才設。

五種的名稱在 Kotlin 的 `WidgetKind` 與 Dart 的 `HomeWidgetKind` 一一對應（`widget_words_test`）；`HomeWidgetsDeviceTest.kt` 在模擬器上把五種都畫一次。

## 解鎖

- `KeystoreHandler.kt` 在 Android Keystore 建立一把 AES-256-GCM 金鑰，每次使用都要指紋或臉部確認（`BIOMETRIC_STRONG`）。新增或刪除指紋後它就失效，改用密碼或救援碼打開；下次用密碼打開時問一次，換一把新的。
- 第一次用密碼打開帳本時請使用者確認一次；拒絕後不再詢問，之後想用，在解鎖畫面點它。
- **App 在前景才問指紋**：解鎖畫面出現時問一次，之後每次回到 App 再問一次；密碼打到一半時不問。剛開 App 時等開場動畫播完，圖示停住才問；沒有用指紋打開，才出現輸入密碼的畫面。App 不在畫面上時，`BiometricPrompt` 不顯示也不回呼，所以 `KeystoreHandler` 自己回 `interrupted`，不讓 App 一直等。系統收走視窗也算這一種：不說失敗、不記錯誤，回來再問。

## 自動上鎖

App 在背景超過「自動上鎖」選的時間（預設 5 分鐘），就鎖上帳本、放掉帳本金鑰；選「立即」則離開就鎖。時間同時用手機時鐘與只會往前走的時鐘算，把手機時間調回去會直接鎖上。

上鎖前先等這些做完，免得寫到一半時關掉帳本：

| 等什麼 | 等多久 |
| --- | --- |
| 正在存的變更、已經在寫的備份 | 等到寫完 |
| 離開時的備份 | 最多 15 秒。超過時，系統備份的副本與等待上傳的備份留到下次離開再補 |
| 正在重設金鑰 | 等到做完或失敗；遮罩上寫「正在重設金鑰，完成後才會鎖上」。大帳本可能要數十秒 |

重設金鑰的途中，舊的資料庫不接受寫入，也不套用通知上的確認、不補記定期項目，等新帳本打開時再做。沒完成時，下次解鎖會說金鑰沒有換。

## 還沒看過的救援碼

一組新的救援碼在使用者按「存好了」之前，以帳本金鑰封存在帳本旁（`recovery-unseen`）。中途上鎖或 App 被關掉，下次解鎖會再顯示一次；還原或修復帳本後也一樣。

- 新的封存先寫成 `recovery-unseen.next`，金鑰真的換了才取代原檔，所以失敗的重設不會蓋掉還有效的那組。
- 換碼、重設與「存好了」一次只做一件；「存好了」只刪掉畫面上那一組。
- 解鎖時只刪掉確定打不開或已經失效的封存；暫時讀不到的留到下次。

## 不受手機時鐘影響的計時

密碼打錯後的等待，與「最近刪除」的 30 天，都不看手機時鐘，改用開機後經過的時間（`SystemClock.elapsedRealtime`，含休眠）與開機次數（`Settings.Global.BOOT_COUNT`），由 `LockHandler.kt` 的 `uptime` 提供。

重新開機後無法得知中間關機多久：密碼的等待從頭算；最近刪除算重新開機以來的時間，至少 1 天（規則見[帳本](architecture/ledger.md#最近刪除的計時)）。手機不提供開機次數時，密碼的等待改看手機時鐘，最近刪除把每次啟動 App 當作重新開機。

## 多工畫面看不到金額

- 離開 App 時（含拉下通知欄），整個畫面蓋上只有「Extra 記帳」字樣的遮罩（`PrivacyCover`）。
- Android 13 以上不提供多工畫面縮圖（`setRecentsScreenshotEnabled(false)`）；Android 12 以下在離開時先加上 `FLAG_SECURE`，縮圖是空白（`LockHandler.kt` 的 `WindowGuard`）。

## Google 日曆

- `CalendarBridge.kt` 用 Android 的 `CalendarContract` 寫事件，不需要 Google API 金鑰；同步到 Google 由手機的日曆做。
- 事件說明的最後一行是「記帳本#」加識別碼，App 只改寫或刪除自己建立的事件。
- 刪掉舊事件與寫入新事件在同一批（`applyBatch`），中途失敗時日曆維持原樣。
- 系統一批少於 500 個操作，所以一批最多 450 個；改的事件比這多時分成幾批，一批接一批做完（`CalendarBridge.fitting`）。
- 讀日曆與寫日曆排隊進行（`CalendarSync`），同時要同步兩次時，後一次等前一次寫完才讀，不會寫兩次。
