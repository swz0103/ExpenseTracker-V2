# 文件導覽

> 要找什麼，看哪一份。只寫現況；歷史在 git 與 CHANGELOG。怎麼寫文件見 [conventions.md](conventions.md#四文件)。

| 想知道 | 看 |
| --- | --- |
| App 能做什麼、已知限制、刻意不做 | [product.md](product.md) |
| 模組、分層、帳本、資料流、備份、外部資料、由測試守住的規則 | [architecture.md](architecture.md) |
| 備份檔的格式，不靠 App 怎麼讀出來 | [architecture/backup-format.md](architecture/backup-format.md) |
| 顏色、字級、元件、版面規則 | [design.md](design.md) |
| 某一頁為什麼長這樣 | [design/pages.md](design/pages.md) |
| 怎麼加功能、命名、寫測試、寫文件、發版 | [conventions.md](conventions.md) |
| 本機開發、指令、工具、CI | [development.md](development.md) |
| Android 端、權限、Google 設定、簽章 | [android.md](android.md) |
| 資料存在哪、哪些功能連網送出什麼、怎麼刪（隱私權政策） | [privacy.md](privacy.md) |
| 每版改了什麼 | [CHANGELOG.md](CHANGELOG.md) |

## 每個套件的 README

每個套件自己的說明（做什麼、對外入口、不做什麼）在它的 README。依賴方向與模組圖見 [architecture.md](architecture.md)。

| 套件 | 是什麼 |
| --- | --- |
| [apps/expense_tracker](../apps/expense_tracker/README.md) | App 本身：組裝各模組、帳本、畫面、Android 端 |
| [packages/core](../packages/core/README.md) | 金額、幣別、匯率、日期、時鐘等共用的值型別 |
| [packages/domain](../packages/domain/README.md) | 記帳規則的純函式 |
| [packages/kernel](../packages/kernel/README.md) | 模組的擴充點（`Contributions`）與擁有者 |
| [packages/ledger/entries](../packages/ledger/entries/README.md) | 一筆紀錄是什麼、能不能寫進帳本 |
| [packages/ledger/accounts](../packages/ledger/accounts/README.md) | 帳戶、分類、信用卡出帳規則、貸款條件 |
| [packages/ledger/trade_costs](../packages/ledger/trade_costs/README.md) | 股票手續費、稅、交割 |
| [packages/design](../packages/design/README.md) | 設計系統：顏色、字級、元件、共用用詞 |
| [packages/shell](../packages/shell/README.md) | 畫面骨架：模組的擴充點與模組看得到的帳本 |
| [modules/budgets](../modules/budgets/README.md) | 預算 |
| [modules/cards](../modules/cards/README.md) | 信用卡頁 |
| [modules/goals](../modules/goals/README.md) | 存錢目標 |
| [modules/recap](../modules/recap/README.md) | 月結回顧 |
| [modules/lottery](../modules/lottery/README.md) | 發票對獎 |
| [modules/rates](../modules/rates/README.md) | 匯率 |
| [modules/captures](../modules/captures/README.md) | 自動帶入：讀刷卡通知、通知匣 |
| [modules/import_export](../modules/import_export/README.md) | 匯入匯出、電子發票 |
| [modules/investments](../modules/investments/README.md) | 投資與股息 |
| [modules/loans](../modules/loans/README.md) | 代墊與借貸 |
| [modules/recurring](../modules/recurring/README.md) | 定期交易 |
| [modules/reports](../modules/reports/README.md) | 財務報表 |
| [infrastructure/storage](../infrastructure/storage/README.md) | 加密的 SQLite 帳本檔 |
| [infrastructure/vault](../infrastructure/vault/README.md) | 金鑰與加密備份 |
| [infrastructure/market](../infrastructure/market/README.md) | 收盤價與匯率的來源 |
| [tooling/rules](../tooling/rules/README.md) | 架構規則檢查器與基線 |
| [tooling/mutation](../tooling/mutation/README.md) | 夜間變異測試 |

`images/` 是根目錄 README 的截圖。
