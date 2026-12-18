# 參與開發

這是個人專案，歡迎回報問題與提出修改。開始前請先讀 [docs/development.md](docs/development.md)（環境與指令）與 [docs/conventions.md](docs/conventions.md)（寫法規範）。

## 流程

1. 先開 issue 說明要改什麼（小修正可以直接開 PR）。
2. **一個工作包一個 PR**：一個 PR 只做一個工作包（或一個主題），不夾帶無關的整理，也不把多個工作包累積在同一個長期分支上一次合併；這樣每個 PR 審得完、出問題時退得回。
3. 在 `apps/expense_tracker` 跑 `flutter analyze` 與 `flutter test`；改到 `packages/`、`modules/`、`infrastructure/` 的，在那個資料夾跑 analyze 與測試（純 Dart 用 `dart`，有畫面的用 `flutter`）。也可以在根目錄一次跑：`pwsh ./tooling/run-host-checks.ps1 -Package all`。
4. 在根目錄跑規則檢查器：`dart run tooling/rules/bin/check.dart`；改到文件跑 `python3 tooling/docs/check_docs.py`；改到變異測試錨點所在的行跑 `python3 tooling/mutation/test_mutate.py`。
5. 使用者看得到的變更寫進 `docs/CHANGELOG.md` 的「未發布」段；改到行為時同步更新相關的 `docs/*.md` 與 README。

## 規則檢查器與基線

- `tooling/rules` 檢查架構規則，現有的違規記在 `baseline.json`，只准變少：新增違規會失敗，改善了也要用 `--update` 更新基線。不要用 `--allow-growth`；真的要用時，commit 訊息要有 `Baseline-Change: <原因>`，否則 PR 的 `baseline-protection` 檢查會失敗（覆蓋率門檻、變異分數與未覆蓋清單也一樣，只准收緊）。
- 每件事只能有一個來源（登記在 `tooling/rules/owners.yaml`）：新增一個來源就登記進去，不要留下重複的實作或轉接的殼。
- 純計算放 `packages/`（不碰 Flutter、不讀時鐘、不做 I/O）；一個功能的頁面與計算放 `modules/` 的模組（模組之間不互相依賴）；App 只負責組合。各套件做什麼見 [docs/README.md](docs/README.md#每個套件的-readme)。
- 決定為什麼這樣做：大的在 ADR，逐條的在 [docs/decisions.md](docs/decisions.md)；程式註解提到「D 編號」時指的是那裡。

## 受保護的測試

- `apps/expense_tracker/test/baseline/` 記錄「現在是對的」行為，不能改。若某個測試失敗是因為舊行為本來就是錯的，PR 要說明，並在 commit 訊息加一行 `Baseline-Change: <原因>`，等維護者同意。
- `apps/expense_tracker/test/known_defects/` 是已知錯誤的測試，修好一個就取消它的略過，並把它從 `STATUS.md` 的表移到「fixed in」。

## 提交

- 訊息用英文，說明做了什麼與為什麼；程式與註解用英文，畫面上的文字用繁體中文。
- 要發布的 PR 照 [docs/development.md](docs/development.md#發版) 的發版清單：升版號、`whats_new.txt` 與版號一起改、把 CHANGELOG 的「未發布」段改成這一版（見 [ADR-0011](docs/adr/0011-version-numbers.md)）。
- GitHub Actions 一律用完整的 commit SHA 固定版本，不加第三方的 action。
- 不要提交金鑰與密碼：簽章金鑰只放在 GitHub 的 secret（簽章工作在 Environment `release-signing` 執行），本機的 `android/key.properties` 不進版控。

## 安全問題

請不要公開回報，見 [SECURITY.md](SECURITY.md)。
