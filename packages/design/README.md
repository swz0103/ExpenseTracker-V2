# design

> App 的設計系統（Flutter 套件，只依賴 `core`）：顏色、字級、間距、圖示、元件與共用用詞都只在這裡定義，畫面與模組只從這裡取用。規則與數值見 [docs/design.md](../../docs/design.md)。

## 做什麼

- 色盤與淺深兩套主題（`theme.dart` 的 `Shade` 讀色時才決定淺深）、字級（`type.dart`）、間距（`spacing.dart`）、圓角（`shape.dart`）、尺寸（`sizes.dart`）、動態時間（`motion.dart`，含減少動態與 `Motion.flingSpeed`）、觸感（`haptics.dart`）。
- 自繪圖示 `glyphs.dart`：由 `apps/expense_tracker/tool/glyphs.py` 產生，不要手改。
- 元件：選擇列與開關（`controls.dart`）、對話框與面板（`dialogs.dart`）、卡片、清單板、按鈕、標題（`components/`）、月曆格（`month_grid.dart`）、日期區間面板（`time_panels.dart`）、搜尋框（`search_box.dart`）、密碼與救援碼的輸入框（`password_field.dart`、`code_field.dart`）。
- 切月份、切年與切期別全 App 同一個（`period_switch.dart`），挑月份的面板在 `period_picker.dart`。
- 圖表（`charts/`）：分類的泡泡、方塊圖、價格走勢、小走勢線。
- 大字：手機字級調大時，整頁連圖示、按鈕、間距、卡片一起放大（`page_zoom.dart`）。
- 地標與國旗（`places/`）：26 個地方各一張小景和一面旗，全部用程式畫，跟著深淺色換色；`SceneView` 寬的那種把字的位置空出來。
- 顯示：金額與日期怎麼寫、怎麼念（`display/`），狀態徽章的樣子（`status_look.dart`）。
- 表單的離開規則 `EditGuard`（[D83](../../docs/decisions.md#d83)：有改動先問「要捨棄修改嗎？」）、設定搜尋的 `SettingTopic` 與 `Findable`、底部提示 `showNoteAnywhere`（`feedback.dart`）、測試找控制項用的 `keys.dart`。
- 全 App 共用的用詞：`words/`（狀態、進度、完成提示）。

## 對外入口

| 入口 | 內容 |
| --- | --- |
| `design_system.dart` | 一次匯入所有共用元件 |
| `theme.dart`、`type.dart`、`spacing.dart`、`glyphs.dart` | 顏色、字級、間距、圖示 |
| `display/amount.dart`、`display/date.dart`、`display/shown.dart` | 金額、日期的寫法與讀法，隱藏金額時的顯示 |
| `words/words.dart` | App 名稱與共用用詞 |

## 不做什麼

- 不讀帳本、不含記帳規則；顏色與字級不接受頁面自己寫數字（規則 B8，`tooling/rules`）。
