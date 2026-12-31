# expense_tracker

> Extra 記帳 App（Flutter）：入口、資料夾與字型。分層與依賴見 [architecture.md](../../docs/architecture.md)，怎麼跑見 [development.md](../../docs/development.md)，Android 端見 [android.md](../../docs/android.md)。

## 入口

| 檔案 | 用途 |
| --- | --- |
| `lib/main.dart` | 正式版：`app/bootstrap.dart` → 解鎖 → 加密帳本 |
| `lib/main_dev.dart` | 測試版：同正式版，第一次打開時在加密帳本裡放一本假帳；建 release 時不放 |
| `lib/main_preview.dart` | 網頁預覽：範例帳本只在記憶體；正式入口碰不到它（`test/scenarios/entry_points_test.dart`） |

## 資料夾

`lib/src/` 底下：

| 位置 | 內容 |
| --- | --- |
| `app/` | 啟動（`bootstrap.dart`）、底部分頁（`shell.dart`）、設定與更多的入口頁、模組的接線（`modules.dart`）、Android 通道（`android/`）、網頁預覽（`demo/`） |
| `features/<功能>/` | `model/` 資料與服務、`forms/` 表單與面板、`ui/` 頁面 |
| `core/ledger/` | 帳本 `Ledger` 與資料型別（`models/`）；`persistence/sql_ledger_data_source.dart` 寫進加密檔 |
| `core/platform/` | 偏好設定、同步工作、開啟帳本、隱私 |
| `core/navigation/nav.dart` | 頁面（`AppRoute`）與 `Nav` |
| `core/widgets/`、`core/charts/` | 認得帳本的共用元件、圖表 |
| `core/messages/`、`core/diagnostics/` | 共用的提示與錯誤文字；錯誤與效能紀錄 |
| `core/time/`、`core/formatting/` | App 的時鐘；讀外部 JSON 的欄位（`JsonFields`） |

App 之外的程式：

- 金額、筆數、股價、百分比怎麼顯示、怎麼念，在 `packages/design/lib/display/`；顏色、字級、元件與共用用詞也在 `packages/design`。
- 解析與取位在 `packages/core` 的 `money/`、`percent/`。
- 預算、信用卡、貸款、報表等功能在 `modules/<模組>/`（[模組怎麼接上 App](../../docs/architecture/modules.md)）。

測試放哪裡見[撰寫規範](../../docs/conventions.md#測試)，`tool/` 的程式見[工具](../../docs/development.md#工具)。

## 字型與圖示

- 數字與英文用 Nunito（Medium／Bold／ExtraBold），中文用 Noto Sans TC（Medium／ExtraBold）。內文刻意比 Regular 重一級，小字在手機上才不發虛。授權在 `fonts/`。
- Noto Sans TC 只帶常用字，由 `tool/subset_fonts.py` 從完整字型產生：Big5 常用字、`tool/subset_extra_chars.txt` 列的 1,000 個次常用字（人名、店名、小吃常用），與 App 用到的字。其他字由手機的中文字型補。
- `test/rules/font_coverage_test.dart` 檢查 App 與各套件用到的字兩個字重都有。
- App 圖示原稿是 `tool/app_icon.svg`；畫面裡用 `packages/design/lib/app_mark.dart` 畫同一個圖。
