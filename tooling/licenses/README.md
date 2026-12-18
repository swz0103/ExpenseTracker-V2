# tooling/licenses：套件授權檢查

> 每個 `pubspec.lock` 鎖定的 Dart 套件，讀它自己附的授權檔，對照允許清單；不在清單上或認不出來的授權讓 CI 失敗。

OSV 的授權欄對 pub 套件幾乎都是 UNKNOWN，等於沒檢查，所以改成讀套件本身。

## 怎麼跑

先對要檢查的鎖檔跑過 `pub get`（套件會在 pub cache 裡），再：

```
python3 tooling/licenses/check_licenses.py          # 失敗時列出每個問題
python3 tooling/licenses/check_licenses.py --list   # 列出每個套件與它的授權
python3 tooling/licenses/test_check_licenses.py     # 檢查本身的測試
```

- 只讀 `source: hosted` 的套件，版本是鎖檔裡的那一版，從 `$PUB_CACHE`（沒設時 `~/.pub-cache`）讀，不連網。
- SDK 帶的套件（`flutter`、`sky_engine`）和版本庫自己的（`source: path`）不讀：前者的授權隨引擎提供，後者是 GPL-3.0。
- Android 的 Gradle 程式庫不在這裡：它們的授權聲明由 `gradle-locks.yml` 寫出，`apps/expense_tracker/test/app/bundled_licenses_test.dart` 對照鎖檔檢查。

## 允許清單（`allowed.json`）

App 本身以 GPL-3.0 授權（附加許可見 `apps/expense_tracker/assets/licenses/LICENSE-EXCEPTION.md`），所以允許的是能併入 GPL-3.0 作品散布的授權：

| 授權 | 為什麼可以 |
| --- | --- |
| MIT、BSD-2-Clause、BSD-3-Clause、ISC、Zlib、Unlicense | 寬鬆授權，只要求保留版權聲明（App 的授權頁已列出） |
| Apache-2.0 | 與 GPL-3.0 相容（不相容的是 GPL-2.0） |
| MPL-2.0 | 預設允許以 GPL 等「次要授權」合併散布，只要該檔案不是標成「Incompatible With Secondary Licenses」 |

不在清單上、因此會失敗的：GPL-2.0（只限第 2 版，不能併入 GPL-3.0）、AGPL-3.0（多出網路服務的義務）、LGPL 與 GPL（要逐案確認版本與連結方式），以及任何認不出來的文字。

認不出來但讀過確定沒問題的，加在 `read_by_hand`，以「套件名 版本」為鍵，寫明讀出的授權與理由：

```json
"read_by_hand": {
  "some_package 1.2.3": {"licenses": ["MIT"], "why": "MIT 的文字，只是換了段落順序"}
}
```

版本升級後鍵就不符，要重讀一次。要放寬允許清單本身（例如加入 LGPL），先在 `docs/decisions.md` 記錄決定。
