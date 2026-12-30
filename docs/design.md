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
| 文字 | `AppColors.ink` `muted` `faint` `hint` | 主要、次要、停用（只給圖示與分隔，不寫字）、不能按的與輸入框提示字（主題的 `hintStyle`＝`hintText`，各底色至少 4.5:1，`hint_test`） |
| 意義 | `AppColors.accent` `positive` `negative` `transfer` `investment` | 介面主色、收入、支出、轉帳、投資 |
| 漲跌 | `AppColors.rise` `fall`、`AppColors.ofMarket` | 股價與持股損益，照台股習慣漲紅跌綠（與收支的紅綠相反），持平用 `muted`；不提供換色設定。和支出同畫面（如首頁）時，數字帶 ▲▼（`marketMove`）並寫出「漲／跌」，不只靠顏色；螢幕閱讀器念「漲／跌」（`AmountSense.market`）或「賺／賠」（`AmountSense.gain`），不念「正／負」 |
| 帳戶類型 | `AppColors.cash` `bank` `wallet` `card` `holdings` `receivable` | 帳戶卡與分組 |
| 疊加 | `AppColors.glass` `mist` `scrim` `lift` `float` `halo` `none` | 色卡上的霧面、面板後的暗幕、拿起的陰影 |
| 工具 | `ToolColors.*` | 每個工具在更多、自己的頁面與首頁卡片的顏色 |
| 色盤 | `Palette.*`、`AppColors.categoryColors`、`AppColors.shades` | 工具與設定的色塊、分類可選的顏色、圖表 |

配色函式（`components/colours.dart`）：

| 函式 | 做什麼 |
| --- | --- |
| `tintOf(c, a)` | 色塊卡的淡底：淺色把 `c` 混進底色 `a` 成；深色每個色相一樣亮、一樣濃（見下） |
| `trackOf(c, a)` | 長條、圓環還沒填到的部分；深色比所在的卡片暗，像一道凹槽 |
| `deepOf(c)` | 淡色塊上的字，自動調到 4.5:1（淺色加深、深色加亮）；色塊比 `tintOf(c, 0.3)` 濃時給它那個濃度：`deepOf(c, 0.4)` |
| `wordsOver(底, c)` | 字的顏色已經定了（漲跌、收支）、底是別的顏色時：夠清楚就用原色，不夠才調到 4.5:1 |
| `wordsOn(c)` `marksOn(c)` | 實色底上的字、圖形（白或黑） |
| `solidFill` `solidInk` `solidMark` | 主要按鈕、打開的開關、方塊圖示：淺色是那個顏色本身；深色是同色相的中間亮度，上面一律同一種淺色字與圖形 |
| `markOf(c)` `pastMarkOf(c)` | 圖表的長條與線、圖例、進度條；深色和按鈕同一個亮度，`pastMarkOf` 是旁邊「上一期」的淡色 |
| `pickedFill` `pickedInk` | 幾個裡面選中的那一個：深色一律 `solidFill`、不加外框；淺色照各元件自己的畫法 |
| `PressColors` `pressInk(c)` | 能按的底色（`press_colors.dart`）：深色比它躺的地方亮一階，字用主要文字色 |
| `shownColor(c)` | 使用者選的分類色在深色下的柔和版（存的值不變） |

深色是一整套，只有色相不同：

