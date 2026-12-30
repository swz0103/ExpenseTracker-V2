# vault

> 金鑰與備份：密碼、救援碼、裝置金鑰、打開帳本的 vault、加密備份。

## 做什麼

金鑰階層：

```
主密碼（NFC 正規化 → Argon2id）──┐
備份密碼（選用，同上）───────────┤
救援碼 ETR1-XXXX-…（32 bytes）───┼─ 包裝 → 主金鑰（隨機 32 bytes）─┬─ 包裝 → 資料庫金鑰（SQLCipher）
裝置金鑰（Keystore＋生物辨識）───┘                                └─ 包裝 → 備份金鑰 epoch 1..n
```

- 密碼政策只有一處：App 密碼用 `PasswordPolicy.standard`（至少 8 個字、不能全是數字），備份密碼用較嚴的 `PasswordPolicy.passphrase`（至少 12 個字、不能全是數字）。只有「設定」時檢查；以前設的較短密碼或備份密碼仍可解鎖、還原。
- 備份密碼跟著每一份備份的明文標頭走，拿到檔案的人可以離線一直猜，所以它的 slot 用較重的 Argon2id 參數 `PasswordKdf.passphrase`（64 MiB、2 輪，參數 id `argon2id-v19-m65536-t2-p1-k32`）。
  - 量測：開發 VM 上純 Dart AOT 0.6–0.75 秒（App 密碼的 19 MiB、2 輪是 0.17–0.27 秒），中階手機約 3 倍，約 2 秒；只在設定備份密碼與用它打開備份時跑。
  - 64 MiB、3 輪在 VM 上約 0.9–1.0 秒、手機約 3 秒，超過約 1 秒的目標太多，所以取 2 輪。
  - slot 自帶參數 id，以前用 App 密碼參數設的備份密碼仍打得開。
- 改密碼、換救援碼、設定備份密碼、加減裝置只重寫對應的 slot，不碰資料；舊的 keyring（例如舊備份裡的）配舊密碼仍能打開舊的金鑰。
- `UnlockedKeyring.reset` 換掉全部金鑰：新的主金鑰與資料庫金鑰、舊 epoch 以新主金鑰重新包裝並新增一個 epoch、新的救援碼；裝置與備份密碼要重新設定。`LedgerVault.resetKeys` 把資料庫逐筆複製到以新金鑰加密的新檔、收據照片與 inbox 金鑰重新封裝，與還原相同的暫存 → 檢查 → 換入流程。
- 備份金鑰輪替會新增 epoch；舊 epoch 仍可解開舊備份。
- 每個密文的 AAD 綁定 keyring id 與用途，搬移或交換 slot 會解密失敗。
- Argon2id 參數只由程式決定，檔案內的 policy id 必須完全相符；`PasswordKdf.insecureForTests` 寫出的 keyring 正式版不會接受。
- 解析時嚴格檢查欄位、長度與 canonical base64，任何偏差都是 `invalidFormat`。
- `DeviceKeyWrapper` 已由 Android 端實作：App 的 `KeystoreDeviceKey`（`lib/src/app/android/keystore_adapter.dart`）透過平台通道交給 `KeystoreHandler.kt`，用需要指紋或臉部確認的 Keystore AES-GCM 金鑰包裝與解開。

帳本檔案（`keyring.json` 與 `ledger.db` 放在一起）：

