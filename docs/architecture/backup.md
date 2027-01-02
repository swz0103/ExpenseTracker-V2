# 備份與還原

> 備份寫在哪些地方、留哪幾份、不打開 App 時怎麼送出，以及怎麼還原。檔案本身的格式在[備份檔的格式](backup-format.md)，金鑰與寫出、讀回的程式在 [vault](../../infrastructure/vault/README.md)。

## 有哪些備份

| 在哪裡 | 什麼時候 | 收據照片 |
| --- | --- | --- |
| App 自己的備份 | 打開 App 時，每週一份 | 不帶 |
| `before-restore/` | 還原前、升級帳本前，各留最新 2 份 | 帶 |
| 手機資料夾：使用者選的資料夾 | 每天或每週 | 帶 |
| Google 雲端硬碟 | 有變就每天一份 | 另外開 |
| Android 系統備份（`files/cloud/`） | 離開 App 且帳本有變時重寫，由 Android 帶走，給換手機用 | 不帶 |

- 每份都先寫成另一個名字，整份寫完才改名，所以寫到一半的不會被當成備份。
- App 自己的備份寫好後用金鑰整份讀回：每一塊都解得開、筆數與總數相符、標頭的備用副本一致，才算備份完成（`LedgerBackup.verify`）。送到別處的比對送出與收到的是否相同，見[雲端硬碟](#google-雲端硬碟)與[手機資料夾](#手機資料夾)。其餘的寫到磁碟後改名，不另外讀回。
- 上次備份的時間比現在晚（手機時鐘曾被調快）時當成已到期，寫完就改回正確的時間。
- 讀帳本時一次一頁，不鎖資料庫，存檔照常；讀到的一定是開始那一刻的帳本，做法見 [storage](../../infrastructure/storage/README.md#邊存檔邊備份)。離開 App 時，雲端副本、等著送出的備份與給雲端硬碟的副本從同一次讀取寫出（`keepOnLeaving`）。

## 保留哪幾份

每個地方的規則一樣（`BackupKeeping`；背景工作的 `BackupPlan.beyond` 用 App 交給它的同一組數字）：

- 每個地方、每本帳本共留 5 份（`BackupKeeping.most`），沒有依日期的期限。剛寫好的那份一定留下。
- 每份備份帶帳本的**歷史**（lineage）：建帳時產生的亂數，每次還原換新，重設金鑰與救回時沿用。寫在標頭 `backupId` 的 `~` 後面。
- 同一段歷史的新舊看帳本的 `revision`，不看手機時鐘。
- **地方裡還有別段歷史時**（還原過，或兩支手機寫同一個資料夾），5 份裡留它的最新一份。別段不只一段時，留最後寫的 3 段（`BackupKeeping.others`），所以目前這段至少有 2 份；目前這段還不夠，才用別段較舊的補滿。
- 同一段同一個 `revision` 的備份內容相同，重複的最先刪：連按「現在備份」不會擠掉前幾天的。
- 沒有歷史的舊備份、這次讀不出來的備份與別本帳本的備份都不刪，也不算在 5 份裡。
- 一次刪到剩 5 份：原本留了很多份的，更新後第一次備份時就清掉，不另外詢問。
- 刪舊份之前，先確認剛寫好的那份；不對就刪掉剛寫的那份，舊的都留著。

## Google 雲端硬碟

`GoogleHandler.kt` 用 `AuthorizationClient` 要 `drive.file` 的存取權杖，Dart 端直接呼叫 Drive REST v3（`lib/src/features/backup/model/drive_backup.dart`）。Google Cloud 那邊的設定見[發版與維運](../release.md#google-cloud-的設定)。

- 備份先寫在 `exports/`，上傳完就刪；雲端資料夾是「記帳本備份」。
- 這個資料夾名、檔名開頭「記帳本-」、`記帳本.etbk` 與日曆事件的「記帳本#」是 App 改名前就寫出去的記號，**不能改**：改了就找不到以前的備份和日曆事件。
- 上傳完先比對雲端硬碟說的大小與 SHA-256 是不是和送出的一樣：不一樣就把那份移到垃圾桶、算沒備份成功。它沒說大小、清單不完整，或清單裡還沒有剛上傳的那份，這次就不整理舊的。
- 每份標上帳本識別碼、歷史、`revision` 與金鑰世代（Drive `appProperties`；背景工作送的也一樣），只整理同一本帳本的；多出來的移到雲端硬碟的垃圾桶，30 天內救得回來。
- 沒標 `revision` 的是以前的版本上傳的，當成比有標的舊，彼此照雲端硬碟記的時間排。
- 「停止」撤銷 Google 的授權（還在從 Gmail 帶入時不撤銷，因為撤銷是整個 App 一起撤的），已上傳的不刪。

## 手機資料夾

`FolderHandler.kt` 用系統的資料夾選擇取得長期讀寫權，之後用 `DocumentsContract` 建立、列出、刪除檔案。

- 檔名是「記帳本-<帳本代碼>-年月日-時分.etbk」，資料夾裡的其他檔案都不動。
- 先寫成 `.part` 結尾的檔，整份讀回、SHA-256 和送出的相同才改名（`FolderCopy.kt`）；不能改名的資料夾直接用正式檔名寫，一樣要讀回。失敗就刪掉那個檔。
- App 在寫的時候被系統關掉，會留下 `.part`；下次寫入時，同一本帳本超過一天的就清掉。
- 整理前要看舊的每一份是不是完整：不用金鑰，逐格照長度走到檔尾，還要找得到標頭的備用副本（`BackupFrames.kt`）。不完整的當成讀不出來，不佔名額也不刪。剛好斷在照片開頭的看不出來，它的紀錄是完整的。
- 資料夾沒回答、說清單還沒列完，或清單裡沒有剛寫的那份，這次就一份都不刪。刪不掉不影響備份，下次再試。
- 使用者收回權限後，下次備份會失敗，在設定頁標示並提示一次。「停止」會歸還權限，已寫的備份留著。

## 不打開 App 的背景備份

金鑰只在帳本打開時存在，所以分兩段。

**離開 App 時**（`Outbox`，`lib/src/features/backup/model/outbox.dart`）：

- 還有地方沒收到這個版本，就把加密好的備份寫進 `filesDir/outbox/`，旁邊的 `ready.json` 記它的檔名、版本、歷史與含不含照片。照片只記檔名與長度，送出時才接上（`BackupParcel.kt`）。
- 每個地方都有這個版本後就清掉，免得之後把舊的送出去。
- 背景工作需要的設定寫在 `background.json`（`BackgroundPlan.plan`），只有 App 會寫它。

**`BackupWorker.kt`**（WorkManager，約每 6 小時，電量不低時）：

- 照 `background.json` 判斷是否到期，把 `outbox/` 裡的檔寫進手機資料夾（`FolderFiles.kt`），或在不計流量的網路上傳到雲端硬碟（`DriveUploader.kt`）。需要 Google 再次同意時就跳過。
- 沒有合用的檔就不送，記下來等 App 重寫；絕不拿含照片的代替不含照片的。
- 結果與錯誤（只有類型與 HTTP 狀態碼）寫進 `outbox/delivered.json`，App 打開時併回設定頁。
- 讀過的舊備份標頭記在 `delivered.json` 的 `marks`（`FolderMarks.kt`），所以每次要打開的檔案不隨備份變多。
- 讀得懂哪些格式版本由 App 在計畫裡交出（`BackupHeader.readable`）；讀不懂的不刪。
- 留幾份也由 App 在 `ready.json` 交出；舊版 App 寫的沒有這個數字，那一份照送，舊備份一份都不刪。

Kotlin 與 Dart 的保留規則用同一份案例檔比對（`apps/expense_tracker/test/fixtures/backup_keeping_cases.txt`），兩邊共用的常數由 `test/rules/kotlin_mirrors_test.dart` 綁住。

## 從設定還原

「設定 › 備份與還原」最下面「手動」的「還原」：

1. 先把目前的帳本連同照片寫到 `before-restore/`，關閉帳本，解鎖畫面直接開在還原表單。
2. 選手機檔案、Google 雲端硬碟，或「還原前的帳本」；先顯示備份時間與筆數，再輸入密碼或救援碼。
3. `LedgerVault.restore(replacing: true)` 先寫到暫存資料庫，通過檢查才換上；失敗就保留原帳本。按返回也回到原帳本。

備份壞了一部分時，壞一塊只少那一塊：問過之後還原其餘的，開帳後說一次少了什麼（`Startup.takeRestoreLoss`）。帳戶不見的紀錄移到「找不到的帳戶」，照片壞了不擋還原。

## Android 系統備份

- `allowBackup="true"`，但規則（`res/xml/data_extraction_rules.xml`、`res/xml/backup_rules.xml`）只包含 `files/cloud/`：裡面是一份加密、不含照片的帳本。`test/rules/backup_rules_test.dart` 檢查只有它。
- 帳本本身、無密碼帳本的金鑰（`quick-open.sealed`）、設定與 `outbox/` 都不在裡面。
- 換手機或重裝後，歡迎頁讀它的標頭，顯示「還原 11 月 3 日的備份 · 1,234 筆紀錄」；點了才輸入密碼或救援碼，不會直接換掉帳本。選「建立新帳本」時把它移到 `before-restore/`。
- 無密碼帳本建立時會顯示一次救援碼，因為這份備份要用它打開。
- 畫面上不列這份備份：使用者看不到檔案，也不能要它馬上送出。
