# 文件導覽

> 要找什麼，看哪一份。

## 使用者

| 想知道 | 看 |
| --- | --- |
| App 能做什麼、目前沒有什麼、已知限制 | [product.md](product.md) |
| 資料存在哪、哪些功能連網、怎麼刪 | [privacy.md](privacy.md) |
| 每版改了什麼 | [CHANGELOG.md](CHANGELOG.md) |
| 不靠 App 怎麼打開備份 | [architecture/backup-format.md](architecture/backup-format.md) |
| 打開以後，每個欄位是什麼意思 | [architecture/records.md](architecture/records.md) |

## 開發者

| 想知道 | 看 |
| --- | --- |
| 本機怎麼跑、有哪些指令與工具、CI 做什麼 | [development.md](development.md) |
| 怎麼加功能、寫測試、寫文件、提交 | [conventions.md](conventions.md) |
| 程式怎麼分、各部分的細節 | [architecture.md](architecture.md) |
| 要擋誰、靠什麼擋、擋不住什麼 | [architecture/security-model.md](architecture/security-model.md) |
| Android 那一側：權限、更新、通知、小工具、解鎖 | [android.md](android.md) |
| 顏色、字級、元件、版面 | [design.md](design.md) |
| 某一頁為什麼長這樣 | [design/pages.md](design/pages.md) |

## 維護者

| 想知道 | 看 |
| --- | --- |
| 發版、簽章與金鑰、Google 的設定與規定、分支保護 | [release.md](release.md) |
| 發布了壞的版本、金鑰外洩、資料來源壞了怎麼辦；接手要有哪些東西 | [release.md](release.md#出事時) |
| 定 1.0.0 前每一輪在手機上看什麼 | [phone-checklist.md](phone-checklist.md) |

## 每個套件的 README

| 套件 | 是什麼 |
| --- | --- |
| [apps/expense_tracker](../apps/expense_tracker/README.md) | App 本身 |
| [packages/core](../packages/core/README.md) | 金額、匯率、日期、時鐘等共用的值型別 |
| [packages/domain](../packages/domain/README.md) | 記帳規則的純函式 |
| [packages/ledger/entries](../packages/ledger/entries/README.md) | 一筆紀錄是什麼、能不能寫進帳本 |
| [packages/ledger/accounts](../packages/ledger/accounts/README.md) | 帳戶、分類、信用卡出帳、貸款條件 |
| [packages/ledger/trade_costs](../packages/ledger/trade_costs/README.md) | 股票手續費、稅、交割 |
| [packages/design](../packages/design/README.md) | 設計系統 |
| [packages/shell](../packages/shell/README.md)、[packages/kernel](../packages/kernel/README.md) | 模組的擴充點，與模組看得到的帳本 |
| [infrastructure/storage](../infrastructure/storage/README.md) | 加密的帳本檔 |
| [infrastructure/vault](../infrastructure/vault/README.md) | 金鑰與加密備份 |
| [infrastructure/market](../infrastructure/market/README.md) | 收盤價與匯率的來源 |
| `modules/*` | 每個功能模組，列在[模組怎麼接上 App](architecture/modules.md#app-那一側) |
| [tooling/rules](../tooling/rules/README.md)、[tooling/mutation](../tooling/mutation/README.md)、[tooling/licenses](../tooling/licenses/README.md) | 架構規則、變異測試、套件授權的檢查 |