- 第一次設定時建立 keyring；救援碼只回傳一次，不寫入任何檔案。
- 可用密碼、救援碼或裝置金鑰（Android Keystore）解鎖。裝置金鑰遺失時，密碼仍能打開。
- keyring 一律先寫成 `.new` 再改名覆蓋，當機時留下的不是舊的就是新的；改名後把資料夾也寫進磁碟（storage 的 `syncFolder`），斷電後不會在新資料庫旁邊回到舊的 keyring。第一次設定時寫到一半的檔案不算帳本，可以重新設定。
- `restore`：還原備份時先寫到暫存資料庫並通過 SQLite 完整性檢查，備份帶的收據照片寫到 `files.restore/`；接著寫好新的 `keyring.json.new`，再換上資料庫、把暫存的檔案逐一換入（被換掉的先移到 `files.replaced/`），最後才把 keyring 改名就位。
- 下次打開時（`_settle`）依留下的檔案收尾：暫存與資料庫都在就丟掉暫存（連同暫存的檔案），只剩暫存就換上，新 keyring 完整就把檔案換完並採用。任何一步之間當機都開得回一本完整、照片也屬於它的帳本。
- `OpenVault.updateKeys`：換密碼、加裝置、輪替備份金鑰後存回。

備份格式 v6：帳本的每一筆資料（`EncryptedDatabase` 的每一列）分塊、gzip、用 keyring 的備份金鑰以 AES-256-GCM 加密；最後一塊之後是標頭的備用副本，再來是收據照片等檔案，照它們在帳本旁邊的加密（`FileBox`）原樣放進去。整份規格與不靠 App 的讀法在 [備份檔的格式](../../docs/architecture/backup-format.md)。v3 到 v5 仍可讀取（`test/ledger_backup/fixtures/v4.etbk` 是 v4 寫的備份，`fixtures/v5-whole.etbk` 是分頁讀取之前寫的 v5 備份，`fixtures/v5-pieces.etbk` 帶著分段的照片）。

