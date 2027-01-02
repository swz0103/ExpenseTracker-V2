import 'package:ledger_trade_costs/model/trade_values.dart';
import 'package:ledger_trade_costs/rules/instruments.dart';
import 'package:test/test.dart';

void main() {
  test('codes are tidied as the exchanges write them', () {
    expect(tidyStockCode(' 2330.tw '), '2330');
    expect(tidyStockCode('00679b.TWO'), '00679B');
    expect(tidyStockCode('00 50'), '0050');
  });

  test('only codes the exchanges quote are Taiwan symbols', () {
    for (final code in ['2330', '2881A', '0050', '00679B', '00631L']) {
      expect(isTaiwanSymbol(code), isTrue, reason: code);
    }
    // Receipts, notes, a real estate trust and 台新新光己特.
    for (final code in ['910322', '020028', '02001L', '01001T', '2887Z1']) {
      expect(isTaiwanSymbol(code), isTrue, reason: code);
    }
    // Warrants: TWSE's day list leaves them out.
    for (final code in ['030001', '03001P', '712345', '0050B1', '910322A']) {
      expect(isTaiwanSymbol(code), isFalse, reason: code);
    }
    for (final code in ['AAPL', '0123', '12345', '']) {
      expect(isTaiwanSymbol(code), isFalse, reason: code);
    }
  });

  test('the kind follows the code', () {
    expect(instrumentKindOf('2330'), InstrumentKind.stock);
    expect(instrumentKindOf('0050'), InstrumentKind.etf);
    expect(instrumentKindOf('00679b'), InstrumentKind.bondEtf);
    expect(instrumentKindOf('00980d'), InstrumentKind.activeBondEtf);
    // 國泰20年美債+櫃U, quoted in US dollars.
    expect(instrumentKindOf('00687C'), InstrumentKind.bondEtf);
    // Leveraged and inverse bond ETFs, active stock ETFs and balanced ones.
    for (final code in ['00680L', '00681R', '00980A', '00980T']) {
      expect(instrumentKindOf(code), InstrumentKind.etf, reason: code);
    }
  });

  test('depositary receipts and ETNs are neither shares nor ETFs', () {
    // 美德醫療-DR, 康師傅-DR; 富邦特選蘋果N, 富邦蘋果正二N.
    for (final code in ['9103', '910322', '020000', '02001l.tw']) {
      expect(
        instrumentKindOf(code),
        InstrumentKind.receiptOrNote,
        reason: code,
      );
      expect(isEtf(code), isFalse, reason: code);
    }
    // Shares whose codes begin alike: 9110 is a receipt, 9904 is not; 91
    // and 02 alone are no codes of theirs.
    for (final code in ['9904', '9188A', '91', '0200', '912']) {
      expect(instrumentKindOf(code), InstrumentKind.stock, reason: code);
    }
  });

  test('warrants and real estate trusts are neither shares nor ETFs', () {
    // Of TWSE and of TPEx: calls, puts, those on foreign shares, and bull
    // and bear ones.
    for (final code in [
      '030001',
      '089999',
      '03001p.tw',
      '08999T',
      '03001F',
      '03001Q',
      '03001C',
      '03001B',
      '03001X',
      '03001Y',
      '700000',
      '739999',
      '73001U',
    ]) {
      expect(instrumentKindOf(code), InstrumentKind.warrant, reason: code);
      expect(isEtf(code), isFalse, reason: code);
    }
    // 土銀富邦R1.
    expect(instrumentKindOf('01001T'), InstrumentKind.realEstateTrust);
    expect(isEtf('01001T'), isFalse);
    // Shares whose codes begin alike, and codes of none.
    for (final code in ['7011', '7300', '7300A', '740000', '03001', '01001']) {
      expect(instrumentKindOf(code), InstrumentKind.stock, reason: code);
    }
  });

  test('an ETF quoted in a foreign currency is told by its last letter', () {
    // 國泰美國道瓊+U, 國泰20年美債+櫃U; M, S and V for the leveraged, the
    // inverse and the futures ones.
    for (final code in ['00668K', '00687c.two', '00631M', '00632S', '00642V']) {
      expect(quotedInForeignCurrency(code), isTrue, reason: code);
      expect(isEtf(code), isTrue, reason: code);
    }
    // The same funds in NT\$, and a preferred share, 富邦金甲特丙.
    for (final code in ['00668', '00687B', '00631L', '0050', '2881C']) {
      expect(quotedInForeignCurrency(code), isFalse, reason: code);
    }
  });

  test('ETFs of every kind, bond ETFs included, are ETFs', () {
    expect(isEtf('0050'), isTrue);
    expect(isEtf('00679B'), isTrue);
    expect(isEtf('00980D'), isTrue);
    expect(isEtf(' 00631l.tw '), isTrue);
    expect(isEtf('2330'), isFalse);
    expect(isEtf('2881A'), isFalse);
  });
}
