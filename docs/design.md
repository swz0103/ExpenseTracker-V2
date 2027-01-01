# 設計系統

> 畫面怎麼長、用哪些顏色、字級和元件。程式在 `packages/design/lib/`；頁面不自己寫顏色、字級、按鈕樣式（`app_design_syntax_test` 讀語法樹檢查）。某一頁的規則和理由在 [design/pages.md](design/pages.md)。

## 原則

- 大圖示、色塊，少用清單與白卡堆疊；卡片本身就是表單（名稱、金額直接在卡上輸入）。
- 字少、不重複：一個資訊只出現一次；一列的第二行最多講兩件事；圖示、顏色、進度條已經講的不再寫字（讀屏的名稱照樣說）；教操作的句子不寫。
- 卡片的高度由內容決定：名稱和數字放得下就同一行，名稱左、數字右；不常看的收成一行，點了才打開。
- 不花俏：動畫用 `Motion` 的標準值，尊重「減少動畫」；震動只用在完成、拖曳換位、超支、開關，強度分「關／輕／標準」，用手機自己的點擊效果。
- 設定細項與選擇器開在畫面中間的面板，表單用底部面板。
- 淺色與深色同時設計，深色不是淺色的反轉。

## 顏色

每個顏色是 `Shade`（同時有淺色與深色值，畫的時候才決定），集中在 `packages/design/lib/theme.dart`：

| 類別 | 名稱 | 用在 |
| --- | --- | --- |
| 底與面 | `AppColors.paper` `dialog` `white` `surface` `group` `tile` `button` `pad` `padKey` `hero` `line` `track` | 頁面底、中間的面板、底部面板與輸入框、選項與表單卡、清單分組、小卡、頁面上的按鈕與搜尋框、數字鍵盤的底與鍵、主卡、分隔線、長條的空軌 |
| 文字 | `AppColors.ink` `muted` `faint` `hint` | 主要、次要、停用（只給圖示與分隔，不寫字）、不能按的與輸入框提示字 |
| 意義 | `AppColors.accent` `positive` `negative` `transfer` `investment` | 介面主色、收入、支出、轉帳、投資 |
| 漲跌 | `AppColors.rise` `fall`、`AppColors.ofMarket` | 股價與持股損益，照台股習慣漲紅跌綠（與收支的紅綠相反），持平用 `muted`；不提供換色設定 |
| 帳戶類型 | `AppColors.cash` `bank` `wallet` `card` `holdings` `receivable` | 帳戶卡與分組 |
| 疊加 | `AppColors.glass` `mist` `scrim` `lift` `float` `halo` `none` | 色卡上的霧面、面板後的暗幕、拿起的陰影 |
| 工具 | `ToolColors.*` | 每個工具在更多、自己的頁面與首頁卡片的顏色 |
| 色盤 | `Palette.*`、`AppColors.categoryColors`、`AppColors.shades` | 工具與設定的色塊、分類可選的顏色、圖表 |

漲跌和支出出現在同一個畫面時，數字帶 ▲▼（`marketMove`）並寫出「漲／跌」，不只靠顏色；螢幕閱讀器念「漲／跌」（`AmountSense.market`）或「賺／賠」（`AmountSense.gain`）。

配色函式（`components/colours.dart`）：

