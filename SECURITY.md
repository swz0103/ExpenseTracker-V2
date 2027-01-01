# 安全政策

「Extra 記帳」處理個人財務資料。發現安全問題請私下回報，不要開公開的 issue。

## 怎麼回報

到本儲存庫的 Security 分頁，按「Report a vulnerability」（GitHub 私人弱點回報）。請寫：

- 哪個版本：「設定 › 關於」顯示的版本與建置編號。
- 怎麼重現，會造成什麼後果，例如帳本內容外洩、備份被讀出、更新檔被替換。
- 手邊有的紀錄或截圖；真實的金額與名稱請先遮掉。

維護者 `@swz0103` 一個人維護，盡量在一週內回覆。確認後修好、發新版，再公開說明並致謝；不想具名請先說。

## 範圍

| 在範圍內 | 不在範圍內 |
| --- | --- |
| 帳本加密、解鎖、備份與還原、更新檔的下載與安裝 | 已被取得 root 的手機 |
| 發行流程：簽章金鑰、GitHub Releases 上的檔案 | 使用者自己選來放備份的地方 |

要擋誰、靠什麼擋、已知擋不住什麼，寫在[安全模型](docs/architecture/security-model.md)。

## 支援的版本

只有 GitHub Releases 上最新的版本會收到修正；App 會提示更新。

## 驗證下載的 APK

0.22.0 之後發布的 APK 都附有建置來源證明（GitHub attestation）；0.22.0 與更早的版本沒有。用 [GitHub CLI](https://cli.github.com/) 可以確認它由本儲存庫的發行流程建置與簽章，把版號換成你下載的那一版：

```bash
gh attestation verify ExpenseTracker-<版號>.apk --repo swz0103/ExpenseTracker-V2
```

證明綁的是檔案內容，檔名不影響。也可以和 release 說明裡的 SHA-256 比對。
