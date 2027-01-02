import 'package:domain/data_exchange.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_import_export/src/calc/book_matches.dart';
import 'package:ledger_import_export/src/calc/import_lines.dart';

import '../support/fake_book.dart';

final _day = DateTime.utc(2026, 9, 18);

Entry _entry(
  String id, {
  EntryType type = EntryType.expense,
  int amount = 120,
  String merchant = '',
  EntryMark? mark,
  String? refundOf,
}) => Entry(
  id: id,
  date: _day,
  type: type,
  amount: amount,
  account: 'cash',
  category: type == EntryType.expense ? '飲食日常' : otherIncomeCategory,
  merchant: merchant,
  refundOf: refundOf,
  mark: mark,
);

ReadLine _line(FakeBook book, {String merchant = '', int amount = 120}) =>
    ReadLine(
      line: 2,
      cell: (column) => column == ExchangeColumn.merchant ? merchant : '',
      day: _day,
      account: 'cash',
      from: book.account('cash'),
      amount: amount,
      note: '',
      kind: LineKind.expense,
      into: null,
      named: LineKind.expense,
      mark: LineMark.readAsSpending,
      dayTrade: false,
      fileId: '',
      id: 'new',
      blank: false,
    );

void main() {
  group('the entry of the book a line is', () {
    test('two the same stand for two lines, not for a third', () {
      final matches = BookMatches(
        FakeBook(entries: [_entry('a'), _entry('b')]),
      );
      final found = <String?>[];
      for (var i = 0; i < 3; i++) {
        final held = matches.heldAs(_entry('new'));
        found.add(held?.id);
        if (held != null) matches.claim(held, asSpending: false);
      }
      expect(found, ['a', 'b', null]);
    });

    test('the same shop\'s first, else one naming none, never another\'s', () {
      final matches = BookMatches(
        FakeBook(
          entries: [
            _entry('here', merchant: '測試早餐'),
            _entry('none'),
            _entry('there', merchant: '測試書店'),
          ],
        ),
      );
      Entry? next() => matches.heldAs(_entry('new', merchant: '測試早餐'));
      expect(next()!.id, 'here');
      matches.claim(next()!, asSpending: false);
      expect(next()!.id, 'none');
      matches.claim(next()!, asSpending: false);
      expect(next(), isNull);
    });

    test('one marked 改記支出 only for a line so marked', () {
      final marked = _entry('m', mark: EntryMark.readAsSpending);
      final matches = BookMatches(FakeBook(entries: [marked]));
      expect(matches.heldAs(_entry('new')), isNull);
      expect(
        matches.heldAs(_entry('new', mark: EntryMark.readAsSpending)),
        same(marked),
      );
    });
  });

  group('the spending a positive 支出 was booked as', () {
    test('is one marked so, and not given back', () {
      final book = FakeBook(
        entries: [
          _entry('plain'),
          _entry('m', mark: EntryMark.readAsSpending),
        ],
      );
      expect(BookMatches(book).bookedAsSpending(_line(book))!.id, 'm');
      book.entries.add(_entry('r', type: EntryType.income, refundOf: 'm'));
      expect(BookMatches(book).bookedAsSpending(_line(book)), isNull);
    });

    test('is the same shop\'s first, else one naming none', () {
      final book = FakeBook(
        entries: [
          _entry('none', mark: EntryMark.readAsSpending),
          _entry('here', mark: EntryMark.readAsSpending, merchant: '測試早餐'),
          _entry('none too', mark: EntryMark.readAsSpending),
        ],
      );
      final matches = BookMatches(book);
      Entry? next() => matches.bookedAsSpending(_line(book, merchant: '測試早餐'));
      expect(next()!.id, 'here');
      matches.claim(next()!, asSpending: true);
      expect(next()!.merchant, isEmpty);
    });

    test('is no purchase for a refund to take back', () {
      final plain = _entry('plain');
      final matches = BookMatches(FakeBook(entries: [plain]));
      expect(matches.readAsSpending(plain), isFalse);
      expect(
        matches.readAsSpending(_entry('m', mark: EntryMark.readAsSpending)),
        isTrue,
      );
      matches.claim(plain, asSpending: true);
      expect(matches.readAsSpending(plain), isTrue);
    });
  });

  group('the other way round', () {
    test('spending for income of the same shop, once', () {
      final held = _entry('a', merchant: '測試早餐');
      final matches = BookMatches(FakeBook(entries: [held]));
      final made = _entry('new', type: EntryType.income);
      expect(matches.heldTheOtherWay(made, '測試早餐', {}), same(held));
      expect(matches.heldTheOtherWay(made, '測試書店', {}), isNull);
      expect(matches.heldTheOtherWay(made, '測試早餐', {'a'}), isNull);
      matches.claim(held, asSpending: false);
      expect(matches.heldTheOtherWay(made, '測試早餐', {}), isNull);
    });

    test('a refund is of its purchase\'s shop, and never that purchase', () {
      final bought = _entry('p', merchant: '測試早餐', amount: 500);
      final back = _entry('r', type: EntryType.income, refundOf: 'p');
      final matches = BookMatches(FakeBook(entries: [bought, back]));
      expect(matches.heldTheOtherWay(_entry('new'), '測試早餐', {}), same(back));
      expect(
        matches.heldTheOtherWay(
          _entry('new', type: EntryType.income, amount: 500, refundOf: 'p'),
          '測試早餐',
          {},
        ),
        isNull,
      );
    });
  });
}
