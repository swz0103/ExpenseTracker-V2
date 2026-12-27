# 撰寫規範

> 改程式、加功能、寫測試、寫文件、提交與發版的規則。照這份做，測試會擋下大部分偏離的地方；擋不下的寫在「靠人守」。

## 一、加一個功能的步驟

| 步驟 | 做什麼 | 規則來源 |
| --- | --- | --- |
| 1 | 決定放哪：屬於某個功能就放 `features/<功能>/`，所有功能都要用的才放 `core/` | [architecture.md](architecture.md#app-內部分層) |
| 2 | 資料與規則寫在 `model/`（不碰畫面），表單寫在 `forms/`，頁面寫在 `ui/` | `layers_test` |
| 3 | 純計算（不需要帳本狀態）放 `packages/domain`，App 只呼叫 | [architecture.md](architecture.md#模組) |
| 4 | 新頁面：在 `core/navigation/nav.dart` 加一個 `AppRoute`，`app/shell.dart` 對應頁面；一次性的整頁工作（排序、匯入）用 `openFullScreen` | `layers_test` |
| 5 | 畫面只用設計系統：`AppColors`、`TextSize`、`solidButton`／`wordButton`、components 元件 | [design.md](design.md)、`app_design_syntax_test` |
| 6 | 頁面加進 `test/support/places.dart`，版面、無障礙、截圖就會涵蓋它 | — |
| 7 | 寫測試（見第三節），跑全部測試 | — |
| 8 | 更新文件（見第四節）、版號與 `whats_new.txt`（見第五節） | — |

## 二、程式

### 放哪裡

- 依賴只能往下：`app/` → `features/` → `core/` → 套件（`packages/`、`infrastructure/`）。
- 功能可以用別的功能的 `model/` 與 `forms/`（例如開它的表單），不能用它的 `ui/`；功能之間不能互相需要。需要同一個東西的兩個功能，把它搬到 `core/`。
- `core/` 分成幾個部分，各自只能用表上允許的部分（[architecture.md](architecture.md#app-內部分層)）。部分與資料夾名稱集中在 `apps/expense_tracker/test/support/layout.dart`，改名只改那裡。
- 搬檔案用 `python3 tool/move.py 舊路徑=新路徑`（在 `apps/expense_tracker` 下執行），它會改好所有 import。

### 錯誤

- 每個 `catch` 做三件事之一：用 `ErrorLog.instance.record('做什麼', error)` 記下、重新拋出，或在區塊第一行用註解說明為何什麼都不用做（`error_rules_test`）。
- 不把例外原樣放進給人看的訊息；要附上原因時用 `ErrorLog.describe(error)`，它去掉路徑、引號內的字和數字。
- 錯誤的文字不夾帶帳本資料（`error_rules_test`）。規則掃 App、各模組、`packages/`、`infrastructure/` 的 `lib`。「保留文字的型別」指 `ErrorLog.describe` 保留的那些、`_ownPackages` 的，以及原始碼裡在它們、`AppFault`、`Error` 底下的所有類別（不論名稱）。它檢查的是：
  - 建構任何 `…Error(`（含 `completeError(`）、`Future.error(`、保留文字的型別，以及 `throw '…'` 時：字串裡的 `$x`、`${…}`，和字串用 `+` 接上別的東西；`r'…'` 不算。
  - `…Error(` 與「文字來自建構參數」的保留型別（SDK 等原始碼外的型別、`CarriedFault`、`toString` 放進 `String`/`Object` 欄位的型別，如 `DriveException`）的每個參數，都要是固定的：字串字面值、數字、`true/false/null`、列舉值或其 `.name`、`.length`、`.runtimeType`、兩個字串的二選一、`ErrorLog.describe(…)`、接住的錯誤本身（`error`、`cause`、`e`、`err`，`…Error(` 除外），或同樣固定的建構；建構子自己的參數與 pattern 不算。
  - `completeError(…)` 與 `Future.error(…)` 的第一個參數（錯誤本身；後面的堆疊不看）同上檢查。
  - 「接住的錯誤」是靠名稱認的：規則不讀型別，所以 `error`、`cause`、`e`、`err` 這四個名稱只能用在 `catch` 接住的錯誤，不要拿來裝字串。`…Error(` 是用文字建構的，傳給它的這四個名稱一樣當成文字檢查（例如 `StateError(error)` 會被抓到）。
  - `throw 變數;` 與 `throw (變數);`。
  - `record(step, '…')`：第二個參數是字串字面值時，同上檢查（`describe` 會原樣保留 `String`）。
  - 保留型別 `toString` 裡的 `$欄位`：要是數字、布林、列舉、列舉名稱或保留型別。
  - 其餘在那一行或上方的註解寫 `// Exception to error data: <原因>`。規則看不到變數裡裝的是什麼（例如 `record(step, message)` 的 `message`），這類由程式審查把關。
- `record` 第三個參數是堆疊（`catch (error, stack)`）；沒給時用 `Error` 自己的堆疊，再沒有就記下呼叫 `record` 的位置。堆疊只留程式的函式名與原始檔行號，上限是 `ErrorLog.maxFrames`、`ErrorLog.maxStackChars`。
- `record` 不做檔案工作：先留在記憶體，最多 `ErrorLog.flushDelay` 後一批寫入（離開 App、發生未處理錯誤時立刻寫）。同一個錯誤連續發生只記一筆加次數。
- 預期中的失敗不用例外：回傳 sealed 的結果型別（例如 `ScanOutcome`、`UpdateStatus`），由 `core/messages` 轉成給人看的話。
- 沒人接住的錯誤由 `UnhandledErrors` 統一處理：開發與測試照樣顯示；正式版記下後用一則提示告訴使用者（最多每 `UnhandledErrors.noteGap` 一次）。
- 失敗後照常繼續的步驟（讀不到設定用預設值、快取重抓）也要記下，名稱放在 `ErrorSteps`。

### 大小與拆分

大小是參考，不是上限：拆的標準是每一份只做一件事、讀得懂，不是湊行數。超過時依職責拆，或寫明為什麼一份比較好。

| 參考值 | 誰數 | 超過時 |
| --- | --- | --- |
| 檔案 600 行 | App 的 `lib/src`：`layers_test`（`Layout.fileGuide`） | 在檔案最上方寫 `// Exception to file length: <原因>`；寫了原因的檔案記在 `layers_test` 的上限表，不能再變長，變短就要調低 |
| 函式 80 行（從簽名到右大括號） | 任何 `lib/`：規則 D3（`tooling/rules`） | 在函式上方寫 `// Exception to function length: <原因>`；導入時已超過的記在 `tooling/rules/baseline.json`，只准變少 |

- 一個函式庫就是一個檔案：`part` 不准用（規則 D2），所以沒有另外的函式庫長度。
- 基線和其他規則一樣是「每個檔案幾個」，不是記哪個函式、多長：已列入基線的長函式再變長、或在同一檔案裡換成另一個長函式，規則都看不出來；把長函式搬到新檔案時，新檔案也要記進基線。
- 所以改到基線裡的檔案時，順手把碰到的長函式拆短或寫明例外，不要讓它再長；審查時看 diff 裡的函式長度。
- 拆的方式：計算移到 `model/`（純 Dart、各有測試）；畫面依區塊拆成有公開建構參數的元件，放在一般函式庫。區塊要讀寫表單時透過介面（例：`ComposeActions`）。

### 規則的例外

- 規則測試不列檔名。破例寫在程式旁：在那一行或它上方的註解寫 `// Exception to <規則>: <原因>`；整個檔案的例外寫在檔案最上方的註解。
- 規則名稱：`error words`、`error data`、`glossary`、`sentence ends`、`shared words`、`words on a fill`、`amounts with their currency`、`ledger words`、`undo rule`、`the radius scale`、`motion`、`the motion scale`、`web bits`、`models take what they use`、`file length`、`function length`。
- 動畫時間用 `Motion` 的標準值（Material 3：`short2` 100 ms 到 `extraLong1` 700 ms），一律經 `Motion.of(context, …)`，伸縮用 `MotionSize`；減少動態效果開啟時不動。停留時間（例如提示訊息多久消失）不是動畫，要標註例外，不可歸零。
- 定義所在的檔案（例如日期格式在 `packages/design/lib/display/date.dart`、時間在 `core/time/`）本來就是規則的一部分，不算例外。

### 命名與註解

- 名稱用業界通用詞，不自創：依序查 Dart／Flutter、Android 官方、DDD（Evans）、PoEAA（Fowler）、會計與證券用語。名稱說它是什麼，不說怎麼做；不用縮寫（`Id`、`Json`、`Csv` 除外）；同一概念程式、資料夾、檔名同一個詞。改名用 `tool/reroute.py`（依分析器錯誤改寫呼叫處）或 `tool/move.py`，不用文字取代。
- 檔名後綴：`_page` 整頁、`_sheet` 底部面板、`_dialog` 中央面板、`_section` 頁面一段、`_form` 表單狀態（不含畫面）、`_editor` 編輯表單畫面、`_card`／`_tile` 清單一項、`_repository` 擁有狀態、`_service` 只讀計算、`_commands` 寫入指令、`_adapter` 平台轉接、`_data_source` 資料實際存放處。
- 檔名小寫底線，名稱說明內容（`loan_blocks.dart`），不用 `_2`、`utils`、`helpers`。
- 公開的類別、函式都有 `///` 文件註解，用英文寫「它是什麼、什麼時候用」；畫面上的中文字直接寫在註解裡對照（例：`/// 定期交易: …`）。
- 註解說「為什麼」，不重述程式在做什麼。
- 畫面文字用繁體中文，短、不重複；同一件事全 App 同一個說法：用詞表在 `test/rules/glossary_rules_test.dart`（例如刪除的紀錄一律叫「最近刪除」，不叫回收區或垃圾桶；雲端硬碟自己的垃圾桶照 Google 的叫法）。
- 畫面的中文字串放在各自的用詞檔（App 的 `core/messages`、模組的 `lib/src/model/words.dart`），不寫在 widget 裡（規則 B9，基線只准變少）。

### 畫面

- 顏色、字級、按鈕只從設計系統 `packages/design` 拿，頁面裡不寫色碼、字級數字、`styleFrom`（`app_syntax_test`、`app_design_syntax_test` 讀語法樹檢查，註解與字串不會誤判）。
- 短標籤用 `OneLine`（放不下先縮到 75%，再放不下以…結尾；大字級改成換行；數字如 −1,390 大字級時先縮到六成再換行），不讓它斷成兩行（版面測試檢查 12 字以內的文字）。列裡的名稱與說明用 `WholeText`，不要自己寫 `maxLines: 1` 加省略號：大字級時名稱被截成「飲…」就是錯（版面測試的 `cutShort`，A11Y-01）。
- 有標題的頁面用 `HeadedList`，標題固定、內容捲動；內容放得下時不能拖動。

## 三、測試

| 放哪 | 測什麼 |
| --- | --- |
| `test/<lib/src 底下的路徑>/<檔名>_test.dart` | 只測一個檔：`lib/src/core/time/app_clock.dart` 的測試是 `test/core/time/app_clock_test.dart` |
| `test/scenarios/` | 跨好幾個檔的情境：帳本、各功能的流程 |
| `test/rules/` | 全 App 的規則：分層、設計系統、版面、無障礙、用詞、錯誤、備份規則 |
| `test/support/` | 測試共用的工具與假物件（`places.dart`、`layout.dart`…） |
| `test/perf/` | 效能門檻與基準 |
| 各套件的 `test/` | 套件的規則與格式 |

- 修 bug 先寫一個會重現它的測試，確認在舊程式上失敗、修正後通過。
- 按按鈕、分頁、選項一律用 `packages/design/lib/keys.dart` 的 `Keys`（`find.byKey(Keys.save)`）；新的可按元件要測就先加一個 key。`find.text` 只用來確認畫面文字，或點帳本裡的資料本身（某筆紀錄、某個帳戶）（`test_rules_test` 檢查）。
- 版面、無障礙、對比測試自動涵蓋 `places.dart` 裡的每一頁：新頁面一定要加進去。
- 不跳過、不停用測試來讓 CI 變綠。

## 四、文件

### 每份文件的用途

| 文件 | 寫什麼 | 什麼時候改 |
| --- | --- | --- |
| [README（根目錄）](../README.md) | App 介紹、安裝 | 功能大改時 |
| [product.md](product.md) | App 能做什麼（給使用者看） | 新增或拿掉功能時 |
| [architecture.md](architecture.md) 與 `docs/architecture/` | 總覽：模組、分層、守住規則的測試；細節頁：模組、帳本、匯入、資料與備份 | 結構、依賴規則或資料流改變時 |
| [design.md](design.md) 與 `docs/design/` | 設計系統；細節頁：每一頁的規則和理由 | 加 token、元件，或改了某一頁的規則時 |
| [conventions.md](conventions.md) | 本文件 | 規則改變時 |
| [development.md](development.md) | 開發、測試、CI、發版 | 工具或流程改變時 |
| [android.md](android.md) 與 `docs/android/` | 建置與發布；細節頁：手機上的功能、備份與還原 | 改 Kotlin、權限、Google 設定、發布流程時 |
| [CHANGELOG.md](CHANGELOG.md) 與 `docs/changelog/` | 每版改了什麼；寫得長的那一版，細節另存一檔 | 每個版本 |
| [acceptance.md](acceptance.md) | 要在手機上確認的事，依功能分 | 畫面或手機行為改變時；驗收完打勾 |
| [roadmap.md](roadmap.md) | 現況數字、待辦、已知限制、刻意不做 | 發現或解決時；做完的移到 CHANGELOG |
| [adr/](adr/) | 重大決策的理由 | 做出新的取捨時加一篇，不改舊的結論 |
| [decisions.md](decisions.md) | 每個決策（D 編號）的日期、決定與一句理由 | 做出決策時 |
| 各模組 README | 模組做什麼、對外入口、不做什麼 | 改模組的公開行為時 |

### 寫法

- 開頭一行 `>` 摘要：這份文件回答什麼問題。
- 摘要的長度不設上限，寫清楚比壓短重要。
- 能用表格就用表格，能用條列就不寫長段落；一段不超過三句。一段、一個條列項或一格表格最多 400 字，太長就拆成條列。
- 提到檔案或測試時寫成反引號裡的 repo 路徑（`docs/architecture.md`、`layers_test`），它必須存在；舉例用的路徑寫成 `<名稱>` 的樣子（`modules/<名稱>/lib/`）。
- 提到決策時連到決策紀錄：`[D142](decisions.md#d142)`；不寫審查的編號（評審幾、R 幾），把理由本身寫出來（`tooling/docs/check_docs.py` 擋下 docs/ 與各 README 裡的這類編號；CHANGELOG 與 `docs/changelog/` 例外）。
- 以上（摘要、相對連結與 `#` 標題、反引號裡的路徑、段落長度）由 `tooling/docs/check_docs.py` 檢查（摘要不查 ADR，段落長度不查 CHANGELOG 與 `docs/changelog/`）；只改文件的 PR 也會跑（`.github/workflows/docs.yml`）。
- 寫現在的狀態，不寫歷史；歷史在 CHANGELOG、ADR 與 git。
- 同一件事只寫在一個地方，其他地方連結過去。
- 提到程式時寫檔名或識別字（`HeadedList`），不貼大段程式碼。

### ADR

- 檔名 `adr/NNNN-主題.md`，內容：狀態與日期、背景、決策、後果。
- 決策改變時加新的 ADR，在舊的狀態列寫「由 ADR-NNNN 取代」，不改寫舊的結論；只有一部分改變時寫「部分由 …（新的 ADR、決策或現況頁）取代（日期）：哪一節」。
- 整篇都已被取代或做完、只剩歷史的 ADR 刪掉，現況寫在 architecture.md。

## 五、提交與發版

- 版號 `主.次.修`，三碼各在什麼時候變見 [ADR-0011](adr/0011-version-numbers.md)：第一碼是舊版 App 讀不了新資料或有人被留在後面（1.0 前固定 0），第二碼是使用者看得到新的或不一樣的東西，第三碼是看不到刻意的改變（修 bug、效能）。要發布時才升版：PR 可以不升，合併後不發布，等下一個升版的 PR 一起發；一次發布只升一次；升了某一碼，後面歸零；只升不降。
- 使用者看得到的改變，在同一個 PR 寫進 CHANGELOG 的「未發布」段；發布時它成為這一版的一節。
- 每個版本：`pubspec.yaml` 版號、`whats_new.txt`（三行以內，給使用者看）、CHANGELOG 一節；發行前升級套件一次並記在 [development.md](development.md#套件升級)。
- commit 訊息用英文：第一行說做了什麼，空一行後條列重點。
- 一個 PR 一件事（一批回饋或一次整理）；PR 說明列出改了什麼、怎麼驗證。
- 合併到 main 後 CI 自動建置、簽章、發布；App 內更新會讀到新版。
- 發布到 main 後，CI 自動為新版本打標籤 `v<版本>`，打在該版第一次發布的組建上，之後不移動；GitHub 上保留最近 5 個 release，標籤都保留（`android.yml`，見 [android.md](android.md#下載安裝檔)）。
- 每個次版號留一份它寫出的帳本與備份：`MAKE_FIXTURES=1 flutter test test/scenarios/ledger/persistence/old_books_test.dart`，產生的檔案進版控後不再改（[ADR-0010](adr/0010-data-that-lasts.md)）。少了這一份，`old_books_test` 失敗。
