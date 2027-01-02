# ledger_trade_costs

> 一筆股票交易要花多少、何時交割：台灣券商手續費與折扣、證券交易稅、二代健保補充保費、交割金額與交割日。純 Dart，只依賴 `core`。

## 做什麼

- 手續費 `charges`／`TaiwanTradeCharges`：全額費率、最低手續費（一般與零股，`BrokerMinimums` 可調範圍）、券商折扣；賣出的證交稅；股利的補充保費 `supplementaryPremium`。
- 稅率依交易日期取 `TaiwanRates.on`：每一列是法律從那天起的規定，有期限的優惠（當沖減半、債券 ETF 免稅）到期就回到原稅率。延長或修法時加一列。
- 稅看代號是什麼（`instrumentKindOf`）：股票照股票的稅率，ETF、存託憑證、ETN、權證是 0.1%，不動產投資信託（REIT）免稅，轉換公司債免稅到 2036 年底。
- 折扣的讀法 `readBrokerDiscount`：「6折」「2.8 折」「0.6」「.28」與全形數字都讀得懂，「0.6折」讀不懂並說明，超出 `BrokerDiscountRange` 拒絕。
- 交割：`settlementAmount`、`taiwanSettlementDate`（T+2），休市表 `taiwanMarketDays` 含國定假日與證交所休市，補班週六不算；內建的年份用完前，App 每年抓下一年的。
- 股票代號與種類：`tidyStockCode`、`isTaiwanSymbol`、`instrumentKindOf`、`isEtf`；交易的值型別 `ShareQuantity`、`TradeKind`、`InvestmentError`。

## 對外入口

| 入口 | 內容 |
| --- | --- |
| `calc/charges.dart`、`calc/broker_discount.dart`、`calc/settlement.dart` | 手續費、折扣、交割 |
| `rules/taiwan_rates.dart`、`rules/taiwan_market_days.dart`、`rules/instruments.dart` | 稅率、休市日、代號 |
| `model/trade_values.dart` | 交易的值型別與錯誤 |

## 不做什麼

- 不重放持股、不抓行情；持股與成本在 App，股價在 `infrastructure/market`。
