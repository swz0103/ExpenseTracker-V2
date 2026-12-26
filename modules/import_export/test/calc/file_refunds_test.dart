import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_import_export/src/calc/book_matches.dart';
import 'package:ledger_import_export/src/calc/file_refunds.dart';

import '../support/fake_book.dart';

DateTime _september(int day) => DateTime.utc(2026, 9, day);

Entry _bought(
  String id,
  int day, {
  int amount = 500,
  String merchant = '測試書店',
  EntryMark? mark,
}) => Entry(
  id: id,
  date: _september(day),
  type: EntryType.expense,
  amount: amount,
  account: 'cash',
  category: '飲食日常',
  merchant: merchant,
  mark: mark,
);

Entry _back(String id, String of, int amount) => Entry(
  id: id,
  date: _september(20),
  type: EntryType.income,
  amount: amount,
  account: 'cash',
  category: '飲食日常',
  refundOf: of,
);

FileRefunds _of(List<Entry> entries, {BookMatches? matches}) {
  final book = FakeBook(entries: entries);
  return FileRefunds(book, matches ?? BookMatches(book));
}

void main() {
  test('what is left counts the refunds of the book and of the file', () {
    final bought = _bought('p', 1);
    final refunds = _of([bought, _back('r', 'p', 100)]);
    expect(refunds.left(bought), 400);
    refunds.add(_back('new', 'p', 150));
    expect(refunds.left(bought), 250);
    expect([for (final e in refunds.of(bought)) e.id], ['r', 'new']);
  });

  test('the latest up to the day, with that much left', () {
    final refunds = _of([
      _bought('early', 1),
      _bought('small', 10, amount: 80),
      _bought('late', 25),
    ]);
    String? latest(int amount, {int day = 20, String? shop}) =>
        refunds.latest('cash', shop, _september(day), amount)?.id;
    expect(latest(80), 'small');
    expect(latest(300), 'early');
    expect(latest(300, day: 25), 'late');
    expect(latest(600, day: 25), isNull);
    expect(latest(300, shop: '測試書店'), 'early');
    expect(latest(300, shop: '測試早餐'), isNull);
  });

  test('of one day, the first written, the book\'s before the file\'s', () {
    final refunds = _of([_bought('a', 5), _bought('b', 5)])
      ..add(_bought('file', 5));
    String? latest() => refunds.latest('cash', null, _september(5), 500)?.id;
    expect(latest(), 'a');
    refunds.add(_back('r1', 'a', 500));
    expect(latest(), 'b');
    refunds.add(_back('r2', 'b', 500));
    expect(latest(), 'file');
    // Spending added once the index is made is found as well.
    refunds
      ..add(_back('r3', 'file', 500))
      ..add(_bought('later', 5));
    expect(latest(), 'later');
  });

  test('never the spending a positive 支出 was booked as', () {
    final plain = _bought('p', 5);
    final book = FakeBook(
      entries: [
        plain,
        _bought('m', 6, mark: EntryMark.readAsSpending),
      ],
    );
    final matches = BookMatches(book);
    final refunds = FileRefunds(book, matches);
    expect(refunds.latest('cash', null, _september(9), 500), same(plain));
    matches.claim(plain, asSpending: true);
    expect(refunds.latest('cash', null, _september(9), 500), isNull);
  });

  test('twins are the book\'s same purchases nothing was given back of', () {
    final refunds = _of([
      _bought('a', 5),
      _bought('b', 5),
      _bought('other', 5, amount: 90),
      _bought('marked', 5, mark: EntryMark.readAsSpending),
      _back('r', 'a', 10),
    ])..add(_bought('file', 5));
    List<String> twins() => [
      for (final e in refunds.twins('cash', '測試書店', _september(5), 500, ''))
        e.id,
    ];
    expect(twins(), ['b']);
    refunds.add(_back('new', 'b', 10));
    expect(twins(), isEmpty);
    expect(refunds.twins('cash', '測試早餐', _september(5), 500, ''), isEmpty);
  });
}
