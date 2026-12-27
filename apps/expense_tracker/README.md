# expense_tracker

> Extra 記帳 App（Flutter）。分層與依賴規則見 [architecture.md](../../docs/architecture.md)，寫法見 [conventions.md](../../docs/conventions.md)。

## 入口

| 檔案 | 用途 |
| --- | --- |
| `lib/main.dart` | 正式版：`app/bootstrap.dart` → 解鎖 → 加密帳本 |
| `lib/main_dev.dart` | 測試版：同正式版，第一次打開時在加密帳本裡放一本假帳（[D219](../../docs/decisions.md#d219)）；建 release 時不放 |
| `lib/main_preview.dart` | 網頁預覽：範例帳本只在記憶體；正式入口碰不到它（`test/scenarios/entry_points_test.dart`） |

## 資料夾（`lib/src/`）

- 金額、筆數、股價、百分比怎麼顯示、怎麼念，只在 `packages/design/lib/display/`（`amount.dart`、`amount_text.dart`、`date.dart`、`shown.dart`）。
- 解析與取位在 `packages/core` 的 `money/`、`percent/`。
- 預算、信用卡、貸款、報表等功能在 `modules/<模組>/`，由 `app/modules.dart` 接進 App；見 [architecture/modules.md](../../docs/architecture/modules.md)。

| 位置 | 內容 |
| --- | --- |
| `app/` | 啟動（`bootstrap.dart`）、底部分頁（`shell.dart`）、設定與更多的入口頁、模組的接線（`modules.dart`）、Android 通道（`android/`）、網頁預覽（`demo/`） |
| `features/<功能>/` | `model/` 資料與服務、`forms/` 表單與面板、`ui/` 頁面 |
| `core/formatting/` | 讀外部 JSON 的欄位（`JsonFields`） |
| `packages/design`（App 之外） | 設計系統：`theme.dart`（顏色 `AppColors`）、`type.dart`（字級）、`glyphs.dart`（圖示，產生的）、`components/`（元件）、`display/`（金額與日期的寫法）、`words/`（共用用詞 `Words`） |
| `core/charts/` | 圖表 |
| `core/ledger/` | 帳本 `Ledger` 與資料型別（`models/`）；`persistence/sql_ledger_data_source.dart` 寫進加密檔 |
| `core/platform/` | 偏好設定、同步工作、開啟帳本、隱私 |
| `core/diagnostics/` | 錯誤紀錄、效能紀錄 |
| `core/messages/` | 共用的提示與錯誤文字 |
| `core/time/` | App 的時鐘 |
| `core/widgets/` | 認得帳本的共用元件 |
| `core/navigation/nav.dart` | 頁面（`AppRoute`）與 `Nav` |

測試的位置對應 `lib/`：`test/<lib/src 底下的路徑>_test.dart`；另有：

- `test/scenarios/`：跨功能情境。
- `test/rules/`：全 App 的規則。
- `test/support/`：共用工具與頁面清單。
- `test/baseline/`：用固定帳本核對計算結果。
- `test/design_system/`：App 這一側的設計系統測試。
- `test/known_defects/`：已知缺陷（`STATUS.md`）。
- `test/perf/`：效能。

## 平台

- Android 端在 `android/app/src/main/kotlin/`，每塊能力一個 `ChannelHandler`；細節見 [android.md](../../docs/android.md)。
- 字型：Nunito（Medium／Bold／ExtraBold）＋ Noto Sans TC（Medium／ExtraBold），檔名與 `pubspec.yaml` 的字重都照字型本身的字重；內文刻意比 Regular 重一級，小字在手機上才不發虛。OFL 授權見 `fonts/`。
  - Noto Sans TC 只帶常用字，由 `tool/subset_fonts.py` 從完整字型產生：Big5 常用字、`tool/subset_extra_chars.txt` 列的次常用字高頻段（Huang 與 Tsai 的 Big5 字頻前 1,000 字，人名、店名、小吃常用字）與 App 用到的字。
  - 其他字由手機的中文字型補；文字樣式帶 zh-Hant-TW 語言，手機會挑繁體字形。
  - `test/rules/font_coverage_test.dart` 檢查 App 與各套件程式碼用到的字、清單裡的字，兩個字重都有。
- App 圖示原稿 `tool/app_icon.svg`；畫面裡用 `packages/design/lib/app_mark.dart` 畫同一個圖。

## 測試與工具

- `flutter test`：全部測試；頁面清單在 `test/support/places.dart`，新頁面加進去就有版面、無障礙與截圖。
- `tool/`：
  - `move.py`（搬檔改 import）、`reroute.py`（依分析器錯誤改寫呼叫處）。
  - `glyphs.py`（產生圖示）、`subset_fonts.py`（產生字型子集）。
  - `google_notices.py`、`notice_files.py`（收集 Android 程式庫的授權聲明，放進開源授權頁）。
  - `test_ledger.py`（測試帳本的 CSV）、`screenshots/`（截圖）。
  - `check_bench.dart`（模擬器量測超過 `test/perf/thresholds.json` 就失敗）、`known_defects_still_fail.dart`（已知缺陷的測試一通過就失敗，提醒更新 `STATUS.md`）。
- `integration_test/bench_test.dart`：模擬器量測載入、捲動、存檔時間。

指令見 [development.md](../../docs/development.md)。
