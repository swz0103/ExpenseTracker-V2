import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_investments/src/calc/past_drafts.dart';
import 'package:ledger_investments/src/calc/past_splits.dart';

void main() {
  final today = DateTime.utc(2027, 1, 1);
  DateTime on(int year, int month, int day) => DateTime.utc(year, month, day);

  Entry past(
    EntryType type,
    DateTime? day,
    int shares, {
    String code = '0050',
    bool split = false,
  }) => pastTrade(
    id: '$type $day $shares',
    type: type,
    code: code,
    shares: shares,
    day: day,
    undated: () => on(2025, 6, 19),
    amount: type == EntryType.dividend ? 0 : shares * 100,
    split: split,
  );
  Entry own(EntryType type, DateTime day, int shares, {bool split = false}) =>
      Entry(
        id: 'own $type $day $shares',
        date: day,
        type: type,
        amount: type == EntryType.dividend ? 0 : shares * 100,
        account: 'broker',
        category: investmentCategory,
        holding: '0050',
        shares: shares,
        split: split,
      );

  List<(DateTime, int, bool)> kept(
    List<Entry> trades, {
    String code = '0050',
  }) => [
    for (final e in splitsKept(code, trades, today: today))
      (e.date, e.shares, e.split),
  ];

  test('shares bought before a split become what it made of them', () {
    final trades = [
      past(EntryType.buy, on(2024, 1, 5), 100),
      past(EntryType.buy, on(2024, 3, 5), 50),
      past(EntryType.sell, on(2025, 1, 5), 30),
      // In the new shares already, the day it traded again.
      past(EntryType.buy, on(2025, 6, 18), 40),
      past(EntryType.buy, null, 500),
    ];
    final [split] = splitsKept('0050', trades, today: today);
    expect(
      (split.date, split.shares, split.split),
      (on(2025, 6, 17), 360, true),
    );
    expect(split.account, pastInvestmentsId);
    expect(split.amount, 0);
    expect(isKeptSplit(split), isTrue);
    expect(isKeptSplit(trades.first), isFalse);
    // Worked out again beside itself: the same one, under the same id.
    final [again] = splitsKept('0050', [...trades, split], today: today);
    expect((again.id, again.shares), (split.id, 360));
  });

  test('none for a stock not split, nor bought since', () {
    final since = [past(EntryType.buy, on(2025, 6, 18), 40)];
    expect(kept(since), isEmpty);
    expect(splitsSince('0050', since, today: today), isEmpty);
    expect(
      kept([
        past(EntryType.buy, on(2024, 1, 5), 100, code: '2330'),
      ], code: '2330'),
      isEmpty,
    );
    // The book's own alone is the person's to write.
    expect(kept([own(EntryType.buy, on(2025, 1, 5), 100)]), isEmpty);
    // Sold before it.
    expect(
      kept([
        past(EntryType.buy, on(2024, 1, 5), 100),
        past(EntryType.sell, on(2025, 1, 5), 100),
      ]),
      isEmpty,
    );
  });

  test('what the book says of the split already is not added again', () {
    final bought = [
      past(EntryType.buy, on(2024, 1, 5), 100),
      own(EntryType.buy, on(2025, 1, 5), 10),
    ];
    // The account's own 10 shares split in the book: 30 of the 330.
    expect(
      kept([
        ...bought,
        own(EntryType.dividend, on(2025, 6, 20), 30, split: true),
      ]),
      [(on(2025, 6, 17), 300, true)],
    );
    // All of it written by hand.
    expect(
      kept([
        ...bought,
        past(EntryType.dividend, on(2025, 6, 18), 330, split: true),
      ]),
      isEmpty,
    );
  });

  test('shares joined into fewer are taken', () {
    expect(
      kept([
        past(EntryType.buy, on(2024, 1, 5), 1000, code: '00676R'),
      ], code: '00676R'),
      [(on(2025, 2, 18), -834, false)],
    );
  });

  group('a day not remembered', () {
    DateTime undated(List<Entry> trades, {String code = '2330'}) =>
        undatedDay(code, trades, today: today, began: on(2026, 9, 1));

    test('is before all else the book has', () {
      expect(undated([]), on(2026, 8, 31));
      expect(
        undated([past(EntryType.sell, on(2026, 5, 2), 1, code: '2330')]),
        on(2026, 5, 1),
      );
      expect(undatedDay('2330', [], today: today), on(2026, 12, 31));
      // One so dated already is not of the book's days: asked again, the
      // day stays where it was.
      expect(
        undated([past(EntryType.buy, null, 1, code: '2330')]),
        on(2026, 8, 31),
      );
    });

    test('is after the last change of its shares', () {
      expect(undated([], code: '0050'), on(2025, 6, 19));
      expect(
        undated([own(EntryType.dividend, on(2026, 10, 2), 5)]),
        on(2026, 10, 3),
      );
      expect(undated([own(EntryType.dividend, today, 5)]), today);
    });
  });

  test('what is held of them is no more than is held in all', () {
    final trades = [
      past(EntryType.buy, on(2024, 1, 5), 100),
      past(EntryType.sell, on(2024, 2, 5), 20),
    ];
    expect(pastSharesHeld(trades, 500), 80);
    expect(pastSharesHeld(trades, 30), 30);
    expect(pastSharesHeld(const [], 30), 0);
  });
}
