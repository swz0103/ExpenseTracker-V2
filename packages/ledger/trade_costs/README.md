# ledger_trade_costs

> 一筆股票交易要花多少、何時交割：台灣券商手續費與折扣、證券交易稅、二代健保補充保費、交割金額與交割日。純 Dart，只依賴 `core`。

## 做什麼

- 手續費 `charges`／`TaiwanTradeCharges`：全額費率、最低手續費（一般與零股，`BrokerMinimums` 可調範圍，[D136](../../../docs/decisions.md#d136)）、券商折扣；賣出的證交稅；股利的補充保費 `supplementaryPremium`。
- 稅率依日期 `TaiwanRates.on`：稅率到期就回到原稅率（[D5](../../../docs/decisions.md#d5)），當沖稅率已預留（[D6](../../../docs/decisions.md#d6)）。
- 折扣的讀法 `readBrokerDiscount`：「6折」「2.8 折」「0.6」「.28」與全形數字都讀得懂，「0.6折」讀不懂並說明（[D86](../../../docs/decisions.md#d86)），超出 `BrokerDiscountRange` 拒絕。
- 交割：`settlementAmount`、`taiwanSettlementDate`（T+2），休市表 `taiwanMarketDays` 含國定假日與證交所休市，補班週六不算（[D24](../../../docs/decisions.md#d24)、[D32](../../../docs/decisions.md#d32)）。
- 股票代號與種類：`tidyStockCode`、`isTaiwanSymbol`、`instrumentKindOf`、`isEtf`；交易的值型別 `ShareQuantity`、`TradeKind`、`InvestmentError`。

## 對外入口

| 入口 | 內容 |
| --- | --- |
| `calc/charges.dart`、`calc/broker_discount.dart`、`calc/settlement.dart` | 手續費、折扣、交割 |
| `rules/taiwan_rates.dart`、`rules/taiwan_market_days.dart`、`rules/instruments.dart` | 稅率、休市日、代號 |
| `model/trade_values.dart` | 交易的值型別與錯誤 |

## 不做什麼

- 不重放持股、不抓行情；持股與成本在 App，股價在 `infrastructure/market`。
