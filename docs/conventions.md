# 撰寫規範

> 加功能、寫程式、寫測試、寫文件與提交的規則，以及為什麼。大部分有測試擋著，名稱寫在規則後面。

## 加一個功能

1. 決定放哪：一個功能的頁面與計算放 `modules/<名稱>`（[怎麼加一個模組](architecture/modules.md#加一個模組)），或放 App 的 `features/<功能>/`；所有功能都要用的才放 `core/`。
2. 純計算不碰畫面、時鐘與檔案；不需要帳本的放 `packages/domain`。
3. 新頁面在 `core/navigation/nav.dart` 加一個 `AppRoute`，由 `app/shell.dart` 對應；加進 `test/support/places.dart`，版面、無障礙與截圖就會涵蓋它。
4. 畫面只用設計系統的顏色、字級與元件（[design.md](design.md)）。
5. 寫測試，更新相關文件，在 CHANGELOG 的「未發布」段寫一句。

## 程式

### 放哪裡

- 依賴只能往下：`app/` → `features/` → `core/` → 套件。功能之間不能互相需要；兩個功能要同一個東西，就搬到 `core/`（`layers_test`）。
- 功能可以打開別的功能的 `forms/`，不能用它的 `ui/`。
- 每件事只有一個來源，登記在 `tooling/rules/owners.yaml`。不留重複的實作或只負責轉接的殼。
- 一個函式庫就是一個檔案，不用 `part`。搬檔案用 `tool/move.py`，它會改好所有 import。

### 錯誤

- 每個 `catch` 做三件事之一：用 `ErrorLog.instance.record(ErrorSteps.…, error, stack)` 記下、重新拋出，或在第一行註解說明為何什麼都不用做。
- 給人看的訊息不放原始例外，也不夾帶帳本資料；要附上原因用 `ErrorLog.describe(error)`，它去掉路徑、引號內的字和數字。檢查的細節寫在 `error_rules_test` 的檔頭。
- `error`、`cause`、`e`、`err` 這四個名稱只給 `catch` 接住的錯誤用：檢查靠名稱認它們。
- 預期中的失敗不用例外：回傳 sealed 的結果型別（例如 `ScanOutcome`），由 `core/messages` 轉成給人看的話。
- 失敗後照常繼續的步驟也要記下。沒人接住的錯誤由 `UnhandledErrors` 統一記下並提示。

### 大小

每一份只做一件事、讀得懂，比行數重要。檔案超過 600 行、函式超過 80 行時，依職責拆開，或在上方寫明為什麼一份比較好：`// Exception to file length: <原因>`、`// Exception to function length: <原因>`。寫了原因的檔案不能再變長。

規則檢查器只數「每個檔案有幾個」，看不出已列入基線的長函式又變長。改到它時順手拆短，審查時看 diff。

### 規則的例外

例外寫在程式旁，不列在測試裡：在那一行或上方寫 `// Exception to <規則>: <原因>`，整個檔案的寫在檔頭。規則名稱照測試失敗時印出的那個。

### 命名與註解

- 名稱用業界通用詞，說它是什麼，不說怎麼做；不用縮寫（`Id`、`Json`、`Csv` 除外），不用 `_2`、`utils`、`helpers`。同一個概念在程式、資料夾、檔名用同一個詞。
- 檔名後綴：`_page` 整頁、`_sheet` 底部面板、`_section` 頁面一段、`_form` 表單狀態、`_editor` 編輯畫面、`_card`／`_tile` 清單一項、`_repository` 擁有狀態、`_service` 只讀計算、`_commands` 寫入、`_adapter` 平台轉接。
- 公開的類別與函式都有英文的 `///` 註解：是什麼、什麼時候用。註解說為什麼，不重述程式在做什麼。
- 畫面文字用繁體中文，短、不重複，放在用詞檔（App 的 `core/messages`、模組的 `lib/src/model/words.dart`），不寫在 widget 裡。同一件事全 App 同一個說法（`glossary_rules_test`）。

### 畫面

- 頁面裡不寫色碼、字級數字、`styleFrom`（`app_syntax_test`、`app_design_syntax_test`）。
- 短標籤用 `OneLine`，列裡的名稱與說明用 `WholeText`，不自己寫 `maxLines: 1` 加省略號：字放大時名稱被截掉就是錯。
- 有標題的頁面用 `HeadedList`：標題固定、內容捲動，放得下時不能拖動。
- 動畫時間用 `Motion` 的標準值，一律經 `Motion.of(context, …)`，減少動態效果開啟時不動。

## 測試

| 放哪 | 測什麼 |
| --- | --- |
| `test/<lib/src 底下的路徑>/<檔名>_test.dart` | 只測一個檔 |
| `test/scenarios/` | 跨好幾個檔的情境 |
| `test/rules/` | 全 App 的規則：分層、設計、版面、無障礙、用詞、錯誤 |
| `test/perf/` | 效能門檻與基準（`test/perf/thresholds.md`） |
| `test/baseline/` | 現在是對的行為，不能改 |
| `test/known_defects/` | 已知但還沒修的錯誤，修好就取消略過，並從 `STATUS.md` 刪掉那一列 |
| `test/support/` | 共用的工具與假物件 |

- 修錯誤先寫一個會重現它的測試，確認在舊程式上失敗、修正後通過。
- 按按鈕、分頁、選項用 `packages/design/lib/keys.dart` 的 `Keys`；`find.text` 只用來確認文字，或點帳本裡的資料本身（`test_rules_test`）。
- 期望值寫字面的數字，算式寫在註解，不用被測的程式去算。
- 不跳過、不停用測試來讓 CI 變綠。

## 文件

哪件事寫在哪一份，見[文件導覽](README.md)。改到行為、結構、權限或流程時，同一個 PR 改那一份。

- 開頭是 `# ` 標題與一行 `>` 摘要：這份文件回答什麼問題。
- 寫現在的狀態，不寫歷史；歷史在 CHANGELOG 與 git。
- 同一件事只寫在一個地方，其他地方連結過去。套件自己的事寫在它的 README，跨套件的事寫在 `docs/`。
- 能用表格就用表格，能條列就不寫長段落；一段、一個條列項或一格表格最多 400 字。
- 規則旁邊寫一句為什麼，不寫決策或審查的編號，也不寫 commit。
- 提到檔案、測試或程式時寫在反引號裡，它必須存在；舉例用的寫成 `<名稱>` 的樣子。
- 細到只有改那段程式的人才需要的，寫在程式的註解。

`tooling/docs/check_docs.py` 檢查連結、錨點、摘要、路徑、程式名稱與長度。

## 提交

- 一個 PR 一件事，說明列出改了什麼、怎麼驗證。
- commit 訊息用英文：第一行說做了什麼，空一行後說為什麼。
- 使用者看得到的改變，在同一個 PR 寫進 CHANGELOG 的「未發布」段。要發布時照[發布一版](release.md#發布一版)。
- 基線、覆蓋率下限與變異分數只准收緊。真的要放寬，commit 訊息加一行 `Baseline-Change: <原因>`，否則 `baseline-protection` 檢查會失敗。
- GitHub Actions 一律釘住完整的 commit SHA，不加第三方的 action。
- 這個倉庫是公開的，commit 的作者信箱用 GitHub 的 noreply 位址（`git config user.email`）。
- 不提交金鑰與密碼：簽章金鑰只在 GitHub 的 Secrets，本機的 `key.properties` 不進版控。
