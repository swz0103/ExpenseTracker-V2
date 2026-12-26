# 待辦與限制

> 現況數字去哪裡看、還沒做的事（依出事時傷害多大排序）、已知限制、刻意不做。做完的移到 CHANGELOG；最近一次完整審查是 2026-12-18 的 191 項（修正在 PR #209）；2026-12-26 再以上市標準審查那之後的改動，修正列在 CHANGELOG。

## 現況

數字不抄在這裡（抄了就會過時）：每次 CI 的 `V2 integration validation` › `flutter-app` 摘要有一張「現況」表，由 `tooling/architecture_checks/bin/status.dart` 量出，以它為準。表裡有：

| 項目 | 怎麼量、往哪裡走 |
| --- | --- |
| 程式、測試檔、行覆蓋率 | `apps/expense_tracker` 的 lib、test 與 `flutter test --coverage`；各套件的覆蓋率下限在 `tooling/coverage_floors.json`，CI 低於下限就失敗 |
| 從未執行的類別與函式 | `tooling/architecture_checks/uncovered.txt`，只准變少 |
| 依賴整個 `Ledger`、轉成基本型別 | 語法樹量出，只准變少 |
| 帳本（`core/ledger`） | 檔數、行數、用到 Flutter 的檔數；[ADR-0012](adr/0012-ledger-stays-in-the-app.md) 重新評估時看它與 ADR 寫的測試時間指令 |
| 長函式 | 規則 `D3-function-length` 的基線（超過 80 行、沒寫例外的），只准變少 |
| 畫面中文字串 | 規則 `B9-text-literals` 的基線，只准變少；目標 0.25.0 前 500 以下（[D170](decisions.md#d170)） |
| 單一來源 | `tooling/rules/owners.yaml` 的 owned／scattered／planned；scattered 只准變少 |

其他現況在別處量：

- 舊資料：0.17.0 到 0.23.0 的帳本與備份（`apps/expense_tracker/test/fixtures/books`，0.20 起每個次版號一份），每次變更都打開比對（[ADR-0010](adr/0010-data-that-lasts.md)）。
- 效能：門檻在 `apps/expense_tracker/test/perf/thresholds.json`（說明在同目錄的 `thresholds.md`）；模擬器量到的數字在 `Emulator timings` 的摘要與 artifact，電腦上的計時關卡在 CI 的 `timing` artifact。
- 變異測試：每晚的 `Mutation score (nightly)`，分數下限 `tooling/mutation/baseline.json`；失敗會自動開 issue。

## 待辦

狀態：✓ 完成（留一列說明在哪裡完成）、◐ 部分（寫明剩什麼）、☐ 待辦。

| # | 內容 | 完成的定義 | 狀態 |
| --- | --- | --- | --- |
| 1 | 收斂多處計算的數字（ARC-06） | `owners.yaml` 的 scattered 依出錯時的傷害排：`balance-net-worth`（餘額與淨資產）、`currency-fx`（匯率換算）已收成一處並加 guard；2026-12-26 再收 17 項（分期帳期、定期到期、同店判斷、帳戶排序、收支認定、讀取與彙總，與已有檢查守著的版面、導覽、通道）；剩 `identifiers`、`ledger-writes`、`all-text` 三項，跟著動到它的工作一起收。進度看 CI 摘要的「單一來源」 | ☐ |
| 2 | 分錄的去留（[ADR-0014](adr/0014-journal-beside-records.md)、[D174](decisions.md#d174)、[D176](decisions.md#d176)） | 2026-12-18 整組移除，舊帳本的分錄開帳後刪表並釋放空間 | ✓ |
| 3 | 冷啟動與 30 萬筆的量測（PRF-10、PRF-05） | 30 萬筆的匯出、匯入、還原、備份在畫面執行緒最長占用多久已寫進 `thresholds.md`（分錄移除後最長是 10 萬筆匯入的 114 ms，[D208](decisions.md#d208)）。啟動到鎖定畫面、解鎖到首頁、備份時存一筆的上限已照 48 次 `Emulator timings` 訂好 | ✓ |
| 4 | Android 真機行為 | 模擬器上已跑 Android 端的裝置測試（Keystore、通知與加密保存、鬧鐘、相片、背景備份）；剩雲端硬碟授權，要登入 Google 帳號，留給真機 | ◐ |
| 5 | 真機自動測 | 手機接電腦後，在真機跑同一套 Android 測試與操作腳本，結果附截圖 | ☐ 需要作者接手機 |
| 6 | 從未執行的程式 | `uncovered.txt` 從 35 降到 5；剩下的是程式進入點與 Android 轉接（由 #5 覆蓋）與只在網頁預覽的部分 | ◐ |
| 7 | 畫面中文字串（規則 B9） | 不另開工作：動到一個檔就把它的中文字搬進 words／messages 檔，目標 0.25.0 前降到 500 以下（[D170](decisions.md#d170)） | ◐ |
| 8 | 模組邊界與 App 瘦身（ARC-05、ARC-03） | 各模組的公開入口與 `lib/src` 已定（[ADR-0016](adr/0016-module-entry-files.md)）。決定（[ADR-0017](adr/0017-new-data-for-the-redesign.md)）：ADR-0015 第二步的條件沒發生，資料層留在 App；改版的新資料各放一個新架。剩：條件成立時照 ADR-0015 搬 | ◐ 等條件 |
| 9 | 畫面改版與新功能（[D209](decisions.md#d209)） | 照 [ui-redesign/decisions.md](ui-redesign/decisions.md) 的路線圖：0 共用基礎（含股價三層來源 [D210](decisions.md#d210)）→ 1 每天用的 → 2 帳戶相關 → 3 管理頁 → 4 新功能（淨資產走勢、存錢目標、月結回顧、發票對獎）→ 5 通知節奏與桌面小工具 → 6 自動帶入與通知匣。每階段拆小 PR | ◐ 第 0～5 階段已做；第 6 階段做了卡號末四碼、通知匣、讀國泰世華的刷卡通知與 Gmail 裡的消費彙整信、財政部的載具信、信用卡電子帳單，與刷卡自動入帳；其他銀行等樣本 |

## 需要作者

- 手機接電腦（#5）。
- Google Cloud 的 OAuth 同意畫面與 Play Console 填上隱私權政策的網址；先確認 repo 是公開的、網址打得開（[privacy.md](privacy.md)、[D206](decisions.md#d206)）。
- GitHub 的 main 規則（Settings › Rules › Rulesets › main › Require status checks）加上 `baseline-protection`（[development.md](development.md)）。
- 放網頁預覽的地方（`refs/previews/web`）對 `.js`、`.wasm`、字型開 gzip 或 brotli：第一次載入可從 15.7 MB 降到約 6.8 MB。
- 下次接上真機時，先看 [acceptance.md](acceptance.md) 的「下次接上真機時先看」。
- 上架 Google Play 前決定是否換新的簽章金鑰（[D1](decisions.md#d1)、[D167](decisions.md#d167)）。

## 已知限制

- 2026-10-21 之前的帳本與 v2 備份打不開；0.17.0 起由 [ADR-0010](adr/0010-data-that-lasts.md) 保證能讀。
- 日曆一次最多寫入約 150～225 個事件，較遠的等下次同步再補。
- 背景備份只送「上次離開 App 時」的帳本；Google 授權失效時背景不跳登入，下次打開才提示。
- 手機對 App 開了嚴格省電時，背景工作可能延後。

## 之後再做

- 家人共用、多台手機同步同一本帳（現在備份是單機加密檔，不是同步）。

## 刻意不做

舊資料匯入、多語系、外幣帳戶直接繳卡費或買股票、外幣轉出手續費、盤中行情（證交所基本市況報導只拿來補收盤價，盤中價格不採用，[D210](decisions.md#d210)）、CodeQL（不支援 Dart）。

手機條碼載具自動同步發票：目前沒有可用的 API，不做（[D166](decisions.md#d166)）；改由 Gmail 裡財政部每月寄的載具信帶進通知匣（[D216](decisions.md#d216)）。沒連 Gmail 的，載具發票請從財政部網站匯出「消費明細」CSV 或貼上 M／D 行匯入，紙本發票用記一筆的「掃發票」。iPhone 版也不做，只有 Android。