| 函式 | 做什麼 |
| --- | --- |
| `tintOf(c, a)` | 色塊卡的淡底：淺色把 `c` 混進底色，比例是 `a`；深色見[深色](#深色) |
| `trackOf(c, a)` | 長條、圓環還沒填到的部分；深色比所在的卡片暗，像一道凹槽 |
| `deepOf(c)` | 淡色塊上的字，自動調到 4.5:1（淺色加深、深色加亮）；色塊比 `tintOf(c, 0.3)` 濃時給它那個濃度：`deepOf(c, 0.4)` |
| `wordsOver(底, c)` | 字的顏色已經定了（漲跌、收支）、底是別的顏色時：夠清楚就用原色，不夠才調 |
| `wordsOn(c)` `marksOn(c)` | 實色底上的字、圖形（白或黑） |
| `solidFill` `solidInk` `solidMark` | 主要按鈕、打開的開關、方塊圖示：淺色是那個顏色本身；深色是同色相的中間亮度，上面一律同一種淺色字與圖形 |
| `markOf(c)` `pastMarkOf(c)` | 圖表的長條與線、圖例、進度條；深色和按鈕同一個亮度，`pastMarkOf` 是旁邊「上一期」的淡色 |
| `pickedFill` `pickedInk` | 幾個裡面選中的那一個：深色一律 `solidFill`、不加外框；淺色照各元件自己的畫法 |
| `PressColors` `pressInk(c)` | 能按的底色（`press_colors.dart`）：深色比它躺的地方亮一階，字用主要文字色 |
| `shownColor(c)` | 使用者選的分類色在深色下的柔和版（存的值不變） |

### 深色

深色是另外設計的一套，每個色相一樣亮、一樣濃：

- **灰只有四階**，每階比下面那層亮一點：頁面 #252D31（`paper`）→ 面板與卡片裡的凹格 #2F373C（`white`、`panel`、`dialog`、`track`）→ 卡片 #384045（`surface`、`group`、`tile`、`field`）→ 線 #4B5459（`line`）。層次靠這四階，不靠陰影。
- **顏色只有三種亮度**（`components/tones.dart` 的 `Tone`，用 OKLCH 算）：`card` 是色塊卡的底，`solid` 是填滿的（按鈕、方塊圖示、選中的、圖表的長條），`words` 是有顏色的字與細線。不把顏色混進深底：橘、磚紅會變成混濁的褐灰，藍色卻還很藍。
- **選中只有一種畫法**：`solidFill` 填滿、`solidInk` 的字，不加外框。卡片裡是縮圖、不能填滿的（外觀預覽、小工具的選項），用打開的 `TickSwitch`。
- **能按的比底色亮一階**（`PressColors`）：頁面與面板上的按鈕、選項、鍵盤的鍵是 #3E4D54；彩色卡片裡的按鈕是一層薄薄的亮光（`raised`）。標籤、空的軌道這些不能按的，比卡片暗。
- **字不超過需要的亮度**：主要文字 #B9C3C7、次要文字 #A6B0B4，實心底上的字 #E7ECEE，不用純白。打開「高對比」時才再亮。

桌面小工具用同一組值：`widget_colors.dart` 與 `res/values-night/colors.xml` 兩邊一起改。

`packages/design/test/theme_test.dart` 檢查每種文字在每種底色上讀得清楚，`components/tones_test.dart` 檢查上面這些深色的規則。

## 字級

`TextSize`（`type.dart`），頁面只寫角色、不寫數字：

| 角色 | 大小 | 用在 |
| --- | --- | --- |
| `tiny` | 10 | 日曆格裡的「到期」 |
| `caption` | 11 | 圖例、小標籤 |
| `small` | 12 | 次要說明、數量、日期 |
| `body` | 13 | 一般文字、列名、欄位 |
| `title` | 14 | 卡片與區塊標題 |
| `heading` | 17 | 頁面與面板標題 |
| `large` | 18 | 卡片上的數字 |
| `figure` | 22 | 主卡的數字 |
| `big` | 26 | 頁面的主角數字 |
| `hero` | 32 | 最大的數字 |
| `display` | 44 | 解鎖與救援碼的數字 |

輸入框與 Material 元件自己的字也用同一組（`appTheme` 的 `textTheme`）。

字型是 Nunito（數字與英文）與 Noto Sans TC（中文）的子集；子集怎麼產生、罕用字怎麼辦見 [App 的 README](../apps/expense_tracker/README.md#字型與圖示)。

## 元件

| 需要 | 用 | 檔案 |
| --- | --- | --- |
| 有標題的頁面 | `HeadedList` ＋ `CenterHeader`（子頁）或 `PageHeader`（分頁） | `page_header.dart`、`components/heading.dart` |
| 頁面主卡 | 收支：`BalanceHero`（結餘＋收支長條）；其他：`HeroFigure`，外框 `HeroCard` | `core/widgets/balance_hero.dart`、`components/figure_card.dart` |
| 帶數字的小卡、並排 | `FigureCard`、`CardRow` | `components/figure_card.dart` |
| 色塊卡、可點的方塊 | `ColorCard`、`CardGrid` | `components/cards.dart` |
| 清單分組 | `GroupBox` | `components/figure_card.dart` |
| 區塊標題、表單分組 | `SectionTitle`、`FormGroup`（小標題＋淺灰底上的選項） | `components/figure_card.dart` |
| 大的分段選擇 | `BigSegments` | `components/cards.dart` |
| 小的選項 | `ChoicePill`、`Segments` | `controls.dart` |
| 開關 | `ToggleRow` ＋ `TickSwitch`（整列可點） | `components/marks.dart` |
| 設定格 | `SettingCard` | `components/setting_card.dart` |
| 中間面板 | `showPanel`、`CenterPanel`、`PanelButton` | `components/panels.dart` |
| 底部面板、整頁工作 | `showSheet`、`openFullScreen` | `feedback.dart` |
| 確認、輸入文字 | `confirm`、`askText` | `dialogs.dart` |
| 輸入數字（不是金額） | `showNumberPad`、`NumberKeys`、`PadBox` | `number_pad.dart` |
| 日期區間、時間 | `pickDateRange`、`pickTime` | `time_panels.dart` |
| 按鈕 | `solidButton`、`wordButton` 給 `FilledButton`／`TextButton`；自己畫底色的用 `ButtonFace`，只有圖示的用 `FaceIconButton`：看起來 34 高（`Controls.button`），按得到 48 | `components/buttons.dart`、`components/button_face.dart` |
| 頁面數字下的動作鈕（記一筆、對帳、買進…） | `ActionButton` | `components/action_button.dart` |
| 不換行的短字 | `OneLine` | `components/one_line.dart` |
| 說明用的長句 | `Sentence`：靠左，不置中 | `components/one_line.dart` |
| 列裡的名稱與說明（一般字級以…結尾，字一放大就先縮一點再換行） | `WholeText` | `components/one_line.dart` |
| 會換行的句子裡有數字或日期（字放大時不把數字斷開） | `KeepFigures` 包住 `Text`／`Text.rich` | `components/one_line.dart` |
| 報價列、空狀態、⋯ 選單 | `QuoteBoard`、`EmptyState`、`DotsMenu` | `components/boards.dart` |
| 圖示 | `GlyphIcon`；卡片與色塊用方形 `SquareIcon`，清單列與選單用圓形 `RoundIcon`；新圖示加在 `tool/glyphs.py` 再產生 | `glyphs.dart`、`components/marks.dart` |
| 小標記；字旁邊帶一個小圖示（✓ 資料夾） | `Pill`、`LegendKey`；`MarkedWords`，不寫表情符號或字型裡的符號 | `components/marks.dart` |
| 切月份、切年份 | `PeriodSwitch`：月份大字靠左、點了選、左右滑 | `period_switch.dart` |

- 認得帳本的元件（紀錄列、帳戶選擇、計算機、金額顯示）在 App 的 `core/widgets/`。
- 負數一律用真正的減號 −（U+2212，`minusSign`），由 `display/amount.dart` 統一寫出；輸入欄位（`plainIn`、`keyedAmount`）用連字號 -。讀螢幕時說「負」或「支出」，不念符號。
- 頁面不寫白底加陰影的卡（`app_design_syntax_test`）。

## 版面

每個畫面（`test/support/places.dart` 的全部）在 320／360／412 dp、字級 100／115／130／150／200%、淺色與深色下都要通過 `test/rules/` 的版面與無障礙測試。

### 放不下時

依這個順序處理，不要一開始就縮小：

1. **換排法**：上下排、移到下一行、兩欄改一欄。`wordsWidth` 量得出放不放得下；並排的數字卡（`CardRow`、`CardGrid`）一律給 `fit: FigureFit(...)`，數字要縮超過一成時自動改成一張一列。
2. **縮一點**：`OneLine` 與一行的 `WholeText` 先縮到 75%。任何數字都不縮到六成以下；比例只定義在 `FigureScale`（`type.dart`）。
3. **換行**：縮了仍放不下才換行。

- 主要名稱（分類名、帳戶名、日期、按鈕文字、頁標題）不用刪節號截斷；使用者自己取的長名稱，在一般字級除外。
- 可點的大金額用 `AmountFigure`，幣別移到數字上面；要打開計算機的金額用 `AmountTap`。
- 八、九位數的大帳本與隱藏金額時也要排得下（`layout_large_amounts_test`、`layout_large_amounts_small_test`）。

### 數字與日期不拆開

- 數字連同正負號與幣別（−1,250、USD 1,250.00、52.5%）與日期（2025/3/12）是不可拆的一塊（`Unbroken`）：`OneLine`、`WholeText`、`KeepFigures` 只在數字之間換行，整句縮到最寬的那塊放得下為止。
- 縮到六成仍放不下時才會斷開，版面測試會抓到，要換排法。
- 大字級下，數字裡的空白是不換行空白（U+00A0）：測試用 `find.text` 找這種數字時要寫 `\u00A0`，或用 `find.bySemanticsLabel`。

### 放大字級

- 整頁一起放大（`PageZoom`）：頁面照比例排窄一點再放大，字、圖示、按鈕、間距的比例不變，排到 288 dp 寬為止；剩下的倍數才只給字（`textGrowth`）與圖示（`iconGrowth`，一半）。
- 130% 與 100% 同一個排法，只是字大；為大字級加寬、加高的區塊只在 `largeText`（150% 以上）改。放大後排得比 320 dp 還窄、並排太擠的地方用 `crowdedPage` 少一欄或上下排。
- 要在玻璃上維持固定大小的（鍵盤的鍵）除以 `pageGrowth`。

### 對比與點擊範圍

- 字與底色至少 4.5:1；24 dp 以上，或 18.66 dp 以上的粗體 3:1；停用的也一樣。測試逐字拿它的顏色比底下實際畫出來的顏色，色票本身由 `colour_contrast_test` 檢查。
- 點擊範圍至少 48 dp 且有名稱。例外是一週七天排一列的日期與星期：高 48，寬是那一列的七分之一（360 dp 的手機約 39–47）。
- 整張卡不當成按鈕：卡裡可按的東西自己是有名稱的按鈕，卡片本身只念內容。
- 蓋住整個畫面的層（導覽）用 `BlockSemantics`，從蓋上那一刻起底下就不被念到。

### 操作

- 標題固定在上；內容放得下時頁面不能拖。
- 金額欄整列點了開計算機；開關整列可點。
- 數字都用 App 自己的鍵盤，手機鍵盤只用來打字：金額用 `showCalculator`（可以是負的加 `signed`），其他數字用 `showNumberPad` 或把 `NumberKeys` 放在欄位下面。
