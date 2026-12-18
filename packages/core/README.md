# core

> 所有套件共用的值型別與時鐘，純 Dart（只用 `uuid`）。

## 做什麼

- 金額用 BigInt 最小單位，檢查有號 64 位元範圍；台幣、日圓、韓圓沒有小數。
- 手動輸入超過小數位就拒絕；計算結果才取位（`half-away-from-zero-v1`）；分攤用最大餘數法，總和不差一分。
- 匯率用正整數比例保存，換算到最後才取位，不經 `double`；小於零的牌價當作沒有牌價（`atHome` 回傳 null），不會把金額翻成負的。
- 金額有兩種寫法，各有用途：
  - `int` 最小單位：帳本、畫面與日常加減用，上限 `maxAmountUnits`。
  - `Money`（BigInt）：存檔格式、分攤（`allocate`）與比例取位（`quantizeRatio`）用，檢查有號 64 位元範圍。
  - 兩者之間只在計算的入口與出口轉換：`Money(currency, BigInt.from(minor))` 進、`minorUnits.toInt()` 出。
  - 取位只有一個實作 `roundedDivide`（`money/rounded_divide.dart`）：`roundedBigQuotient` 直接用它；`int` 版的 `divideRounded` 為了速度另寫，由測試確認兩者結果相同。
- 無效日期直接拒絕，不自動進位；假日由 `HolidayCalendar`（`taiwanHolidays`）處理；股市 T+2 見 ledger_trade_costs `taiwanMarketDays`。

## 對外入口

| 入口 | 內容 |
| --- | --- |
| `foundation_values.dart` | `Money`、`Currency`（`Currency.supported` 的常用幣別）、`FxRate`、`PublicId`（UUID v7）、`BusinessDate`、`UtcInstant`、`HolidayCalendar`、`taiwanHolidays` |
| `money/amount_parser.dart` | `parseAmount`：人輸入或匯入的金額文字的唯一解析；不丟例外，回傳金額或原因（空白、不是數字、小數太多、太大、有歧義）；`maxAmountUnits`（999,999,999）是全 App 唯一的金額上限 |
| `money/amount_format.dart` | 千分位、依幣別小數位寫出數字、正負號拆分、半數遠離零的取位；不含中文 |
| `money/price.dart` | 股數乘股價的精確金額（`timesPrice`）：股價照寫出來的小數（比萬分之一更細也算進去）以整數運算 |
| `money/amount_sum.dart` | 計算機算式的精確運算（分數，不經 `double`）與是否為合法金額 |
| `percent/percent.dart` | 百分比與比例，唯一的取位規則（半數遠離零）；超過與否用 `isOver` 比金額 |
| `fx/dated_figures.dart` | 有日期的匯率與收盤價表（[D58](../../docs/decisions.md#d58)）：`DatedFigures.on` 是唯一的取日規則——當天的，否則之前最近一天的，否則今天的（`FoundOn` 標明是哪一種）；`MarketHistory` 放買入價、賣出價、收盤價三張表 |
| `fx/conversion.dart` | 換算的唯一算式：`atHome`（外幣最小單位依牌價換成新台幣）、`valuationRate`（餘額用買入或賣出價，[D59](../../docs/decisions.md#d59)）、`valueAtHome`、`convertThroughHome`（兩種外幣經新台幣互換）、`unitOf`；用哪一天的牌價由 `DatedFigures` 決定。`fixed_point.dart` 是它用的整數步（`scaledRate`） |
| `app_core.dart` | `Clock`：唯一的「現在」，`today()` 是台灣的今天；測試用 `FixedClock` |
| `time/time.dart` | 日期、年月、期間、週、營業日與 `Clock`（`time/` 底下各檔的總出口） |
| `constants/category_colors.dart` | 新分類依序取的顏色（`categoryColorValues`、`nextCategoryColor`），App 的配色與帳本都從這裡讀 |
| `constants/retention.dart` | 最近刪除保留幾天（`trashRetentionDays`，30 天） |

## 不做什麼

- 不碰平台、檔案、網路；不含任何記帳規則（在 `domain`）。
