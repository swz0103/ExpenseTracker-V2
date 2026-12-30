# tooling/rules：規則檢查器

> 用程式檢查「目標架構與規則」，現有的違規記在 `baseline.json`，只准變少，新增的一律擋下。

## 棘輪（ratchet）是什麼

每條規則數出每個檔案有幾處違規，和 `baseline.json` 比：

- 某檔違規比基線多、或基線沒有的檔出現違規：**失敗**（新增的違規）。
- 某檔違規比基線少：**也失敗**，要求更新基線（清單只准縮短，改善必須留下紀錄）。
- 完全相符：通過。

## 怎麼跑

```
dart pub get --enforce-lockfile            # 在 tooling/rules
dart test                                  # 規則本身的測試
dart run tooling/rules/bin/check.dart      # 在 repo 根目錄，檢查全部規則
dart run tooling/rules/bin/check.dart --rule B3-clock   # 只檢查一條
dart run tooling/rules/bin/check.dart --list            # 列出規則
```

## 怎麼更新基線

修掉違規之後：

```
dart run tooling/rules/bin/check.dart --update
```

`--update` 不會讓任何數字變大。真的要接受新增的違規（例如搬檔案造成的）才加
`--allow-growth`，並在 commit 訊息加一行 `Baseline-Change: <原因>`。PR 的
`baseline-protection` 檢查拿 PR 基底的 `baseline.json`、`tooling/coverage_floors.json`、
`tooling/mutation/baseline.json`、`tooling/architecture_checks/uncovered.txt`
比對：數字變大、門檻變低或清單多一行，沒有這一行就失敗。

路徑設定全部在 `lib/src/config.dart`；搬動程式碼時只改那一個檔案。
`owners.yaml` 是「單一來源」登記表（規則 B1）：每一項各自今天由誰負責、目標位置在哪、
狀態是 `owned`／`scattered`／`planned`。項數與各狀態的數目不寫在文件裡：
`tooling/architecture_checks/bin/status.dart` 每次 CI 量出來寫在摘要（連同 B9、D3 的基線總數），
`owners_test` 擋住在這裡再寫回一個會過時的項數。

## 規則一覽

| 規則 | 防止什麼 |
| --- | --- |
| `A2-feature-isolation` | 一個功能（`features/<X>`）引用另一個功能（`features/<Y>`）的檔案 |
| `A3-ui-no-data` | 功能的畫面碼直接引用 storage、vault、market，或 `app/android`、`core/ledger/persistence` |
| `A4-pure-calc` | `packages/core`、`packages/domain`、`packages/ledger/*`、模組的 `lib/calc` 與 `lib/model` 引用 Flutter、`dart:io`／`ui`／`ffi`，或讀時鐘、`Random` |
| `B2-number-format` | 在格式化層之外自己 `toStringAsFixed`、`int.parse` 等處理數字 |
| `B3-clock` | 在時間層與啟動點之外呼叫 `DateTime.now()`，或手寫 `padLeft(2, '0')` 補零 |
| `B4-calendar-by-hand` | 在 `packages/core/lib/time` 之外自己算日期：`DateTime.utc(d.year, d.month, d.day)` 取日、`DateTime.utc(y, m + 1, 0)` 月底、`DateTime.utc(y, m ± n)` 跨月、`year * 12` 月份差（改用 `dayOf`、`monthEnd`、`monthStart`／`monthStarts`、`monthIndex`）；手寫的 `BusinessDate(…)` 也算：`BusinessDate(d.year, d.month + 1, 1)` 跨月（任何日都算，它不會進位，十二月會丟例外，改用 `nextMonthStart`）、`BusinessDate(d.year, d.month, 1)` 月初（改用 `monthStart`）、第 0 日與帶日的跨年 |
| `B5-owned-values` | 有唯一負責者的值寫在負責者以外（清單在 `config.dart` 的 `ownedValues`：字型 `Nunito`、`APP_BUILD`、年份上限 9999、本國幣別代碼 `TWD`、原始碼與更新檔所在的倉庫網址） |
| `B7-status-words` | 狀態用詞（已逾期、超支、已賣光、已入帳、已略過、已結清…，清單在 `config.dart` 的 `statusWords`）寫在狀態呈現檔 `design_system/display/status.dart` 與其用詞 `packages/design/lib/words/status_words.dart` 以外 |
| `B9-text-literals` | 在功能與 `app/` 裡直接寫中文字串，而不是放進 `core/messages`、`packages/design/lib/words`（模組放進自己的 `lib/src/model/words.dart`） |
| `B10-group-digits` | 在顯示層（`design_system/display/`、`shown_amounts.dart`）以外用 `groupDigits(` 自己排數字，而不是用 `money`／`moneyIn`／`shares` |
| `D2-no-part` | 使用 `part`／`part of` 把一個函式庫拆成多個檔 |
| `D3-function-length` | 程式（任何 `lib/`）的函式、方法或建構子超過 80 行，旁邊又沒寫 `// Exception to function length: <原因>`（導入時已超過的記在基線，只准變少） |
| `D4-function-branches` | 程式（任何 `lib/`）的函式、方法或建構子有超過 30 條路：1 加上每個 `if`、迴圈、`catch`、`?:`、`&&`、`||`、`??`；一個 `switch` 不管幾個 case 都只算 1（那是對照表，長度由 D3 管） |
| `E1-catch-handled` | `catch` 之後既沒重拋、也沒記錄，把錯誤吞掉 |
| `E2-error-records` | 錯誤紀錄（`ErrorLog.instance.record`、`log.record`、模組的 `looks.record`）的標籤直接寫字串，而不是用 `ErrorSteps` 或模組自己的常數；或在 `catch` 裡記錄卻沒帶上 `catch (error, stack)` 的 stack |
| `C1-tests-exist` | core／domain 的檔案、`packages/ledger/*/lib` 的每個檔案、或某個功能，完全沒有對應的測試檔 |

每條規則的已知誤判寫在原始碼開頭的註解（`lib/src/rules/`）。
