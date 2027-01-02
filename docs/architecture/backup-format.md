# 備份檔的格式

> 一份 `.etbk` 裡有什麼、怎麼打開，寫給不靠這個 App 也要讀得出來的人。現成的程式是 `tooling/backup_reader/read_backup.py`，只需要 Python 3。

## 沒有 App 時怎麼讀

```bash
python3 tooling/backup_reader/read_backup.py 記帳本.etbk out/
```

它會問救援碼（`ETR1-` 開頭）或備份密碼，把全部資料寫成 `records.json`、紀錄另寫成 `entries.csv`（試算表打得開，金額照各帳戶的幣別，旁邊寫著幣別）、收據照片寫成圖檔。壞掉的部分略過並說出來，其餘照讀。用備份密碼打開另需 `cryptography` 套件（Argon2id），用救援碼不用。寫出的檔案沒有加密，用完請刪掉。

它的測試（`test_read_backup.py`）讀每個版本留下的備份，CI 每次都跑，所以格式改了這支程式一定跟著改。

## 檔案

開頭 8 個位元組是 `ETV2BK3\n`。接著是一格一格的內容，每格前面 4 個位元組（大端序）是它的長度，一格最大 64 MiB，整份最大 4 GiB。

| 順序 | 內容 | 加密 |
| --- | --- | --- |
| 第 0 格 | 標頭（JSON） | 沒有 |
| 第 1 格起 | 紀錄，每格最多 1,000 筆 | 有 |
| 最後一個加密的格 | 總數：幾格、幾筆、有哪些照片、各多長 | 有 |
| 再一格 | 標頭的備用副本，和第 0 格一字不差 | 沒有 |
| 其餘每格 | 一張收據照片，依總數那一格列的順序；照片在送出前就不見的話，這一格長度是 0 | 照片自己的加密 |

加密的格是 AES-256-GCM：12 位元組 nonce、密文、16 位元組驗證碼。關聯資料（AAD）是 `ETV2BK/3/`、標頭那一格的 SHA-256（32 位元組）、這一格是第幾格（4 位元組，大端序），所以格子不能對調、拿掉或搬到別份備份。解開後是 gzip 壓過的 JSON：

- `{"type":"rows","items":[[種類, id, 內容],…]}`：內容是那筆資料的 JSON 文字，種類如 `entry`（紀錄）、`account`、`category`、`budget`、`recurring`、`goal`、`receipt`。金額是帳戶幣別的最小單位：美元的 `1234` 是 12.34，TWD、JPY、KRW 沒有小數；帳戶沒寫 `currency` 就是 TWD。轉帳的 `received` 是收到的金額，用轉入帳戶的幣別。
- `{"type":"end","chunks":…,"rows":…,"files":[[檔名, 長度],…]}`

## 鑰匙

標頭的 `keyring` 是一段 JSON 文字，裡面每把鑰匙都用另一把包著：`nonce` 與 `box`（密文接驗證碼）是 base64，關聯資料是 `ExpenseTracker-keyring/1/<keyring 的 id>/<用途>`。

1. **主鑰匙**：用救援碼打開 `recovery`（用途 `recovery`），或用備份密碼打開 `passphrase`（用途 `passphrase`）。
   - 救援碼拿掉 `ETR1`、空白與 `-` 之後是 56 個 Crockford base32 字（O 當 0，I、L 當 1），共 35 個位元組：前 32 個就是鑰匙，後 3 個是它的 SHA-256 開頭，用來檢查打錯。
   - 備份密碼先做 Unicode NFC，再用 Argon2id 算出 32 個位元組；鹽在 `salt`，參數寫在 `kdf`（例如 `argon2id-v19-m65536-t2-p1-k32`：64 MiB、2 次、1 線）。
2. **備份鑰匙**：主鑰匙打開 `backupKeys` 裡 `epoch` 等於標頭 `backupEpoch` 的那一把，用途是 `backup:<epoch>`。解加密的格用它。
3. **照片的鑰匙**：主鑰匙打開 `database`（用途 `database`），再用 HKDF-SHA256 算出 32 個位元組，鹽是 `ExpenseTracker file box`、info 是 `receipts`。照片開頭 6 個位元組是 `ETFB1\n`，之後是 nonce、密文、驗證碼；關聯資料是 `ETFB1\n` 接檔名。

## 標頭

| 欄位 | 是什麼 |
| --- | --- |
| `format`、`version` | `ExpenseTracker-backup`；格式版本，現在是 6 |
| `backupId` | 這份備份的代碼，`~` 後面是帳本的歷史 |
| `createdAt` | 什麼時候寫的（UTC） |
| `keyring`、`backupEpoch` | 上面說的鑰匙，與用哪一把 |
| `revision`、`rows` | 帳本改過幾次、這份有幾筆 |
| `book`、`layout` | 帳本與資料庫的版本 |

## 舊的版本

| 版本 | 和現在的差別 |
| --- | --- |
| 5 | 照片也放在加密的格裡（`{"type":"file","name":…,"data":…,"more":…}`，`data` 是 base64，大的分成幾段，`more` 表示還沒完），在總數那一格之前；`files` 是張數；沒有標頭的備用副本 |
| 4 | 同 5，標頭沒有 `book` 與 `layout` |
| 3 | 同 4，`keyring` 還帶著 App 密碼那一把（`password`，用途 `password`，參數寫在 keyring 的 `kdf`） |

App 讀得懂 3 以後的每一版，讀法只增不減（[格式與升級](storage.md#格式與升級)）。

## 壞掉時

- 一格壞了，只少那一格的紀錄；App 會說備份有損壞，按「還原其餘的」就把讀得出來的還原，並說少了幾筆。
- 一格的長度壞了，或從某處起整片是零（沒抄完的檔案），後面的都找不到：還原到那裡為止。
- 照片壞了不擋還原，還原後說少了幾張。
- 標頭壞了用備用副本。兩份都壞了就打不開，因為沒有別的地方記著鑰匙。
- 檔案最前面 12 個位元組（開頭與第一格的長度）沒有備用的：壞了的話 App 打不開，`read_backup.py` 靠標頭的開頭字樣找到它，接著讀。
- 還原時帳戶那一格不見了的話，它的紀錄移到「找不到的帳戶」，金額還看得到。
