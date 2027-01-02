import 'package:core/foundation_values.dart' show BusinessDate;
import 'package:domain/data_exchange.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_import_export/src/calc/exchange_cells.dart';

Entry entry(
  String id,
  EntryType type, {
  int day = 3,
  int shares = 0,
  bool split = false,
  String? refundOf,
}) => Entry(
  id: id,
  date: DateTime.utc(2026, 10, day),
  type: type,
  amount: 100,
  account: 'bank',
  category: '飲食',
  shares: shares,
  split: split,
  refundOf: refundOf,
);

void main() {
  test('each kind of entry is written as its kind of line', () {
    expect(lineKindOf(entry('a', EntryType.expense)), LineKind.expense);
    expect(lineKindOf(entry('a', EntryType.income)), LineKind.income);
    expect(
      lineKindOf(entry('a', EntryType.income, refundOf: 'b')),
      LineKind.refund,
    );
    expect(lineKindOf(entry('a', EntryType.transfer)), LineKind.transfer);
    expect(lineKindOf(entry('a', EntryType.buy)), LineKind.buy);
    expect(lineKindOf(entry('a', EntryType.sell)), LineKind.sell);
    expect(
      lineKindOf(entry('a', EntryType.dividend, shares: 10, split: true)),
      LineKind.split,
    );
    expect(
      lineKindOf(entry('a', EntryType.dividend, shares: -10)),
      LineKind.cut,
    );
    expect(
      lineKindOf(entry('a', EntryType.dividend, shares: 10)),
      LineKind.stock,
    );
    expect(lineKindOf(entry('a', EntryType.dividend)), LineKind.cash);
  });

  test('a kind of account is written and read back as itself', () {
    for (final kind in AccountKind.values) {
      expect(accountKindOf(fileAccountKindOf(kind)), kind);
    }
    expect(accountKindOf(null), isNull);
  });

  test('a mark is written and read back as itself', () {
    expect(lineMarkOf(null), isNull);
    expect(entryMarkOf(null), isNull);
    for (final mark in EntryMark.values) {
      // Of 過往投資 alone, which no file holds.
      final held = mark == EntryMark.undated ? null : mark;
      expect(entryMarkOf(lineMarkOf(mark)), held);
    }
  });

  test('a file holds a book by day, a refund after its day\'s spending, '
      'and otherwise in the order given', () {
    final refund = entry('r', EntryType.income, refundOf: 's');
    final spent = entry('s', EntryType.expense);
    final later = entry('l', EntryType.expense, day: 4);
    final earlier = entry('e', EntryType.expense, day: 2);
    final again = entry('t', EntryType.expense);
    expect(
      [
        for (final e in exportOrder([later, refund, spent, earlier, again]))
          e.id,
      ],
      ['e', 's', 't', 'r', 'l'],
    );
  });

  test('a line\'s day is a UTC midnight; a refused one is none', () {
    expect(
      utcDayOf(DayRead(BusinessDate.of(DateTime.utc(2026, 10, 3)))),
      DateTime.utc(2026, 10, 3),
    );
    expect(utcDayOf(const DayRefused(DayProblem.unreadable)), isNull);
  });
}
