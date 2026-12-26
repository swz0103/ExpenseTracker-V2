import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../baseline/baseline_ledger.dart';

/// What a search finds an entry by.
void main() {
  Entry of(
    String id,
    int amount, {
    String account = 'bank',
    String category = '飲食',
    List<(String, int)> parts = const [],
  }) => Entry(
    id: id,
    date: day(2026, 12, 20),
    type: EntryType.expense,
    amount: amount,
    account: account,
    category: category,
    merchant: '賣場',
    parts: parts,
  );
  final ledger = ledgerOf(
    today: day(2026, 12, 21),
    accounts: const [
      Account('bank', '銀行', AccountKind.bank, 0),
      Account('usd', '美元', AccountKind.bank, 0, currency: 'USD'),
    ],
    entries: [
      of('rent', 12000),
      of('few', 1200),
      of('dollars', 123450, account: 'usd'),
      of('split', 300, parts: const [('飲食', 200), ('購物', 100)]),
    ],
  );
  Set<String> found(String words, {bool amounts = true}) => {
    for (final e in ledger.searchService.search(words, amounts: amounts)) e.id,
  };

  test('its amount, typed plainly or as the app writes it', () {
    for (final words in ['12000', '12,000', '−12,000', '-12000', '１２，０００']) {
      expect(found(words), {'rent'}, reason: words);
    }
    for (final words in ['1234.50', '1,234.50']) {
      expect(found(words), {'dollars'}, reason: words);
    }
  });

  test('not a part of its amount, nor with commas elsewhere', () {
    for (final words in ['12,00', '12,0', '1,2000', '12,000,', ',']) {
      expect(found(words), isEmpty, reason: words);
    }
    expect(found('12,000', amounts: false), isEmpty);
  });

  test('each category it is split into', () {
    expect(found('購物'), {'split'});
    expect(found('飲食'), {'rent', 'few', 'dollars', 'split'});
  });

  test('something repeating by its amount, the same way', () {
    bool costs(String words) =>
        ledger.searchService.isAmount(words, 12000, 'bank');
    expect(costs('12,000'), isTrue);
    expect(costs('12000'), isTrue);
    expect(costs('12,00'), isFalse);
    expect(ledger.searchService.isAmount('1,234.50', 123450, 'usd'), isTrue);
  });
}
