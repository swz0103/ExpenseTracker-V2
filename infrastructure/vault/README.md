# vault

> 金鑰與加密備份：密碼、救援碼、裝置金鑰怎麼打開帳本，備份怎麼寫出、檢查與還原。什麼時候備份、送去哪裡由 App 決定（[備份與還原](../../docs/architecture/backup.md)）。

## 金鑰

```
主密碼（NFC 正規化 → Argon2id）──┐
備份密碼（選用，同上）───────────┤
救援碼 ETR1-XXXX-…（32 bytes）───┼─ 包裝 → 主金鑰（隨機 32 bytes）─┬─ 包裝 → 資料庫金鑰（SQLCipher）
裝置金鑰（Keystore＋生物辨識）───┘                                └─ 包裝 → 備份金鑰 epoch 1..n
```

- 改密碼、換救援碼、設定備份密碼、加減裝置，只重寫對應的 slot，不碰資料。舊備份裡的 keyring 配舊密碼仍打得開那份備份。
- 輪替備份金鑰會新增 epoch；舊 epoch 仍可解開舊備份。
- `UnlockedKeyring.reset` 換掉全部金鑰：帳本逐筆複製到以新金鑰加密的新檔，照片與收件匣的金鑰重新封裝，走和還原相同的「暫存 → 檢查 → 換入」。裝置與備份密碼要重新設定。
- 每個密文的 AAD 綁定 keyring id 與用途，搬移或交換 slot 會解密失敗。解析時嚴格檢查欄位、長度與 base64，任何偏差都是 `invalidFormat`。

**密碼**（`PasswordPolicy`）：App 密碼至少 8 個字，備份密碼至少 12 個字；都不能全是數字，也不能是一猜就中的常見密碼；備份密碼也不能是救援碼，因為兩者打在同一格。只在設定時檢查，以前設的照樣能用。

**Argon2id 的強度**：App 密碼 19 MiB、2 輪；備份密碼 64 MiB、2 輪，因為拿到備份檔的人可以離線一直猜。中階手機約 2 秒，只在設定它與用它打開備份時跑。參數 id 寫在 slot 裡，但只收程式認得的。

裝置金鑰由 Android 端實作 `DeviceKeyWrapper`：App 的 `KeystoreDeviceKey` 交給 `KeystoreHandler.kt`，每次使用都要指紋或臉部確認。

## 帳本檔案

`keyring.json` 與 `ledger.db` 放在一起。

- 救援碼只在產生時回傳一次，不寫成檔案。
- 改金鑰一件做完才做下一件（`LedgerVault.keyChanges`），後一件從前一件的結果改起；讀寫 keyring 與換帳本的檔案也一次一件。
- keyring 先寫成 `.new` 再改名覆蓋，並把資料夾也寫進磁碟，斷電後留下的不是舊的就是新的。
- **還原**（`restore`）：先寫到暫存資料庫並通過完整性檢查，照片寫到 `files.restore/`；再寫好新的 `keyring.json.new`、換上資料庫、換入照片，最後才把 keyring 改名就位。
- **下次打開時**（`_settle`）依留下的檔案收尾。任何一步之間當機，都開得回一本完整、照片也屬於它的帳本。

## 備份

格式現在是 v6，讀得懂 v3 以後的每一版。整份規格與不靠 App 的讀法在[備份檔的格式](../../docs/architecture/backup-format.md)。

**標頭刻意不加密**：選金鑰、還原前列出時間與筆數、背景工作沒有金鑰也要整理資料夾，都要在拿到金鑰之前讀。拿到檔案的人看得到什麼寫在[隱私權政策](../../docs/privacy.md#資料存在哪裡)。每一版的欄位固定，多一個少一個都拒絕。

**寫出**：

- 用 `readPaged` 在背景一次讀一頁，分塊、壓縮、加密、寫出再讀下一頁，所以同時只有一頁在記憶體，也[不擋存檔](../storage/README.md#邊存檔邊備份)。
- `LedgerBackup.writeAll` 讀一次帳本寫出多個檔案（`BackupTarget`），各用自己的標頭加密、各帶各的照片。`filesLater` 的檔先只記照片的檔名與長度，照片由送出的人接在後面（Android 的 `BackupParcel.kt`，不需金鑰）。
- 標頭的筆數與實際寫出的不同就不寫出。寫好後 `LedgerBackup.verify` 整份讀回。
- 每一塊的 AAD 綁定標頭雜湊與塊的順序：換塊、刪塊、截斷、改標頭都會被拒絕。讀寫用同一個區塊上限（`maxFrame`），寫得出來的一定讀得回來。
- 只要標頭時用 `LedgerBackup.headerOf`，先讀 12 個位元組算出標頭多長，再剛好讀那麼多。

**還原**：

- 解密、解壓、逐筆檢查、寫入都在背景，一塊一個交易；同時只有一塊在記憶體。`accept` 逐筆檢查，會送到背景 isolate，所以必須可以傳送。
- App 讀不懂的一筆會讓還原失敗，不會換上一本打不開的帳；layout 比這版新的也拒絕。
- 有一塊壞掉就拒絕；問過使用者後以 `salvage: true` 重來，少了什麼在回傳的 `BackupLoss`。標頭讀不出來就用備用副本，一筆都救不回時仍然拒絕。
- 錯誤一律是 `BackupProblem`：格式錯、版本較新、驗證失敗、目標非空、內容無效。

`test/ledger_backup/fixtures/` 留著舊版寫的備份，每次都拿來讀。

## 對外入口

| 入口 | 內容 |
| --- | --- |
| `backup_security.dart` | keyring、`PasswordKdf`、`PasswordPolicy`、救援碼、`DeviceKeyWrapper` |
| `ledger_vault.dart` | 建立、解鎖、`restore`、`resetKeys`、`OpenVault.changeKeys`（一次改一件）、`TakeTurns` |
| `ledger_backup.dart` | 備份的寫出、檢查與還原 |
| `take_turns.dart` | `TakeTurns`，不碰檔案（沒有 `dart:ffi`），網頁預覽也能用 |
