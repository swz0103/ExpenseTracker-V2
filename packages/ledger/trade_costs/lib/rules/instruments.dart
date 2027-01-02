import '../model/trade_values.dart';

/// The codes TWSE and TPEx quote: ordinary and preferred shares (2330,
/// 2881A) and ETFs, bond, leveraged and inverse ones included (0050,
/// 00679B, 00631L).
final _taiwanSymbol = RegExp(r'^(?:[1-9][0-9]{3}|00[0-9]{2,4})[A-Z]?$');

/// Taiwan depositary receipts (9103, 910322) and exchange-traded notes
/// (020000, 02001L).
final _receiptOrNote = RegExp(
  r'^(?:91[0-9]{2}(?:[0-9]{2})?|02[0-9]{3}[0-9A-Z])$',
);

/// [code] as the exchanges write it: no spaces, upper case, without a
/// `.TW` or `.TWO` ending.
String tidyStockCode(String code) => code
    .trim()
    .toUpperCase()
    .replaceAll(RegExp(r'\s+'), '')
    .replaceFirst(RegExp(r'\.TWO?$'), '');

/// Whether the exchanges quote [code].
bool isTaiwanSymbol(String code) => _taiwanSymbol.hasMatch(code);

/// What [code] is, for its securities tax: codes starting with 00 are
/// ETFs, those ending in B bond ETFs that follow an index, and those
/// ending in D actively managed bond ETFs. Leveraged and inverse bond ETFs
/// (L, R) are plain ETFs: the bond ETFs' exemption leaves them out.
/// Depositary receipts start with 91 and ETNs with 02.
InstrumentKind instrumentKindOf(String code) {
  final tidy = tidyStockCode(code);
  if (_receiptOrNote.hasMatch(tidy)) return InstrumentKind.receiptOrNote;
  if (!tidy.startsWith('00')) return InstrumentKind.stock;
  return switch (tidy[tidy.length - 1]) {
    'B' => InstrumentKind.bondEtf,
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
  InstrumentKind.stock || InstrumentKind.receiptOrNote => false,
};