- **灰只有四階**，同一個色相，每階比它下面那層亮一點：頁面 #252D31（`paper`）→ 面板與卡片裡的凹格 #2F373C（`white`、`panel`、`dialog`、`track`）→ 卡片 #384045（`surface`、`group`、`tile`、`field`）→ 線 #4B5459（`line`）。層次靠這四階，不靠陰影；要新的灰，先從這四個挑。
- **顏色只有三種亮度**（`components/tones.dart` 的 `Tone`，用 OKLCH 算），每個色相都一樣亮、一樣濃：`card` 色塊卡的底、`solid` 填滿的（按鈕、方塊圖示、選中的、圖表的長條）、`words` 寫的與細線（有顏色的字、圖示）。不把顏色混進深底：那樣橘、磚紅會變成混濁的褐灰，金色偏綠，藍色卻還很藍。
- **選中只有一種畫法**：`solidFill` 填滿、`solidInk` 的字，不加外框，也不另外加重。卡片裡放的是縮圖、不能填滿的（外觀預覽、桌面小工具的選項），用打開的 `TickSwitch` 表示。
- **能按的比底色亮一階**（`PressColors`）：頁面與面板上的按鈕、選項、鍵盤的鍵是 #3E4D54；放在彩色卡片裡的按鈕是一層薄薄的亮光（`raised`），留著卡片的顏色。反過來，標籤、空的軌道這些不能按的，比卡片暗。按鈕上的字用主要文字色；次要的字用 `PressColors.quiet`、彩色的用 `pressInk`（一般的灰字與彩色字在上面不到 4.5:1）。
- **字不超過需要的亮度**：主要文字 #B9C3C7、次要文字 #A6B0B4、彩色字都是同一階，在頁面與卡片上都有 4.5:1；實心底上的字是 #E7ECEE，不用純白。「高對比」打開時才再亮。
- 桌面小工具用同一組值（`widget_colors.dart` 與 `res/values-night/colors.xml` 兩邊一起改）。

`packages/design/test/theme_test.dart` 檢查每種文字在每種底色上讀得清楚，`components/tones_test.dart` 檢查三種亮度每個色相一致、色相沒跑掉、選中的只有一種畫法、能按的比底色亮、字沒有過亮，以及灰的四階。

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

字型：Nunito（數字與英文）＋ Noto Sans TC（中文），畫面上的字只用 App 自帶的字型（`font_coverage_test`）。

- Noto Sans TC 是子集（`tool/subset_fonts.py`）：Big5 常用字、次常用字裡最常用的 1,000 字與人名、店名、小吃常用字（`tool/subset_extra_chars.txt`）、App 程式碼用到的每個字，以及非漢字的標點與符號。
- 使用者輸入的罕用字由手機的中文字型顯示；文字樣式帶 zh-Hant-TW 語言，手機會挑繁體字形。

## 元件

| 需要 | 用 | 檔案 |
| --- | --- | --- |
| 有標題的頁面 | `HeadedList` ＋ `CenterHeader`（子頁）或 `PageHeader`（分頁） | `page_header.dart`、`components/heading.dart` |
| 頁面主卡 | 收支：`BalanceHero`（結餘＋收支長條）；其他：`HeroFigure`，外框 `HeroCard` | `core/widgets/balance_hero.dart`、`components/figure_card.dart` |
| 帶數字的小卡、並排 | `FigureCard`、`CardRow` | `components/figure_card.dart` |
| 色塊卡、可點的方塊 | `ColorCard`、`CardGrid` | `components/cards.dart` |
| 清單分組、報價列 | `GroupBox`、`QuoteBoard` | `components/figure_card.dart`、`components/boards.dart` |
| 區塊標題、表單分組 | `SectionTitle`、`FormGroup`（小標題＋淺灰底上的選項） | `components/figure_card.dart` |
| 大的分段選擇 | `BigSegments` | `components/cards.dart` |
| 小的選項 | `ChoicePill`、`Segments` | `controls.dart` |
| 開關 | `ToggleRow` ＋ `TickSwitch`（整列可點） | `components/marks.dart` |
| 設定格 | `SettingCard` | `components/setting_card.dart` |
| 中間面板 | `showPanel`、`CenterPanel`、`PanelButton` | `components/panels.dart` |
| 底部面板、整頁工作 | `showSheet`、`openFullScreen` | `feedback.dart` |
| 確認、輸入文字 | `confirm`、`askText` | `dialogs.dart` |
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

認得帳本的元件（紀錄列、帳戶選擇、計算機、金額顯示）在 `core/widgets/`。