- 檔案開頭是明文標頭：備份 ID、時間、帳本的 `revision`、筆數、keyring（`Keyring.exported`：不含 App 密碼與裝置的 slot，只能用救援碼或備份密碼打開；v3 還帶著密碼 slot）、備份金鑰 epoch；v5 起還有帳本版本（`book`）與 layout（`layout`）。
- 標頭刻意不加密：每個欄位都要在拿到金鑰之前讀（選金鑰、還原前列出時間與筆數並比新舊、背景工作沒有金鑰也要依 `revision` 與歷史整理資料夾），拿到檔案的人看得到哪些寫在 [privacy.md](../../docs/privacy.md#資料存在哪裡)。
- 每個版本的標頭欄位固定，多一個少一個都拒絕。每週備份用 `revision` 判斷帳本有沒有變動；`revision` 小於 0 的標頭拒絕。
- 只讀檔案開頭的位元組時用 `LedgerBackup.headerOf`（`headerReach` 以內必含標頭），例如手機資料夾裡的備份。分兩步讀：先讀 `headerStart`（12 bytes），`headerExtent` 從中算出標頭到哪裡，再剛好讀那麼多，不讀滿 1 MiB。
- 寫入與讀取用同一個區塊上限（`maxFrame`）：資料依大小分塊，寫得出來的備份一定讀得回來。
- 每一塊的 AAD 綁定標頭雜湊與塊的順序，換塊、刪塊、截斷、改標頭都會被拒絕。

### 備份怎麼讀帳本

擷取時用 `EncryptedDatabase.readPaged` 在背景 isolate 每次讀一頁（`pagedReadPage`，250 筆），讀一頁就分塊、壓縮、加密、寫出，再讀下一頁，所以同時只有一頁資料在記憶體裡，畫面不停頓。

**不鎖資料庫，仍是開始那一刻的帳本**：

- 讀的期間（三次嘗試都一樣）從不鎖住資料庫，存檔照常寫入、不必等備份。
- 開始時在主 isolate 登記這次讀取並記下 revision、最後一筆的 `seq`。
- 之後任何寫入（存檔、不算 revision 的行情、rollback 的寫入、另一個 worker 的寫入）改到或刪掉還沒讀到的記錄時，連線上的 temp trigger 先把舊內容留在記憶體裡的 temp 表，讀到那一頁時用舊內容；之後才新增的記錄不讀。

**一個被 rollback 的寫入不會被讀進備份**：

- 一頁只在旁邊沒有交易開著時讀（`autocommit`；先記下 `total_changes()` 再檢查，順序不能反）。
- 三個查詢中間若剛好有寫入（`total_changes()` 變了）只重讀那一頁。所以寫到一半、之後被 rollback 的寫入（還原或匯入途中磁碟滿了）永遠不會被讀進備份。

**上限與收尾**：

- 每讀完一頁就告訴 trigger 讀到哪裡（`reached`），已經讀過的記錄再被改到時不留舊內容、也不算進上限。
- 留下的還沒讀到的舊記錄超過 2,000 筆（例如備份途中匯入或還原整本帳）才放棄這次、等那個寫入做完再從頭寫，最後一次不設上限。
- 標頭的筆數取開始時的筆數，最後一塊的 `rows` 是實際寫出的筆數，兩者不同就不寫出。
- 紀錄的分塊與塊序和分頁讀取之前相同（`test/ledger_backup/backup_paged_test.dart` 與那時寫的 `fixtures/v5-whole.etbk` 比對每一塊）。
- 同一條連線上多個執行緒時要守的規則（不讀 `changes()`、worker 只跑唯讀語句、登記不在交易裡做）見 [資料、金鑰與備份](../../docs/architecture/storage.md#備份怎麼讀帳本)。

### 寫出與還原

- `LedgerBackup.writeAll` 一次讀帳本寫出多個檔案（`BackupTarget`）：每頁的分塊只做一次 JSON 與 gzip，再依各檔自己的標頭（各自的備份 ID、AAD 綁各自的標頭雜湊）分別加密，各帶各的照片。`filesLater` 的檔只在最後一塊記照片的檔名與長度，照片由送出的人依序接在後面（Android 的 `BackupParcel.kt`，不需金鑰）。
- `LedgerBackup.verify` 把寫好的檔整份讀回：每一塊解得開、筆數與總數相符、備用副本與標頭一致、照片都在。
- 還原時把標頭的帳本版本寫回，同版本的備份還原後不會再跑一次升級，也不會多存一份升級前備份；layout 比這版新的備份拒絕還原（`unsupportedVersion`）。
- 還原時 `accept` 先看每一筆，App 讀不懂的一筆會讓還原失敗（`invalidContent`），不會換上一本打不開的帳。
- 還原的每一塊整條流程都在背景 isolate 上做（`EncryptedDatabase.writingApart`，透過暫存資料庫的同一個連線）：解密、gunzip、JSON 解碼、`accept` 逐筆檢查、寫入（一塊一個交易）。
- 主 isolate 只讀檔取出一個 frame，拿回的只有這塊的筆數、照片的一段或最後一塊的總數；同時只有一塊在記憶體裡。`accept` 會送到背景 isolate，必須可以傳送（static 函式，或只帶純值的 closure）。
- 有一塊壞掉就拒絕還原；呼叫的人問過之後以 `salvage: true` 重來，只少讀不出來的紀錄，少了幾筆在回傳的 `BackupLoss`。照片壞了或不在，不擋還原，也記在 `BackupLoss`。標頭讀不出來就讀備用副本；一份都救不回紀錄時仍然拒絕。
- 錯誤一律回報為 `BackupProblem`：格式錯、版本較新、驗證失敗、目標非空、內容無效。

## 對外入口

| 入口 | 內容 |
| --- | --- |
| `backup_security.dart` | keyring、`PasswordKdf`、救援碼、`DeviceKeyWrapper`（Android 端由 App 的 `KeystoreDeviceKey` 實作） |
| `ledger_vault.dart` | 建立、解鎖、`restore`、`OpenVault.updateKeys` |
| `ledger_backup.dart` | 備份的寫出、檢查與還原，錯誤為 `BackupProblem` |

## 不做什麼

- 不決定什麼時候備份、送去哪裡（App 的 `backup` 功能與 Android 的 `BackupWorker`）；不保存救援碼。
