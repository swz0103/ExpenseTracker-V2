/// A small buy written in the composer: the fee it brings in is the
/// broker's least fee when 0.1425% after the discount comes to less, and
/// that is what the bank pays.
library;

import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/ledger_data_source.dart';
import 'package:expense_tracker/src/features/entries/model/compose_form.dart';
import 'package:flutter_test/flutter_test.dart';

final class _Nowhere implements LedgerDataSource {
  @override
  Future<void> keep(WriteBatch batch) async {}
  @override
  Future<Ledger> load() => throw UnimplementedError();
}

Ledger _book() => Ledger(
  today: DateTime.utc(2026, 10, 20),
  accounts: const [Account('bank', '銀行', AccountKind.bank, 100000)],
  categories: starterCategories(),
  entries: const [],
  holdings: const [],
  budgets: const [],
  recurring: const [],
  dataSource: _Nowhere(),
);

/// A buy of [shares] of 0056 at [price] written in the composer and
/// saved as it brings in its fee; the entry kept.
Entry _buy(Ledger ledger, int shares, double price) {
  final form = ComposeForm(ledger, type: EntryType.buy)
    ..account = 'bank'
    ..holding = '0056';
  form
    ..setPrice(price)
    ..setShares(shares);
  ledger.entryCommands.save(form.buildAll());
  return ledger.entries.all.last;
}

void main() {
  test('a board lot whose fee comes to less than NT\$20 is charged '
      'NT\$20, and the bank pays it', () {
    final ledger = _book();
    // 1,000 shares at NT$10: 10,000 x 0.1425% x 6折 = 8.55, below the
    // NT$20 a board lot pays at least.
    final kept = _buy(ledger, 1000, 10);
    expect((kept.amount, kept.fee), (10000, 20));
    expect(ledger.balanceService.balance('bank'), 100000 - 10020);
  });

  test('a board lot whose fee comes to more is charged what it comes '
      'to, rounded down', () {
    final ledger = _book();
    // 1,000 shares at NT$50: 50,000 x 0.1425% x 6折 = 42.75 → 42.
    final kept = _buy(ledger, 1000, 50);
    expect((kept.amount, kept.fee), (50000, 42));
  });

  test('an odd lot pays its own least fee, NT\$1', () {
    final ledger = _book();
    // 10 shares at NT$30: 300 x 0.1425% x 6折 = 0.26, below NT$1.
    final kept = _buy(ledger, 10, 30);
    expect((kept.amount, kept.fee), (300, 1));
  });
}
