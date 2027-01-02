import 'dart:io';

import 'package:core/foundation_values.dart';
import 'package:ledger_trade_costs/calc/charges.dart';
import 'package:ledger_trade_costs/model/trade_values.dart';
import 'package:test/test.dart';

void main() {
  final twd = Currency.of('TWD');
  Money ntd(int units) => Money(twd, BigInt.from(units));
  ShareQuantity shares(String text) => ShareQuantity.parse(text);
  Matcher fails(InvestmentError code) => throwsA(
    isA<InvestmentException>().having((error) => error.code, 'code', code),
  );

  test('the fee is 0.1425% after discount, rounded down, with minimums', () {
    // 0.1425% is 1425 millionths.
    expect(fullFeePerMillion, 1425);
    final full = TaiwanTradeCharges();
    expect(full.fee(ntd(100000), shares('1000')), ntd(142));
    expect(full.fee(ntd(5000), shares('1000')), ntd(20));
    // An odd lot only pays the odd-lot minimum.
    expect(full.fee(ntd(5000), shares('10')), ntd(7));
    final discounted = TaiwanTradeCharges(discountBasisPoints: 2800);
    expect(discounted.fee(ntd(100000), shares('1000')), ntd(39));
    expect(discounted.fee(ntd(300), shares('3')), ntd(1));
    expect(full.fee(ntd(0), shares('1')), ntd(0));
  });

  test('sell tax depends on the instrument and day trading', () {
    final charges = TaiwanTradeCharges();
    Money tax(InstrumentKind kind, {bool dayTrade = false, BusinessDate? on}) =>
        charges.sellTax(
          ntd(100000),
          shares('1000'),
          kind: kind,
          tradedOn: on ?? BusinessDate(2026, 10, 5),
          dayTrade: dayTrade,
        );
    expect(tax(InstrumentKind.stock), ntd(300));
    expect(tax(InstrumentKind.stock, dayTrade: true), ntd(150));
    expect(tax(InstrumentKind.etf), ntd(100));
    expect(tax(InstrumentKind.etf, dayTrade: true), ntd(100));
    // Depositary receipts and ETNs: 0.1%, sold the same day or not.
    expect(tax(InstrumentKind.receiptOrNote), ntd(100));
    expect(tax(InstrumentKind.receiptOrNote, dayTrade: true), ntd(100));
    // So do warrants; real estate trusts pay none, in any year.
    expect(tax(InstrumentKind.warrant), ntd(100));
    expect(tax(InstrumentKind.warrant, dayTrade: true), ntd(100));
    expect(tax(InstrumentKind.realEstateTrust), ntd(0));
    expect(
      tax(InstrumentKind.realEstateTrust, on: BusinessDate(2040, 1, 2)),
      ntd(0),
    );
    // Convertible bonds are exempt through 2036, then pay 0.1%.
    const bond = InstrumentKind.convertibleBond;
    expect(tax(bond), ntd(0));
    expect(tax(bond, on: BusinessDate(2016, 1, 4)), ntd(0));
    expect(tax(bond, on: BusinessDate(2037, 1, 5)), ntd(100));
    // Bond ETFs are exempt from 2017 through 2036.
    expect(tax(InstrumentKind.bondEtf), ntd(0));
    expect(
      tax(InstrumentKind.bondEtf, on: BusinessDate(2016, 12, 30)),
      ntd(100),
    );
    expect(tax(InstrumentKind.bondEtf, on: BusinessDate(2027, 1, 4)), ntd(0));
    expect(tax(InstrumentKind.bondEtf, on: BusinessDate(2037, 1, 5)), ntd(100));
    // Actively managed ones only from 2027.
    const active = InstrumentKind.activeBondEtf;
    expect(tax(active), ntd(100));
    expect(tax(active, on: BusinessDate(2027, 1, 4)), ntd(0));
    expect(tax(active, on: BusinessDate(2037, 1, 5)), ntd(100));
  });

  test('rates follow the trade date, not today', () {
    final charges = TaiwanTradeCharges();
    Money dayTrade(BusinessDate on) => charges.sellTax(
      ntd(100000),
      shares('1000'),
      kind: InstrumentKind.stock,
      tradedOn: on,
      dayTrade: true,
    );
    expect(dayTrade(BusinessDate(2017, 4, 27)), ntd(300));
    expect(dayTrade(BusinessDate(2017, 4, 28)), ntd(150));
    expect(dayTrade(BusinessDate(2027, 12, 31)), ntd(150));
    expect(dayTrade(BusinessDate(2028, 1, 3)), ntd(300));
    expect(
      () => dayTrade(BusinessDate(2015, 12, 31)),
      fails(InvestmentError.invalidInput),
    );
    final premium2020 = supplementaryPremium(
      ntd(30000),
      paidOn: BusinessDate(2020, 8, 1),
    );
    expect(premium2020, ntd(573));
  });

  test('bad inputs are refused', () {
    final charges = TaiwanTradeCharges();
    expect(
      () => charges.fee(Money.parse(Currency.of('USD'), '10'), shares('1')),
      fails(InvestmentError.currencyMismatch),
    );
    expect(
      () => charges.fee(ntd(100), shares('0.5')),
      fails(InvestmentError.fractionalShares),
    );
    expect(
      () => TaiwanTradeCharges(discountBasisPoints: 0),
      fails(InvestmentError.invalidInput),
    );
  });

  test('the NHI premium applies from NT\$20,000, up to NT\$10 million', () {
    final paidOn = BusinessDate(2026, 8, 1);
    expect(supplementaryPremium(ntd(19999), paidOn: paidOn), ntd(0));
    expect(supplementaryPremium(ntd(20000), paidOn: paidOn), ntd(422));
    expect(supplementaryPremium(ntd(12345678), paidOn: paidOn), ntd(211000));
  });

  test('a board lot is 1,000 shares: one fewer pays the odd-lot minimum', () {
    expect(boardLotShares, 1000);
    final charges = TaiwanTradeCharges();
    expect(charges.fee(ntd(1000), shares('1000')), ntd(20));
    expect(charges.fee(ntd(1000), shares('999')), ntd(1));
  });

  test('the premium cap and the board lot are not written in the '
      'functions again', () {
    final source = File('lib/calc/charges.dart').readAsStringSync();
    expect(source, isNot(contains('10000000')));
    expect(source, isNot(contains('BigInt.from(1000)')));
    expect(source, contains('BigInt.from(rates.premiumCap)'));
    expect(source, contains('BigInt.from(boardLotShares)'));
  });

  test('a negative amount traded is refused', () {
    expect(
      () => TaiwanTradeCharges().fee(ntd(-1), shares('1')),
      fails(InvestmentError.invalidInput),
    );
  });

  test('a broker may charge no minimum', () {
    final none = TaiwanTradeCharges(minimumFee: 0, oddLotMinimumFee: 0);
    // 1,000 × 0.1425% = 1.425, rounded down: 1; no minimum lifts it.
    expect(none.fee(ntd(1000), shares('1000')), ntd(1));
    expect(none.fee(ntd(100), shares('1')), ntd(0));
  });
}
