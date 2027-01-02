import 'package:ledger_entries/model/recurring.dart';
import 'package:test/test.dart';

Recurring _item({
  int day = 5,
  RepeatUnit unit = RepeatUnit.month,
  int every = 1,
  DateTime? start,
}) => Recurring(
  id: 'r',
  name: 'r',
  amount: 100,
  day: day,
  account: 'bank',
  category: '居家',
  unit: unit,
  every: every,
  start: start,
);

void main() {
  test('an item from before items had a start falls on its day every '
      'month, with no first day made up', () {
    final old = _item(day: 31);
    expect(old.datesIn(2024, 2), [DateTime.utc(2024, 2, 29)]);
    expect(old.datesIn(1999, 12), [DateTime.utc(1999, 12, 31)]);
  });

  test('a monthly item falls on its day, counted from its start', () {
    final item = _item(day: 10, every: 2, start: DateTime.utc(2026, 11, 1));
    expect(item.datesIn(2026, 11), [DateTime.utc(2026, 11, 10)]);
    expect(item.datesIn(2026, 12), isEmpty);
    expect(item.datesIn(2027, 1), [DateTime.utc(2027, 1, 10)]);
    expect(item.fallsOn(DateTime.utc(2027, 1, 10)), isTrue);
    expect(item.fallsOn(DateTime.utc(2027, 1, 1)), isFalse);
  });

  test('a daily item falls on each day from its start, every other day on '
      'every other', () {
    final start = DateTime.utc(2026, 11, 28);
    expect(_item(unit: RepeatUnit.day, start: start).datesIn(2026, 11), [
      for (var day = 28; day <= 30; day++) DateTime.utc(2026, 11, day),
    ]);
    expect(
      _item(unit: RepeatUnit.day, start: start).datesIn(2026, 12),
      hasLength(31),
    );
    // 28, 30, then 2, 4 … 30.
    final other = _item(unit: RepeatUnit.day, every: 2, start: start);
    expect(other.datesIn(2026, 12).first, DateTime.utc(2026, 12, 2));
    expect(other.datesIn(2026, 12), hasLength(15));
  });

  test('how far apart its dates may lie', () {
    expect(_item(unit: RepeatUnit.day, every: 9).monthsApart, 1);
    expect(_item(unit: RepeatUnit.week, every: 2).monthsApart, 1);
    expect(_item(every: 3).monthsApart, 3);
    // Every 3 years: 3 × 12 months.
    expect(_item(unit: RepeatUnit.year, every: 3).monthsApart, 36);
  });

  test('the next dates are found however far apart', () {
    final rare = _item(
      unit: RepeatUnit.year,
      every: 3,
      start: DateTime.utc(2026, 3, 3),
    );
    expect(rare.datesFrom(DateTime.utc(2026, 3, 4), count: 2), [
      DateTime.utc(2029, 3, 3),
      DateTime.utc(2032, 3, 3),
    ]);
    // The day itself counts.
    expect(rare.datesFrom(DateTime.utc(2026, 3, 3)), [
      DateTime.utc(2026, 3, 3),
    ]);
    final weekly = _item(
      unit: RepeatUnit.week,
      start: DateTime.utc(2026, 10, 2),
    );
    expect(weekly.datesFrom(DateTime.utc(2026, 10, 30), count: 3), [
      DateTime.utc(2026, 10, 30),
      DateTime.utc(2026, 11, 6),
      DateTime.utc(2026, 11, 13),
    ]);
  });

  test('the month of its first day from a day, and from its start', () {
    final yearly = Recurring(
      id: 'y',
      name: 'y',
      amount: 1,
      day: 10,
      account: 'a',
      category: 'c',
      unit: RepeatUnit.year,
      start: DateTime.utc(2025, 3, 10),
    );
    expect(yearly.startMonth, DateTime.utc(2025, 3));
    expect(
      yearly.firstMonthFrom(DateTime.utc(2025, 4, 1)),
      DateTime.utc(2026, 3),
    );
    final ended = Recurring(
      id: 'e',
      name: 'e',
      amount: 1,
      day: 5,
      account: 'a',
      category: 'c',
      start: DateTime.utc(2025, 1, 5),
      end: DateTime.utc(2025, 2, 5),
    );
    expect(ended.firstMonthFrom(DateTime.utc(2025, 3, 1)), isNull);
    const old = Recurring(
      id: 'o',
      name: 'o',
      amount: 1,
      day: 5,
      account: 'a',
      category: 'c',
    );
    expect(old.startMonth, isNull);
  });

  test('a copy changes only what it is given; null clears movedBack, and '
      'the first month is movedBack, else firstDue', () {
    final may = DateTime.utc(2026, 5);
    final april = DateTime.utc(2026, 4);
    final item = _item().copyWith(firstDue: may);
    expect((item.firstDue, item.movedBack, item.firstMonth), (may, null, may));
    final moved = item.copyWith(movedBack: april, name: 'n', amount: 7);
    expect((moved.firstMonth, moved.name, moved.amount), (april, 'n', 7));
    expect(
      (moved.id, moved.day, moved.unit, moved.every),
      ('r', 5, RepeatUnit.month, 1),
    );
    expect(moved.copyWith(active: false).movedBack, april);
    expect(moved.copyWith(movedBack: null).firstMonth, may);
    final other = moved.copyWith(
      account: 'card',
      category: '飲食',
      auto: true,
      merchant: 'm',
      openFrom: may,
      skipped: {DateTime.utc(2026, 6, 5)},
      byHand: {DateTime.utc(2026, 7, 5)},
    );
    expect(
      (other.account, other.category, other.auto, other.merchant),
      ('card', '飲食', true, 'm'),
    );
    expect(other.openFrom, may);
    expect(other.byHand, {DateTime.utc(2026, 7, 5)});
    // A day let go is not due, though it still falls on it.
    expect(other.dueIn(2026, 6), isEmpty);
    expect(other.fallsOn(DateTime.utc(2026, 6, 5)), isTrue);
    expect(other.dueIn(2026, 8), [DateTime.utc(2026, 8, 5)]);
  });

  test('a changed schedule counts from a day on, beside the days of '
      'before; its end stops both', () {
    final moved = _item(start: DateTime.utc(2026, 1, 5)).copyWith(
      earlierDays: {
        DateTime.utc(2026, 11, 10),
        DateTime.utc(2026, 12, 10),
        DateTime.utc(2026, 10, 10),
      },
      scheduledFrom: DateTime.utc(2027, 1, 1),
    );
    expect(moved.datesIn(2026, 12), [DateTime.utc(2026, 12, 10)]);
    // What the schedule alone gives.
    expect(moved.scheduledIn(2026, 12), [DateTime.utc(2026, 12, 5)]);
    expect(moved.datesIn(2027, 1), [DateTime.utc(2027, 1, 5)]);
    expect(moved.fallsOn(DateTime.utc(2026, 12, 5)), isFalse);
    expect(moved.datesFrom(DateTime.utc(2026, 11, 11), count: 2), [
      DateTime.utc(2026, 12, 10),
      DateTime.utc(2027, 1, 5),
    ]);
    // Two days of a month when the change came between them, in order.
    final twice = moved.copyWith(scheduledFrom: DateTime.utc(2026, 10));
    expect(twice.datesIn(2026, 10), [
      DateTime.utc(2026, 10, 5),
      DateTime.utc(2026, 10, 10),
    ]);
    final ended = Recurring(
      id: 'r',
      name: 'r',
      amount: 100,
      day: 5,
      account: 'bank',
      category: '居家',
      start: DateTime.utc(2026, 1, 5),
      end: DateTime.utc(2026, 11, 30),
      earlierDays: moved.earlierDays,
      scheduledFrom: moved.scheduledFrom,
    );
    expect(ended.datesIn(2026, 11), [DateTime.utc(2026, 11, 10)]);
    expect(ended.datesIn(2026, 12), isEmpty);
    expect(moved.copyWith(scheduledFrom: null).datesIn(2026, 12), [
      DateTime.utc(2026, 12, 5),
    ]);
  });
}
