import 'dart:math' show min;

import 'package:core/foundation_values.dart';
import 'package:domain/credit_cards.dart';
import 'package:test/test.dart';

import 'fails.dart';

void main() {
  test('month-end closes on actual last day and due date is next month', () {
    final terms = CardSchedule(closingDay: 31, dueDay: 15);
    final feb = terms.cycleFor(BusinessDate(2028, 2, 29));
    expect(feb.startsAfter, BusinessDate(2028, 1, 31));
    expect(feb.closesOn, BusinessDate(2028, 2, 29));
    expect(feb.dueOn, BusinessDate(2028, 3, 15));
    expect(
      terms.cycleFor(BusinessDate(2028, 3, 1)).closesOn,
      BusinessDate(2028, 3, 31),
    );
    expect(
      terms.lastCloseOn(BusinessDate(2028, 3, 1)),
      BusinessDate(2028, 2, 29),
    );
    expect(
      terms.lastCloseOn(BusinessDate(2028, 2, 29)),
      BusinessDate(2028, 2, 29),
    );
  });

  test('an early close is due the same month; later posts roll over', () {
    final early = CardSchedule(closingDay: 5, dueDay: 20);
    final march = early.cycleFor(BusinessDate(2028, 3, 3));
    expect(march.startsAfter, BusinessDate(2028, 2, 5));
    expect(march.closesOn, BusinessDate(2028, 3, 5));
    expect(march.dueOn, BusinessDate(2028, 3, 20));
    final april = early.cycleFor(BusinessDate(2028, 3, 10));
    expect(april.closesOn, BusinessDate(2028, 4, 5));
    expect(april.dueOn, BusinessDate(2028, 4, 20));
    final lateClose = CardSchedule(closingDay: 25, dueDay: 10);
    expect(
      lateClose.cycleFor(BusinessDate(2028, 3, 26)).dueOn,
      BusinessDate(2028, 5, 10),
    );
  });

  test('a new closing day keeps past statements; actual dates win', () {
    final changed = CardSchedule(
      closingDay: 5,
      dueDay: 20,
      history: [
        CardScheduleChange(
          until: BusinessDate(2028, 4, 5),
          closingDay: 25,
          dueDay: 10,
        ),
      ],
    );
    // The days in force: the old ones before the change, the new after.
    expect(
      (
        changed.closingDayOn(BusinessDate(2028, 4, 4)),
        changed.dueDayOn(BusinessDate(2028, 4, 4)),
      ),
      (25, 10),
    );
    expect(
      (
        changed.closingDayOn(BusinessDate(2028, 4, 5)),
        changed.dueDayOn(BusinessDate(2028, 4, 5)),
      ),
      (5, 20),
    );
    final march = changed.cycleFor(BusinessDate(2028, 3, 10));
    expect(march.startsAfter, BusinessDate(2028, 2, 25));
    expect(march.closesOn, BusinessDate(2028, 3, 25));
    expect(march.dueOn, BusinessDate(2028, 4, 10));
    // The first cycle on the new day is a short one.
    final transition = changed.cycleFor(BusinessDate(2028, 3, 30));
    expect(transition.startsAfter, BusinessDate(2028, 3, 25));
    expect(transition.closesOn, BusinessDate(2028, 4, 5));
    expect(transition.dueOn, BusinessDate(2028, 4, 20));
    final may = changed.cycleFor(BusinessDate(2028, 4, 20));
    expect(may.startsAfter, BusinessDate(2028, 4, 5));
    expect(may.closesOn, BusinessDate(2028, 5, 5));
    expect(
      () => CardSchedule(
        closingDay: 5,
        dueDay: 20,
        history: [
          CardScheduleChange(
            until: BusinessDate(2028, 4, 6),
            closingDay: 25,
            dueDay: 10,
          ),
        ],
      ),
      fails(CreditCardError.invalidInput),
    );

    // The issuer closed March two days late.
    final moved = CardSchedule(
      closingDay: 5,
      dueDay: 20,
      history: changed.history,
      overrides: [
        CardCycleOverride(
          scheduledClose: BusinessDate(2028, 3, 25),
          closesOn: BusinessDate(2028, 3, 27),
          dueOn: BusinessDate(2028, 4, 11),
        ),
      ],
    );
    final actual = moved.cycleFor(BusinessDate(2028, 3, 26));
    expect(actual.closesOn, BusinessDate(2028, 3, 27));
    expect(actual.dueOn, BusinessDate(2028, 4, 11));
    expect(actual.scheduledClose, BusinessDate(2028, 3, 25));
    expect(moved.datesOf(BusinessDate(2028, 3, 25)), (
      BusinessDate(2028, 3, 27),
      BusinessDate(2028, 4, 11),
    ));
    final after = moved.cycleFor(BusinessDate(2028, 3, 28));
    expect(after.startsAfter, BusinessDate(2028, 3, 27));
    expect(
      () => CardSchedule(
        closingDay: 5,
        dueDay: 20,
        history: changed.history,
        overrides: [
          CardCycleOverride(
            scheduledClose: BusinessDate(2028, 3, 24),
            closesOn: BusinessDate(2028, 3, 27),
            dueOn: BusinessDate(2028, 4, 11),
          ),
        ],
      ),
      fails(CreditCardError.invalidInput),
    );
  });

  test('a close moves a week at most and stays before its due date', () {
    expect(
      () => CardCycleOverride(
        scheduledClose: BusinessDate(2028, 3, 25),
        closesOn: BusinessDate(2028, 4, 2),
        dueOn: BusinessDate(2028, 4, 11),
      ),
      fails(CreditCardError.invalidInput),
    );
    expect(
      () => CardSchedule(closingDay: 0, dueDay: 10),
      fails(CreditCardError.invalidInput),
    );
  });

  group('edges review 11 found untested', () {
    test('a close may move exactly a week, not eight days, and never onto '
        'its due day', () {
      final moved = CardCycleOverride(
        scheduledClose: BusinessDate(2028, 3, 10),
        closesOn: BusinessDate(2028, 3, 17),
        dueOn: BusinessDate(2028, 4, 1),
      );
      expect(moved.closesOn, BusinessDate(2028, 3, 17));
      expect(
        () => CardCycleOverride(
          scheduledClose: BusinessDate(2028, 3, 10),
          closesOn: BusinessDate(2028, 3, 18),
          dueOn: BusinessDate(2028, 4, 1),
        ),
        fails(CreditCardError.invalidInput),
      );
      expect(
        () => CardCycleOverride(
          scheduledClose: BusinessDate(2028, 3, 10),
          closesOn: BusinessDate(2028, 3, 12),
          dueOn: BusinessDate(2028, 3, 12),
        ),
        fails(CreditCardError.invalidInput),
      );
    });

    test('a close joined into the next moves two weeks at most (review 104 '
        '#4)', () {
      CardCycleOverride joined(int day) => CardCycleOverride(
        scheduledClose: BusinessDate(2028, 3, 10),
        closesOn: BusinessDate(2028, 3, day),
        dueOn: BusinessDate(2028, 4, 1),
        joined: true,
      );
      expect(joined(24).closesOn, BusinessDate(2028, 3, 24));
      expect(() => joined(25), fails(CreditCardError.invalidInput));
      expect(CardCycleOverride.maxShiftDays, 7);
    });

    test('a due day equal to the closing day is due the next month', () {
      final schedule = CardSchedule(closingDay: 15, dueDay: 15);
      expect(schedule.datesOf(BusinessDate(2028, 3, 15)), (
        BusinessDate(2028, 3, 15),
        BusinessDate(2028, 4, 15),
      ));
    });

    test('a cycle bills a close after its start, up to its own close', () {
      final cycle = CardCycle(
        startsAfter: BusinessDate(2028, 2, 10),
        closesOn: BusinessDate(2028, 3, 10),
        dueOn: BusinessDate(2028, 3, 25),
      );
      expect(cycle.bills(BusinessDate(2028, 2, 10)), isFalse);
      expect(cycle.bills(BusinessDate(2028, 2, 11)), isTrue);
      expect(cycle.bills(BusinessDate(2028, 3, 10)), isTrue);
      expect(cycle.bills(BusinessDate(2028, 3, 11)), isFalse);
      expect(
        () => CardCycle(
          startsAfter: BusinessDate(2028, 3, 10),
          closesOn: BusinessDate(2028, 3, 10),
          dueOn: BusinessDate(2028, 3, 25),
        ),
        fails(CreditCardError.invalidInput),
      );
      // The same with its scheduled days apart: still refused.
      expect(
        () => CardCycle(
          startsAfter: BusinessDate(2028, 3, 10),
          closesOn: BusinessDate(2028, 3, 10),
          dueOn: BusinessDate(2028, 3, 25),
          scheduledStartsAfter: BusinessDate(2028, 2, 10),
          scheduledClose: BusinessDate(2028, 3, 10),
        ),
        fails(CreditCardError.invalidInput),
      );
    });

    test('the closes in a row are each the one cycleFor gives the day '
        'after the one before, from a close day itself (TST-03)', () {
      final terms = CardSchedule(closingDay: 20, dueDay: 5);
      List<BusinessDate> walked(BusinessDate from, int count) {
        final out = <BusinessDate>[];
        var day = from;
        while (out.length < count) {
          final close = terms.cycleFor(day).closesOn;
          out.add(close);
          day = close.addDays(1);
        }
        return out;
      }

      for (final from in [
        BusinessDate(2028, 3, 20),
        BusinessDate(2028, 3, 19),
        BusinessDate(2028, 3, 21),
      ]) {
        expect(
          terms.statementCloses(from, 3),
          walked(from, 3),
          reason: '$from',
        );
      }
      // On a close day, that close is the first.
      expect(terms.statementCloses(BusinessDate(2028, 3, 20), 2), [
        BusinessDate(2028, 3, 20),
        BusinessDate(2028, 4, 20),
      ]);
    });

    test('a statement of one day, as a closing day moved one later makes, '
        'is one of the closes in a row (TST-03)', () {
      final changed = CardSchedule(
        closingDay: 21,
        dueDay: 5,
        history: [
          CardScheduleChange(
            until: BusinessDate(2028, 4, 21),
            closingDay: 20,
            dueDay: 5,
          ),
        ],
      );
      final short = changed.cycleFor(BusinessDate(2028, 4, 21));
      expect(
        (short.startsAfter, short.closesOn),
        (BusinessDate(2028, 4, 20), BusinessDate(2028, 4, 21)),
      );
      expect(changed.statementCloses(BusinessDate(2028, 4, 1), 3), [
        BusinessDate(2028, 4, 20),
        BusinessDate(2028, 4, 21),
        BusinessDate(2028, 5, 21),
      ]);
    });

    test('two changes of billing days on the same close are refused', () {
      expect(
        () => CardSchedule(
          closingDay: 10,
          dueDay: 25,
          history: [
            CardScheduleChange(
              until: BusinessDate(2028, 3, 10),
              closingDay: 25,
              dueDay: 10,
            ),
            CardScheduleChange(
              until: BusinessDate(2028, 3, 10),
              closingDay: 10,
              dueDay: 25,
            ),
          ],
        ),
        fails(CreditCardError.invalidInput),
      );
    });
  });

  group('closing and due days late in the month', () {
    int gap(BusinessDate a, BusinessDate b) =>
        b.asUtcMidnight.difference(a.asUtcMidnight).inDays;

    BusinessDate clamp(int year, int month, int day) =>
        BusinessDate(year, month, min(day, daysInMonth(year, month)));

    test('a card due a few days after a close of the 28th to the 30th is '
        'due as many days after it in every short month, leap years too', () {
      // The days as set, in a month long enough: due 1 to 3 days after.
      for (final (closing, due) in [
        (28, 29),
        (28, 31),
        (29, 30),
        (29, 31),
        (30, 31),
      ]) {
        final schedule = CardSchedule(closingDay: closing, dueDay: due);
        for (final year in [2027, 2028]) {
          for (var month = 1; month <= 12; month++) {
            final close = clamp(year, month, closing);
            final (closesOn, dueOn) = schedule.datesOf(close);
            final days = gap(closesOn, dueOn);
            final why = '$closing/$due in $year-$month';
            expect(days, inInclusiveRange(1, due - closing), reason: why);
            // Due in the month of the close when the month has the day.
            if (daysInMonth(year, month) > closing) {
              expect(dueOn, clamp(year, month, due), reason: why);
            }
          }
        }
      }
      final card = CardSchedule(closingDay: 30, dueDay: 31);
      expect(
        card.datesOf(BusinessDate(2027, 2, 28)).$2,
        BusinessDate(2027, 3, 1),
      );
      expect(
        card.datesOf(BusinessDate(2028, 2, 29)).$2,
        BusinessDate(2028, 3, 1),
      );
      expect(
        card.datesOf(BusinessDate(2027, 4, 30)).$2,
        BusinessDate(2027, 5, 1),
      );
      expect(
        card.datesOf(BusinessDate(2027, 1, 30)).$2,
        BusinessDate(2027, 1, 31),
      );
      final leap = CardSchedule(closingDay: 28, dueDay: 29);
      expect(
        leap.datesOf(BusinessDate(2028, 2, 28)).$2,
        BusinessDate(2028, 2, 29),
      );
      expect(
        leap.datesOf(BusinessDate(2027, 2, 28)).$2,
        BusinessDate(2027, 3, 1),
      );
      // The statement a February purchase is on is due the day after.
      final feb = card.cycleFor(BusinessDate(2027, 2, 10));
      expect(
        (feb.closesOn, feb.dueOn),
        (BusinessDate(2027, 2, 28), BusinessDate(2027, 3, 1)),
      );
    });

    test('every pair of days keeps the dates it had, but where a short '
        'month put the due day on the close', () {
      // The rule before: the due day in the month of the close, once it
      // falls after it, else the next month's.
      BusinessDate before(BusinessDate close, int due) {
        final same = clamp(close.year, close.month, due);
        if (same.compareTo(close) > 0) return same;
        final (y, m) = shiftMonth(close.year, close.month, 1);
        return clamp(y, m, due);
      }

      for (var closing = 1; closing <= 31; closing++) {
        for (var due = 1; due <= 31; due++) {
          final schedule = CardSchedule(closingDay: closing, dueDay: due);
          for (final year in [2027, 2028]) {
            for (var month = 1; month <= 12; month++) {
              final close = clamp(year, month, closing);
              final collides =
                  due > closing && clamp(year, month, due) == close;
              if (collides) continue;
              expect(
                schedule.datesOf(close).$2,
                before(close, due),
                reason: '$closing/$due in $year-$month',
              );
            }
          }
        }
      }
    });
  });
}