畫面上的負數一律用真正的減號 −（U+2212，`minusSign`），由 `display/amount.dart` 的 `groupDigits`、`amountIn`、`shownAmount` 等統一寫出，餘額、變化與支出並排時寫法一樣；輸入欄位（`plainIn`、`keyedAmount`）仍用連字號 -，讀螢幕時說「負」或「支出」，不念符號。

頁面不寫白底加陰影的卡（白卡元件已退場，`app_design_syntax_test` 檢查）。

## 版面規則

- 每一頁在 320／360／412 dp、字級 100／115／130／150% 與 Android 的 200%、淺深色下都要：不溢位、字不重疊、不縮到六成以下；150% 以下 12 字以內不換行，數字在任何字級都不換行（`test/rules/layout_*_test.dart`）360 dp 分成淺色（`layout_common_test`）與深色加 200%（`layout_common_dark_test`）兩個檔，讓它們並行。
- 數字（連同正負號與幣別，如 −1,250、NT$1,250、USD 1,250.00、52.5%）與日期（2025/3/12、3/15）是不可拆的一塊（`Unbroken`）：
  - 字放大時 `OneLine`、`WholeText`、`KeepFigures` 只在數字之間換行，整句縮到最寬的那塊放得下為止，但最多縮到六成。
  - 再放不下時，那一塊照換行演算法自己的規則斷開，不會縮成小到讀不了的字；版面測試會抓到數字斷開，要換排法（金額移到名稱下面、兩欄改一欄）。
  - 版面測試的 `wrapped` 以每個字的中線分行，檢查每段數字與日期，含句中與帶幣別的。
  - `Unbroken` 的一塊連同換行演算法黏在數字上的字一起量（`(`、`（`、`「`、`¥`、`£`、`#`、`x`、結尾的括號、2026-10-01），但只到換行演算法可以斷開的地方為止：`/` 之後、`-` 接字母之前、空白、中文字。所以 https://shop.example.com/orders/12345 只量 12345、Costco-Taichung-Store2 只量 Store2（`one_line_test` 直接問換行演算法核對）。
- 放大字級是整頁一起放大（`PageZoom`，在 `package:design/page_zoom.dart`）：頁面照比例排窄一點再放大，字、圖示、按鈕、間距、卡片的比例不變，排到 288 dp 寬為止；剩下的倍數才只給字（`textGrowth`）與圖示（`iconGrowth`，一半）。大數字至少跟圖示長一樣多（`ZoomedText`），因為 Android 對大字幾乎不放大。要在玻璃上維持固定大小的（鍵盤的鍵）除以 `pageGrowth`。
- 130% 與 100% 同一個排法，只是字大：為了大字級加寬、加高的區塊只在 `largeText`（150% 以上）才改。例外是放大後排得比 320 dp 還窄的頁面（360 dp 的手機開 130%）：並排太擠的地方用 `crowdedPage` 改成少一欄或上下排（匯率選國家、轉帳的兩個帳戶、報表常去商家、到期提醒），首頁三張卡仍是三欄，只拿掉標題前的小圖示。
- 主要名稱（分類名、帳戶名、日期、按鈕文字、頁標題）只要手機的字級比標準大（`grownText`，115% 就算）就不得被省略號截斷：
  - `OneLine` 與一行的 `WholeText` 先縮到 75%（放大過的頁面可以再縮，但不小於沒放大時、也不低於六成），仍放不下就換行；輸入框提示字給 `hintMaxLines: hintLines(context)`。
  - 排不下就換排法：記一筆的分類改兩欄清單、帳戶與日期上下各一整列、帳戶選單一個一列。
  - 版面測試的 `cutShort` 檢查：以…截斷、超過行數，或不換行的字被外框裁掉（`softWrap: false` 配 clip／fade）都算。
