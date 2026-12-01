/// Review 67 #1 and #2: a rate the board stopped quoting (PKG-02) is
/// named by the day it was kept from and marked as an estimate, never
/// called today's; a foreign to foreign transfer names both rates.
library;

import 'package:core/foundation_values.dart' show BusinessDate;
import 'package:core/fx/dated_figures.dart'
    show DatedFigures, FoundOn, MarketHistory;
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/entries/model/compose_form.dart';
import 'package:flutter_test/flutter_test.dart';

/// USD last on the 9/1 board, kept since; JPY on today's (12/1).
Ledger _stale() => Ledger(
  today: DateTime.utc(2026, 12, 1),
  accounts: const [
    Account('bank', '銀行', AccountKind.bank, 100000),
    Account('usd', '美元', AccountKind.bank, 0, currency: 'USD'),
    Account('jpy', '日圓', AccountKind.bank, 0, currency: 'JPY'),
  ],
  categories: const [],
  entries: const [],
  holdings: const [],
  budgets: const [],
  recurring: const [],
  rates: const {'USD': 30.0, 'JPY': 0.21},
  sellRates: const {'USD': 30.5, 'JPY': 0.22},
  history: MarketHistory(
    buying: DatedFigures({
      'USD': {BusinessDate(2026, 9, 1): 30.0},
      'JPY': {BusinessDate(2026, 12, 1): 0.21},
    }),
    selling: DatedFigures({
      'USD': {BusinessDate(2026, 9, 1): 30.5},
      'JPY': {BusinessDate(2026, 12, 1): 0.22},
    }),
  ),
);

const _kept = '以臺銀 9/1 即期買入 30 估算（之後的牌價沒有此幣別），請改成當日金額';

void main() {
  test('R67-1a: a kept rate is of its own day, an estimate, for today', () {
    final ledger = _stale();
    expect(ledger.marketData.rateOn('USD', DateTime.utc(2026, 12, 1)), (
      figure: 30.0,
      of: BusinessDate(2026, 9, 1),
      found: FoundOn.todayEarlierTooOld,
    ));
    final form = ComposeForm(ledger, type: EntryType.expense)..account = 'usd';
    form.setAmount(10000);
    expect(form.homeRateLine, _kept);
  });

  test('R67-1b: a day gone by is not "estimated at today\'s rate" with '
      'the 9/1 one', () {
    final form = ComposeForm(_stale(), type: EntryType.expense)
      ..account = 'usd'
      ..date = DateTime.utc(2026, 11, 20);
    form.setAmount(10000);
    expect(form.homeRateLine, _kept);
    expect(form.homeRateLine, isNot(contains('今日')));
  });

  test('a currency on today\'s board is still today\'s rate', () {
    final form = ComposeForm(_stale(), type: EntryType.expense)
      ..account = 'jpy';
    form.setAmount(10000);
    expect(form.homeRateLine, '臺銀即期買入 0.21');
  });

  test('R67-2: foreign to foreign names both rates, each with its day', () {
    final form = ComposeForm(_stale(), type: EntryType.transfer)
      ..account = 'usd'
      ..to = 'jpy';
    form.setAmount(10000);
    expect(form.receivedValue, 13636);
    expect(form.receivedRateLine, 'USD $_kept · JPY 臺銀即期賣出 0.22');
  });
}
