# 手機上的功能

> Android 那一側的 App 設定與權限，以及收件匣、通知、收據照片、桌面小工具、生物辨識解鎖、自動上鎖與 Google 日曆怎麼做。Kotlin 在 `apps/expense_tracker/android/app/src/main/kotlin/io/github/swz0103/expensetracker/`；建置與發布見 [android.md](../android.md)。

## 專案設定與權限

- application ID：`io.github.swz0103.expensetracker`。第一次分享安裝檔之後就固定了。
- 帳本放在 App 的私有資料夾（`Context.filesDir`），其他 App 讀不到。

| 權限 | 為什麼 |
| --- | --- |
| `INTERNET` | 抓收盤價、外幣匯率與發票中獎號碼、檢查新版；使用者開了才連 Google 雲端硬碟與 Gmail（連到哪些網站見[隱私權政策](../privacy.md)） |
| `USE_BIOMETRIC` | 指紋或臉部解鎖 |
| `READ_CALENDAR`、`WRITE_CALENDAR` | 把到期提醒寫進使用者選的日曆；只在設定裡連結日曆時才詢問 |
| `POST_NOTIFICATIONS` | 到期提醒與每日記帳提醒（Android 13 以上第一次開提醒時詢問） |
| `ACCESS_NETWORK_STATE` | 判斷是否連上 Wi-Fi：雲端硬碟的收據照片只在 Wi-Fi 上傳（`NetworkHandler.kt`） |
| `SCHEDULE_EXACT_ALARM` | 只在打開「準時提醒」時使用；Android 12 起要使用者在系統設定允許「鬧鐘與提醒」（App 會帶過去），沒允許時退回一般鬧鐘。不申請 `USE_EXACT_ALARM`（Play 只給鬧鐘、行事曆類 App） |
| `RECEIVE_BOOT_COMPLETED` | 重開機後重新排定提醒。`RestartReceiver` 也在 App 更新、改時間（`TIME_SET`）與改時區（`TIMEZONE_CHANGED`）時重排，這兩個不需要權限 |
| `VIBRATE` | 按鈕的輕震用手機自己的點擊效果（`HapticsHandler.kt`；Android 10 以上用系統預設的 tick、click、heavy click），屬於觸控震動，手機設定關掉觸控震動時一起停；安裝時自動給，不需詢問 |
| 通知存取權（`BIND_NOTIFICATION_LISTENER_SERVICE`） | 讀刷卡通知（`CardNotices.kt`）；不是跳出來問的權限，要使用者到系統設定自己開，App 只能帶過去（`NoticesHandler.kt`）。Android 13 起側載的 App 要先在 App 資訊選「允許受限制的設定」 |
| `REQUEST_INSTALL_PACKAGES` | 只有側載版：App 內更新（[android.md](../android.md#app-內更新)） |

## 收件匣


通知上的按鈕在帳本鎖著時也能按（`AlertButtons.kt`、`InboxWriter.kt`）：

- 「全部入帳」（只有一筆時是「確認入帳」，`ConfirmReceiver`）每一筆各寫一項；「記 早餐店 65」（`RecordReceiver`）寫一項「照那一筆再記一次」。都用 `filesDir/inbox.pub` 的公鑰加密，寫進 `filesDir/inbox/`；下次打開帳本時才讀出入帳。
- 按過「記」之後，通知安靜地換成「記好了」和「復原」。「復原」（`UndoReceiver`）把那一項從收件匣拿掉；App 已經讀走了就換 App 裡的「復原」。
- 同一則通知按兩次只有一項：檔名由那則通知決定。App 讀到一半被關掉、下次再讀一次，也只記一筆（紀錄的 id 由檔名決定）。
- 收到按鈕的三個 receiver 都不對外開放，別的 App 按不到。

刷卡通知也走同一個收件匣（`CardNotices.kt`，[隱私權政策](../privacy.md#讀手機的刷卡通知)）：

- 只看 `APPS` 列的銀行 App，而且通知要有那家的標記（國泰是「【刷卡通知】」）；從標記開始留，最多 500 字。其他通知不寫任何東西。
- 檔名是 `notice-<摘要>.json`，由手機給那則通知的 key 與內容算出：同一則再跳一次、手機重連後重讀，都落在同一個檔。
- 手機重開機或服務重連時，會把還掛著的通知再看一遍，補上沒開著時漏掉的。
- App 開帳時由 `app/inbox_notices.dart` 分出來，先進「通知匣」；使用者開了「刷卡自動入帳」時，認得的卡、記過的店才直接入帳。
- 加密用 Tink（`tink-android`）的 X25519 與 HKDF，加上系統的 AES-GCM。
- `InboxWriterTest.kt` 在 CI 以 `testSideloadDebugUnitTest` 驗證與 Dart 端相同的範例。

## 通知

**時間**（`Reminders.kt`）：

- 每則提醒記下手機當地的日期與時、分（另存當時的時間點，給舊版留下的資料用）。
- 重開機、改時間或改時區時，依現在的時區重新算出時間點，所以 8:00 的提醒到了別的時區仍是當地 8:00；過了寬限時間的才取消。
- 什麼時候發什麼由 App 決定（`reminder_rules.dart`）：早上 8:00 一則彙整、預算跨過門檻時一則、晚上在你選的時間一則。手機只負責準時發、補發和收回。
- 安靜時段（22:00–08:00，隨計畫交給手機）：要發的時候在這段時間裡，就把鬧鐘改設到 8:00（`ReminderGrace.quietEnd`）。每日記帳提醒是你自己選的時間，不受限；測試通知也是。
- 鬧鐘預設用 `setAndAllowWhileIdle`，不是精準鬧鐘，手機休眠（Doze）時可能晚幾分鐘；打開「準時提醒」且系統允許時改用 `setExactAndAllowWhileIdle`。

**收回與測試**：

- 每則提醒帶標籤（`nudge`、`due:<日期>`、`budget:<代碼>`），重排時把已跳出但不再適用的通知收回：當天記過帳的每日提醒、裡面的事都做完的早上那則（測試通知除外）。
- 還適用、但內容變了的（三件事做完一件）在原地改寫，不再響。同一個預算先後兩則（快用完、超支）只留後面那則。
- 「傳送測試通知」用另一個鬧鐘在一分鐘後跳出。
- 設定頁的狀態列讀 `areNotificationsEnabled`、`canScheduleExactAlarms`、`isIgnoringBatteryOptimizations`，並可開「鬧鐘與提醒」（`ACTION_REQUEST_SCHEDULE_EXACT_ALARM`）與 App 自己的資訊頁（`ACTION_APPLICATION_DETAILS_SETTINGS`，電池用量在那裡選）。

**文字怎麼存**：

- 提醒的標題、內文（可能含金額、常記的店名）、按鈕與點下去要開的畫面，為了重開機後能重排，存在 App 的 SharedPreferences（`reminders`）。
- 它們用手機 Keystore 裡一把不需生物辨識的金鑰加密（`ReminderStore.kt`）；0.19 以前的明文第一次讀到時就改成加密。
- 鬧鐘只帶提醒的編號，響的時候才解開文字。關掉通知後下次同步就會清空。

## 收據照片

相機寫到快取的 `camera/`（`FileProvider`，`res/xml/file_paths.xml`），縮小、加密存進 `receipts/` 後刪掉。

## 桌面小工具

- 五種（`HomeWidgets.kt` 的 `WidgetKind`，名字和 App 的 `HomeWidgetKind` 一一對應，`widget_words_test.dart` 核對）：

  | 名稱 | 檔案 | 大小 |
  |---|---|---|
  | 本月概況 | `SummaryWidget.kt` | 大，可縮成一列或方形 |
  | 預算剩多少 | `QuickWidget.kt` | 一列高 |
  | 今天還能花 | `TodayWidget.kt` | 小 |
  | 一鍵記 | `UsualWidget.kt` | 一到兩列高，一排最多四筆 |
  | 今天和本月 | `CombinedWidget.kt` | 大，可縮到兩列高 |

- 放不下的整塊收起來，不切掉半行字：Android 12 起一次給桌面好幾種大小的版面（`RemoteViews(Map<SizeF, RemoteViews>)`），由桌面挑放得下的。每種要多高、多寬寫在 `WidgetRoom.kt`，跟著手機的字級變大。
- 都只顯示 App 寫在 `filesDir/widget.json` 的文字，自己不讀帳本，所以帳本鎖著也能顯示。
- 「設定 › 外觀與操作 › 桌面小工具」的「加到桌面」走 `requestPinAppWidget`（Android 8 起），由手機的桌面自己問要不要放；桌面不支援時 App 改說怎麼手動放。
- App 在帳本變動後 1 秒、或改了設定時重寫這個檔（`lib/src/features/overview/model/home_widget.dart`），再經 `refreshWidgets` 通知小工具。讀檔、解析與畫小工具都在主執行緒外依序做，所有小工具共用一次解析。回到 App 時也重畫一次，因為收件匣裡的那幾筆已經進帳本、不能再復原。
- 選「只顯示百分比」時檔案裡只有百分比；選「不顯示數字」時沒有任何數字，沒放「一鍵記」類的小工具時整個檔案刪除。
- 常記的店名只有「一鍵記」或「今天和本月」放在桌面上時才寫進檔案；寫之前先用 `placedWidgets` 問手機，拿掉後下一次重寫就不再有。
- 「一鍵記」按一下（`WidgetTaps.kt`）：
  - 照通知按鈕的做法，把「再記一次這筆」密封放進收件匣，不用解鎖；打開 App 時才進帳本。
  - 收件匣的檔名就是唯一的紀錄：`<日期>-tap-<時刻>-<紀錄編號的摘要>.json`，沒有帳本看不出是哪一筆。小工具靠檔名說「記好了」、算筆數；「復原」刪掉那個檔案。
  - 同一筆 1 秒內再按算同一下。
  - 還沒打開 App 前，「今天還能花」不會跟著減，所以寫「打開 App 才會算進去」。
- 每天午夜後重畫一次（`WidgetMidnight.kt`）：不用 Android 的定時更新（`updatePeriodMillis` 為 0），改設一個不精確、不喚醒手機的鬧鐘，手機午夜後第一次醒來時才畫，不需要權限。有小工具時才設；畫小工具、App 更新小工具、開機、改時間或時區時重設。月份不是這個月就請使用者打開 App。
- `widget.json` 不進雲端備份也不隨裝置轉移；`WidgetViewTest.kt`、`UsualViewTest.kt` 驗證顯示規則，`HomeWidgetsDeviceTest.kt` 在模擬器上把五種都畫一次。

## 生物辨識解鎖

- `KeystoreHandler.kt` 在 Android Keystore 建立一把 AES-256-GCM 金鑰，每次使用都要指紋或臉部確認（`BIOMETRIC_STRONG`）；新增或刪除指紋後這把金鑰就失效。
- 第一次用密碼打開帳本時會請你確認一次；之後可直接用生物辨識打開。拒絕後不再詢問；之後想用，在解鎖畫面點它即可。
- 生物辨識失效或換手機時，用密碼或救援碼打開。

## 自動上鎖

**時間到就鎖**：App 在背景超過「自動上鎖」選的時間（預設 5 分鐘），帳本會自動鎖上，放掉帳本金鑰；選「立即」則離開就鎖。

- 回來時的時間同時用手機時鐘與只會往前走的時鐘計算，把手機時間調回去會直接鎖上。
- 在背景才打開的帳本（例如還原在離開後才完成）也照同樣的時間鎖上；手機把 App 凍結而計時沒跑完時，回來那一刻再判斷一次。

**上鎖前等什麼**：

- 離開時的備份會先做完，最多等 15 秒（正在寫的備份仍會等它寫完）。超過 15 秒時，這次離開的 Android 雲端副本與交給背景工作的備份（outbox）可能沒有更新：記在診斷紀錄，等下一次離開再補上。不會留下寫一半的檔案，帳本本身不受影響。
- 15 秒之後，上鎖仍會等正在存的變更與已經在寫的備份寫完（`ledger.settled`、`_writing`），不設上限：它們是本機的檔案與資料庫寫入，切斷就等於在寫到一半時關閉帳本。
- 重設金鑰途中要上鎖時，會等重設做完（或失敗）再鎖：帳本在背景仍然開著，遮罩上寫「正在重設金鑰，完成後才會鎖上」。不設上限，因為強制關閉就是在重新加密到一半時關掉資料庫；大帳本可能要數十秒。

**重設金鑰的途中**：

- 重設讀完帳本之後到換上新帳本之前，舊的資料庫不接受寫入（丟出錯誤，不會寫進即將丟掉的檔案）。
- 這段期間回到 App 或過午夜，也不套用通知上的確認、不補記到期的定期項目，等新帳本打開時再做；所以通知確認只會在紀錄進了留下來的帳本之後才從收件匣刪除。
- 重設沒完成時，下次解鎖會說金鑰沒有換；金鑰已經換了、只是之後的小步驟（記下救援碼已交付、免密碼金鑰改名）失敗時，重設照樣算完成，只記在診斷紀錄。

## 還沒看過的救援碼

任何一組新的救援碼（建立帳本、重設金鑰、「設定 › 安全 › 救援碼」換一組、免密碼帳本第一次設密碼或第一次連結雲端硬碟／匯出、補發），在你按「存好了」之前都以帳本金鑰封存在帳本旁（`recovery-unseen`，不是明文）：

- 中途上鎖或 App 被關掉，下次解鎖會再顯示一次（重設的話也照樣列出舊金鑰的備份）；還原或修復帳本後也一樣。
- 新的封存先寫成 `recovery-unseen.next`（每次寫入用自己的暫存檔名，解鎖時清掉中斷留下的暫存檔），金鑰真的換了才取代原檔，所以失敗的重設不會蓋掉還沒看過、仍然有效的救援碼。
- 換碼、重設與「存好了」一次只做一件、依序進行：同時換兩次時封存的就是有效的那組；按「存好了」也只刪除畫面上那一組的封存，之後才換出的那組留到下次解鎖。
- 免密碼帳本補發救援碼時，有還沒看過、仍然有效的那組就沿用它，不再換一次。
- 解鎖時只有確定打不開或已經失效的封存才會刪除，讀不到等暫時性的錯誤會留到下次；判斷時看的是帳本存著的金鑰（`keyring.json`），不是這次開啟手上的，兩者不同時一律留著。
- 每一種解鎖都先等進行中的換碼做完才讀金鑰；換碼途中上鎖時，還沒換到金鑰的那次就不換（舊的救援碼照樣能用、封存在下次解鎖時刪除），已經關閉的開啟也不能再寫入金鑰，所以不會把舊的金鑰寫回去。
- 封存用的金鑰由資料庫金鑰衍生（`FileBox.recovery`），拿到資料庫金鑰的人在救援碼還沒看過的期間也拿得到救援碼；App 的每一種解鎖方式都先取得主金鑰，所以沒有實際的攻擊路徑。

## 不受手機時鐘影響的計時

密碼打錯後的等待、「最近刪除」的計時，用手機開機後經過的時間（`SystemClock.elapsedRealtime`，含休眠）與開機次數（`Settings.Global.BOOT_COUNT`）計算（`LockHandler.kt` 的 `uptime`）：

- 調手機時間不影響，關掉 App 再打開也沿用。
- 手機重新開機後無法得知中間經過多久：密碼等待從頭算；最近刪除算重新開機以來經過的時間，至少 1 天（兩次都由手機給開機次數時；經過時間比上次小表示重開過機）。
- 手機不提供開機次數時：密碼等待改用手機時鐘；最近刪除把每次啟動 App 當作重新開機（每次最多算 1 天，App 開著時用碼錶，只會少算）。
- 最近刪除的完整規則見 [帳本](../architecture/ledger.md#最近刪除的計時)。

## 多工畫面看不到金額

- 離開 App 時（含拉下通知欄），整個畫面連同開著的表單與對話框，都蓋上只有「Extra 記帳」字樣的遮罩（`PrivacyCover`）。
- Android 13 以上 App 不提供多工畫面縮圖（`setRecentsScreenshotEnabled(false)`）。
- Android 12 以下，離開時（按主畫面或多工鍵的 `onUserLeaveHint`，以及 `onPause`）視窗先加上 `FLAG_SECURE`，回來（`onResume`）再依「禁止截圖」的設定；縮圖一律是空白，不必等遮罩畫出來（`LockHandler.kt` 的 `WindowGuard`）。

## Google 日曆

- `CalendarBridge.kt` 用 Android 的 `CalendarContract` 寫事件，不需要 Google API 金鑰：手機上登入的 Google 帳號日曆會由 Google 日曆 App 同步。
- 事件說明的最後一行是「記帳本#」加識別碼，App 只會改寫或刪除自己建立的事件。
- 刪掉舊事件與寫入新事件在同一批（`applyBatch`）、不設 yield point，日曆在一次交易內套用：中途失敗時日曆維持原樣。
- 系統日曆一批少於 500 個操作，所以一次最多寫 450 個操作（每個事件 1 個，加上每個提醒 1 個）；放不下的是最遠的事件，等之後同步再寫。
- 沒有提醒的事件不標記 `HAS_ALARM`。
