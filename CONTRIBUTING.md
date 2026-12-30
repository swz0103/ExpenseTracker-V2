# 參與開發

這是個人專案，歡迎回報問題與提出修改。

1. **先開 issue** 說明要改什麼；小修正可以直接開 PR。安全問題請不要公開回報，見 [SECURITY.md](SECURITY.md)。
2. **裝好環境**，照[快速上手](docs/development.md#快速上手)跑起來。
3. **照規範寫**：[docs/conventions.md](docs/conventions.md)。畫面文字用繁體中文，程式、註解與 commit 訊息用英文。
4. **一個 PR 一件事**，不夾帶無關的整理。
5. **送出前跑過檢查**：

   ```bash
   cd apps/expense_tracker && flutter analyze && flutter test --exclude-tags timing
   ```

   ```bash
   dart run tooling/rules/bin/check.dart && python3 tooling/docs/check_docs.py
   ```

   改到 `packages/`、`modules/` 或 `infrastructure/` 的，也在那個資料夾跑 analyze 與測試；或在根目錄一次跑完：`pwsh ./tooling/run-host-checks.ps1 -Package all`。
6. 使用者看得到的改變，在 [docs/CHANGELOG.md](docs/CHANGELOG.md) 的「未發布」段寫一句。

提交的程式會以 [GPL-3.0](LICENSE) 與[附加許可](LICENSE-EXCEPTION.md)發布。
