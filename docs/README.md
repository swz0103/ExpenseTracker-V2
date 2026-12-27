# 文件導覽

> 要找什麼，看哪一份。只寫現況；歷史在 git 與 CHANGELOG。怎麼寫文件見 [conventions.md](conventions.md#四文件)。

| 想知道 | 看 |
| --- | --- |
| App 能做什麼 | [product.md](product.md) |
| 模組、分層、帳本、資料流、備份、外部資料、由測試守住的規則 | [architecture.md](architecture.md) |
| 顏色、字級、元件、版面規則 | [design.md](design.md) |
| 某一頁為什麼長這樣 | [design/pages.md](design/pages.md) |
| 怎麼加功能、命名、寫測試、寫文件、發版 | [conventions.md](conventions.md) |
| 本機開發、指令、工具、CI | [development.md](development.md) |
| Android 端、權限、Google 設定、簽章 | [android.md](android.md) |
| 資料存在哪、哪些功能連網送出什麼、怎麼刪（隱私權政策） | [privacy.md](privacy.md) |
| 手機上值得留意的事（不是發版門檻） | [acceptance.md](acceptance.md) |
| 現況數字、待辦、已知限制 | [roadmap.md](roadmap.md) |
| 某個「D 編號」決定了什麼、為什麼 | [decisions.md](decisions.md) |
| 每版改了什麼 | [CHANGELOG.md](CHANGELOG.md)，細節在 `changelog/` |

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

## 決策紀錄（ADR）

ADR 寫大的決定與理由；較小的決定逐條列在 [decisions.md](decisions.md)（D1 起，最新的在檔尾）。每次大審查都重新檢討一次：過時的部分改寫（狀態行寫日期與改了什麼），整篇被取代、或只是某次改版紀錄的刪掉（細節留在 CHANGELOG 與 git 歷史）。`tooling/docs/check_docs.py` 與 `tooling/architecture_checks/test/docs_test.dart` 檢查每份都在這張表上、狀態行都在，文件之間的連結都找得到檔。

| ADR | 決定 | 現況 |
| --- | --- | --- |
| [0001](adr/0001-target-architecture.md) | 目標架構：套件分層、單一模型、單一加密檔 | 有效（2026-11-21 改寫成現行名稱） |
| [0003](adr/0003-layer-rules.md) | App 內的分層規則由測試守住 | 有效（2026-11-21 改寫：大小是提醒不是上限） |
| [0004](adr/0004-design-system.md) | 設計系統：顏色、字級、元件只在一處 | 有效（2026-11-21 改寫：規則讀語法樹） |
| [0005](adr/0005-backup-choices.md) | 備份方式的取捨 | 有效 |
| [0008](adr/0008-ledger-aggregates.md) | 帳本拆成 Repository、Service、Commands | 完成 |
| [0010](adr/0010-data-that-lasts.md) | 資料十年可讀：每個次版號留帳本與備份比對 | 有效（2026-11-21 改成每個次版號一份） |
| [0011](adr/0011-version-numbers.md) | 版號只在發布時升，三碼各在什麼時候變 | 有效（2026-11-21 改寫：PR 可不升版） |
| [0012](adr/0012-ledger-stays-in-the-app.md) | 帳本暫不移出成純 Dart 套件 | 有效 |
| [0013](adr/0013-models-take-what-they-use.md) | 頁面拿帳本，模型只拿用到的部分 | 完成（2026-11-21：只量功能層） |
| [0014](adr/0014-journal-beside-records.md) | 分錄是紀錄算出的索引；畫面改讀它的條件與期限 | 已移除（2026-12-18；原採用於 2026-12-10，[D169](decisions.md#d169)） |
| [0015](adr/0015-persistence-what-leaves-the-app.md) | 帳本的資料層哪些搬出 App、何時搬；`sql_ledger_data_source.dart` 拆檔 | 採用（2026-12-16，第一步已做；第三步隨分錄移除了結） |
| [0016](adr/0016-module-entry-files.md) | 模組的公開面只剩入口檔，內部放 `lib/src` | 採用（2026-12-17，ARC-05；已搬完） |
| [0017](adr/0017-new-data-for-the-redesign.md) | 改版要加的資料放哪裡、怎麼升級、怎麼驗 | 採用（2026-12-21） |
