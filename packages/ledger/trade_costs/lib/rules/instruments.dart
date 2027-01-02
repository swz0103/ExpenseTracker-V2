import '../model/trade_values.dart';

// How the exchanges write their codes, and what each says of a security.
//
// Last checked: 2027-01-02. Next check: 2027-12-01.

/// The codes in the day lists of TWSE and TPEx: ordinary and preferred
/// shares (2330, 2881A, 2887Z1), ETFs, bond, leveraged and inverse ones
/// included (0050, 00679B, 00631L), depositary receipts (9103, 910322),
/// exchange-traded notes (020000, 02001L) and real estate trusts (01001T).
/// Warrants are not among them: TWSE's list leaves its own out. The same as
/// `_symbol` of `infrastructure/market`.
final _taiwanSymbol = RegExp(
  r'^(?:[1-9][0-9]{3}(?:[A-Z]|Z[0-9])?|00[0-9]{2,4}[A-Z]?|01[0-9]{3}T|'
  r'02[0-9]{3}[0-9BLRS]|91[0-9]{4})$',
);

/// Taiwan depositary receipts (9103, 910322) and exchange-traded notes
/// (020000, 02001L).
final _receiptOrNote = RegExp(
  r'^(?:91[0-9]{2}(?:[0-9]{2})?|02[0-9]{3}[0-9A-Z])$',
);

/// Warrants (認購（售）權證, bull and bear ones too): 03 to 08 on TWSE, 70
/// to 73 on TPEx, the last of six characters a digit for a call, a letter
/// for the rest (030001, 03001P, 712345, 73001U). Sources, retrieved
/// 2027-01-02: 臺灣證券交易所「權證商品特性」
/// https://www.twse.com.tw/downloads/zh/stockSearch/warrant_introduce_zh.pdf
/// and 證券櫃檯買賣中心「投資權證 QA」, under
/// https://www.tpex.org.tw/storage/warrant/
final _warrant = RegExp(r'^(?:0[3-8]|7[0-3])[0-9]{3}[0-9BCFPQTUXY]$');

/// Real estate investment trusts (不動產投資信託受益證券): 01001T. Source:
/// 「中華民國證券市場編碼原則」(2022-01-18), point 17, retrieved 2027-01-02:
/// https://www.twse.com.tw/downloads/zh/products/stock_cod.pdf
final _realEstateTrust = RegExp(r'^01[0-9]{3}T$');

/// Convertible and exchangeable bonds (轉換公司債, 交換公司債): the four
/// figures of a company's shares and the bond's number, 1 to 99 or 01 to
/// 09 (23301, 233012). Six figures that are a warrant's or a receipt's are
/// taken for those first, as the code alone does not say. Source: points 5
/// and 6 of the same.
final _convertibleBond = RegExp(r'^[1-9][0-9]{3}(?:[1-9]|[1-9][0-9]|0[1-9])$');

/// ETFs quoted in a foreign currency (外幣): a fund's other code beside its
/// NT$ one, its last letter K, or M leveraged, S inverse, C of bonds and V
/// of futures (00668K beside 00668). Source: 臺灣證券交易所「ETF編碼」
/// (2025-05-05), retrieved 2027-01-02:
/// https://www.twse.com.tw/downloads/zh/ETF/ETFcode.pdf
final _foreignEtf = RegExp(r'^00[0-9]{3}[CKMSV]$');

/// [code] as the exchanges write it: no spaces, upper case, without a
/// `.TW` or `.TWO` ending.
String tidyStockCode(String code) => code
    .trim()
    .toUpperCase()
    .replaceAll(RegExp(r'\s+'), '')
    .replaceFirst(RegExp(r'\.TWO?$'), '');

/// Whether [code] is one the exchanges' day lists have a close of.
bool isTaiwanSymbol(String code) => _taiwanSymbol.hasMatch(code);

/// Whether the exchanges quote [code] in a foreign currency: its price is
/// no amount of NT$, and nothing here converts one.
bool quotedInForeignCurrency(String code) =>
    _foreignEtf.hasMatch(tidyStockCode(code));

/// What [code] is, for its securities tax: codes starting with 00 are
/// ETFs, those ending in B bond ETFs that follow an index (C in a foreign
/// currency), and those ending in D actively managed bond ETFs. Leveraged
/// and inverse bond ETFs (L, R) are plain ETFs: the bond ETFs' exemption
/// leaves them out. Depositary receipts start with 91 and ETNs with 02.
InstrumentKind instrumentKindOf(String code) {
  final tidy = tidyStockCode(code);
  if (_receiptOrNote.hasMatch(tidy)) return InstrumentKind.receiptOrNote;
  if (_warrant.hasMatch(tidy)) return InstrumentKind.warrant;
  if (_realEstateTrust.hasMatch(tidy)) return InstrumentKind.realEstateTrust;
  if (_convertibleBond.hasMatch(tidy)) return InstrumentKind.convertibleBond;
  if (!tidy.startsWith('00')) return InstrumentKind.stock;
  return switch (tidy[tidy.length - 1]) {
    'B' || 'C' => InstrumentKind.bondEtf,
    'D' => InstrumentKind.activeBondEtf,
    _ => InstrumentKind.etf,
  };
}

/// Whether [code] is an ETF of any kind, bond ETFs included: the one rule
/// the screens group holdings by.
bool isEtf(String code) => switch (instrumentKindOf(code)) {
  InstrumentKind.etf ||
  InstrumentKind.bondEtf ||
  InstrumentKind.activeBondEtf => true,
  InstrumentKind.stock ||
  InstrumentKind.receiptOrNote ||
  InstrumentKind.warrant ||
  InstrumentKind.realEstateTrust ||
  InstrumentKind.convertibleBond => false,
};
