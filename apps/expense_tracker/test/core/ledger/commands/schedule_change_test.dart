import 'package:expense_tracker/src/core/ledger/commands/schedule_change.dart';
import 'package:expense_tracker/src/core/ledger/models/models.dart';
import 'package:flutter_test/flutter_test.dart';

/// Which days an item keeps when its schedule changes, and from which day
/// the new one counts.
void main() {
  DateTime day(int y, int m, int d) => DateTime.utc(y, m, d);

  Recurring item({
    int on = 10,
    RepeatUnit unit = RepeatUnit.month,
    int every = 1,
    DateTime? start,
    DateTime? end,
  }) => Recurring(
    id: 'r',
    name: 'r',
    amount: 100,
    day: on,
    account: 'bank',
    category: '居家',
    unit: unit,
    every: every,
    start: start ?? DateTime.utc(2026, 10, on),
    end: end,
  );

  // The days kept, then the day the new schedule counts from.
  List<Object?> changed(
    Recurring old,
    Recurring now,
    DateTime today,
    Set<DateTime> done,
  ) {
    final kept = changeSchedule(
      old,
      now,
      today: today,
      first: DateTime.utc(2026, 10),
      done: done,
    );
    return [kept.earlierDays, kept.scheduledFrom];
  }

  final october = day(2026, 10, 10);
  final november = day(2026, 11, 10);
  final december = day(2026, 12, 10);

  test('only the start, the day and the rhythm are its schedule', () {
    final was = item();
    expect(scheduleChanged(was, was.copyWith(amount: 7, auto: true)), isFalse);
    expect(scheduleChanged(was, item(end: day(2027, 1, 1))), isFalse);
    expect(scheduleChanged(was, item(on: 9, start: was.start)), isTrue);
    expect(scheduleChanged(was, item(start: day(2026, 10, 9))), isTrue);
    expect(scheduleChanged(was, item(unit: RepeatUnit.week)), isTrue);
    expect(scheduleChanged(was, item(every: 2)), isTrue);
  });

  test('a month booked is done with: the next counts', () {
    expect(
      changed(item(), item(on: 25), day(2026, 12, 20), {
        october,
        november,
        december,
      }),
      [
        {october, november, december},
        day(2027, 1, 1),
      ],
    );
  });

  test('a month still to come moves to its new day, one gone by too', () {
    final done = {october, november};
    expect(changed(item(), item(on: 25), day(2026, 12, 7), done), [
      done,
      day(2026, 12, 7),
    ]);
    expect(changed(item(), item(on: 5), day(2026, 12, 7), done), [
      {...done, day(2026, 12, 5)},
      day(2026, 12, 7),
    ]);
  });

  test('a month due and waiting stays when the new schedule has no day in '
      'it; one only to come does not', () {
    final done = {october, november};
    final january = item(start: day(2027, 1, 10));
    expect(changed(item(), january, day(2026, 12, 20), done), [
      {...done, december},
      day(2026, 12, 20),
    ]);
    expect(changed(item(), january, day(2026, 12, 7), done), [
      done,
      day(2026, 12, 7),
    ]);
  });

  test('months paid ahead are done with up to the last', () {
    final january = day(2027, 1, 10);
    expect(
      changed(item(), item(on: 25), day(2026, 12, 20), {
        october,
        november,
        december,
        january,
      }),
      [
        {october, november, december, january},
        day(2027, 2, 1),
      ],
    );
    // December's, still to come before it, stays to be asked for.
    expect(
      changed(item(), item(on: 25), day(2026, 12, 7), {
        october,
        november,
        january,
      }),
      [
        {october, november, december, january},
        day(2027, 2, 1),
      ],
    );
  });

  test('a year is the period of a yearly item', () {
    final paid = day(2026, 10, 10);
    expect(
      changed(
        item(unit: RepeatUnit.year),
        item(unit: RepeatUnit.year, start: day(2026, 12, 10)),
        day(2026, 11, 1),
        {paid},
      ),
      [
        {paid},
        day(2027, 1, 1),
      ],
    );
  });

  test('a day is the period of a daily item', () {
    final first = day(2026, 12, 1);
    final every5 = item(unit: RepeatUnit.day, every: 5, start: first);
    final every3 = item(unit: RepeatUnit.day, every: 3, start: first);
    // 12/1, 12/6 and 12/11, booked that morning.
    final done = {first, day(2026, 12, 6), day(2026, 12, 11)};
    expect(changed(every5, every3, day(2026, 12, 11), done), [
      done,
      day(2026, 12, 12),
    ]);
  });

  test('another unit counts from the day it is changed, beside what was '
      'due by then or paid ahead', () {
    final ahead = day(2026, 12, 10);
    expect(
      changed(item(), item(unit: RepeatUnit.week), day(2026, 12, 7), {
        october,
        ahead,
      }),
      // November's still waits.
      [
        {october, november, ahead},
        day(2026, 12, 7),
      ],
    );
  });

  test('changed back before the next period came, it is as it was', () {
    final done = {october, november, december};
    final today = day(2026, 12, 20);
    final moved = changeSchedule(
      item(),
      item(on: 25),
      today: today,
      first: DateTime.utc(2026, 10),
      done: done,
    );
    final again = item().copyWith(
      earlierDays: moved.earlierDays,
      scheduledFrom: moved.scheduledFrom,
    );
    expect(changed(moved, again, today, done), [<DateTime>{}, null]);
    // To another day instead: December stays done with.
    expect(changed(moved, item(on: 28), today, done), [done, day(2027, 1, 1)]);
  });

  test('a start moved back gives the same days: nothing to keep', () {
    final done = {october, november, december};
    expect(
      changed(item(), item(start: day(2026, 1, 10)), day(2026, 12, 20), done),
      [<DateTime>{}, null],
    );
  });
}