- 放不下時先換排法（上下排、移到下一行，`wordsWidth` 量得出放不放得下），不要縮小；只差一點的短數字（月份、日期、按鍵）才用 `FittedBox` 縮一點。
  - `wordsWidth` 在每個字級都量（100% 的大帳本在小手機上也會放不下）。量過的寬度依（文字、樣式、字級）記住，字型變了就清掉，所以首頁每次重建不會重量。
  - 手機開了「粗體文字」時和 `Text` 一樣量粗體；樣式的顏色與裝飾線不影響寬度，不算進記住的鍵。
  - 縮放比例只定義在 `FigureScale`（`type.dart`）：六成 `least`、四分之三 `beside`、九成 `card`、行高 `figureLine`／`wordsLine`；版面測試的六成也引用它。
- 並排的數字卡（`CardRow`、`CardGrid`）一律給 `fit: FigureFit(...)`（每個字級都給，不在呼叫端自己判斷 100% 略過）：
  - 數字要縮超過一成才放得下時，改成一張一列；報表分類的泡泡最多八個，其餘併進「其他」；小泡泡放不下名稱時只留圖示與百分比，名稱在下面的列。
  - `test/rules/layout_large_amounts_test.dart`（360 dp，100／150／200%）與 `layout_large_amounts_small_test.dart`（320 dp，130／150／200%）用八、九位數的帳本檢查，縮小的下限一樣是六成。
  - 兩個檔案也各跑一組開了隱藏金額的同一本帳（360 dp 100／150／200%，320 dp 100／130／150／200%）：點點比數字窄，版面可能走另一條路。
- 數字縮到六成以下才放得下時，不放寬下限，改成上下排：
  - 卡片一張一列（`ReportBlock.fitOf`、`ReminderChip.fitOf`、首頁的還能花、下一筆扣款與投資今日）。
  - 帳戶卡的條帶、排序帳戶的列把金額放在名稱下面；淨資產的變化放在句子下面。
  - 可點的大金額用 `AmountFigure`（幣別移到數字上面，還放不下才小一級字）；要打開計算機的金額用 `AmountTap`，它只收幣別和數字、自己排成 `AmountFigure`，不收任意 widget。
- 大字級下數字裡的空白換成不換行空白（U+00A0）：螢幕閱讀器念原字；畫面上沒有可選取的數字（`design_rules_test`），測試用 `find.text` 找大字級的這種數字要寫 ` `，或用 `find.bySemanticsLabel`。
- 整張卡不當成按鈕：卡裡可按的東西（例如結餘卡的眼睛）自己是有名稱的按鈕節點（`Semantics(container: true, button: true, label: …)`），卡片本身只念內容。蓋住整個畫面的層（導覽）用 `BlockSemantics`，從蓋上那一刻起（卡片還沒出現、淡入時）底下就不被念到，卡片標 `scopesRoute`／`namesRoute`；換站時同一張卡淡出淡入、一直留在閱讀器念的內容裡，閱讀器停在「下一步」不會失去位置。
- 每個畫面（`places.dart` 的全部）的點擊範圍至少 48 dp 且有名稱：400 dp 在 `accessibility_test`，320／360 dp 在 `layout_small_test`、`layout_common_test` 字級 100% 那一輪（同一個樣子只打開一次，版面與無障礙一起檢查）；圖示選項念出圖示的名稱。唯一的例外是日期與星期，一週七天排一列：高 48，寬是那一列的七分之一（360 dp 的手機約 39–47，不小於 WCAG 的 24）。
- 每個畫面的字與底色至少 4.5:1（24 dp 以上、或 18.66 dp 以上的粗體 3:1），停用的也一樣：`faintWords` 逐字拿它的顏色比它底下實際畫出來的顏色，360 dp 淺色與深色各一輪（`layout_common_test`、`layout_common_dark_test`）。色票本身由 `colour_contrast_test` 檢查。
- 字級 100% 起就不能截斷：放不下先縮一點（`OneLine`），再換行（`whole`），不用刪節號；使用者自己取的長名稱除外。
- 標題固定在上；內容放得下（只差底部留白）時頁面不能拖。
- 金額欄整列點了開計算機；開關整列可點。
