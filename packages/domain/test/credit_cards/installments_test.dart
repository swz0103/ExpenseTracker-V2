import 'package:core/foundation_values.dart';
import 'package:domain/credit_cards.dart';
import 'package:test/test.dart';

import 'fails.dart';

void main() {
  test('the whole remainder goes into the first installment', () {
    expect(installmentShares(10001, 3), [3335, 3333, 3333]);
    expect(installmentShares(9000, 3), [3000, 3000, 3000]);
    expect(installmentShares(5, 1), [5]);
    expect(() => installmentShares(5, 0), fails(CreditCardError.invalidInput));
  });

  test('installments close monthly on the closing day or month end', () {
    final schedule = CardSchedule(closingDay: 31, dueDay: 15);
    final closes = installmentBillingDays(
      schedule,
      BusinessDate(2028, 1, 31),
      3,
    );
    expect(closes.map((close) => close.toString()), [
      '2028-01-31',
      '2028-02-29',
      '2028-03-31',
    ]);
    // The nominal 31st comes back after a leap February.
    final fromFebruary = installmentBillingDays(
      schedule,
      BusinessDate(2028, 2, 29),
      3,
    );
    expect(fromFebruary.map((close) => close.toString()), [
      '2028-02-29',
      '2028-03-31',
      '2028-04-30',
    ]);
  });

  test('the first installment is the close of the purchase cycle', () {
    final schedule = CardSchedule(closingDay: 25, dueDay: 10);
    expect(installmentBillingDays(schedule, BusinessDate(2028, 3, 25), 1), [
      BusinessDate(2028, 3, 25),
    ]);
    expect(installmentBillingDays(schedule, BusinessDate(2028, 3, 26), 1), [
      BusinessDate(2028, 4, 25),
    ]);
    expect(installmentBillingDays(schedule, BusinessDate(2028, 3, 26), 0), []);
  });

  test('instalments are billed on the days their statements close', () {
    // Closing on the 20th; the September statement closed on the 18th.
    final schedule = CardSchedule(
      closingDay: 20,
      dueDay: 5,
      overrides: [
        CardCycleOverride(
          scheduledClose: BusinessDate(2026, 9, 20),
          closesOn: BusinessDate(2026, 9, 18),
          dueOn: BusinessDate(2026, 10, 5),
        ),
      ],
    );
    // Bought on 9/14: the statement closing on 9/18 bills the first.
    expect(installmentBillingDays(schedule, BusinessDate(2026, 9, 14), 3), [
      BusinessDate(2026, 9, 18),
      BusinessDate(2026, 10, 20),
      BusinessDate(2026, 11, 20),
    ]);
    // Bought on 9/19, after the moved close: the October statement first.
    expect(installmentBillingDays(schedule, BusinessDate(2026, 9, 19), 2), [
      BusinessDate(2026, 10, 20),
      BusinessDate(2026, 11, 20),
    ]);
  });

  group('refunds of a purchase in instalments', () {
    final schedule = [
      (BusinessDate(2026, 9, 5), 400),
      (BusinessDate(2026, 10, 5), 400),
      (BusinessDate(2026, 11, 5), 400),
    ];

    test('a full refund cancels what is not billed yet, on its day', () {
      final changes = refundedInstalments(schedule, [
        (BusinessDate(2026, 9, 20), 1200),
      ]);
      // 800 not billed by 9/20: billed at once, the two later ones gone.
      expect(changes.single, [
        (BusinessDate(2026, 9, 20), 800),
        (BusinessDate(2026, 10, 5), -400),
        (BusinessDate(2026, 11, 5), -400),
      ]);
    });

    test('a partial refund shrinks the later instalments; two halves '
        'settle it', () {
      final changes = refundedInstalments(schedule, [
        (BusinessDate(2026, 9, 20), 300),
        (BusinessDate(2026, 9, 25), 900),
      ]);
      // 300 of the 800 left: 500 shared over 400 and 400 -> 250 each.
      expect(changes[0], [
        (BusinessDate(2026, 9, 20), 300),
        (BusinessDate(2026, 10, 5), -150),
        (BusinessDate(2026, 11, 5), -150),
      ]);
      // The rest, 500, cancelled by the second.
      expect(changes[1], [
        (BusinessDate(2026, 9, 25), 500),
        (BusinessDate(2026, 10, 5), -250),
        (BusinessDate(2026, 11, 5), -250),
      ]);
    });

    test('a refund after the last instalment cancels nothing', () {
      expect(
        refundedInstalments(schedule, [(BusinessDate(2026, 12, 1), 1200)]),
        [<(BusinessDate, int)>[]],
      );
    });

    test('refunds are worked through by day, answered in the order given', () {
      final changes = refundedInstalments(schedule, [
        (BusinessDate(2026, 10, 20), 400),
        (BusinessDate(2026, 9, 20), 800),
      ]);
      // 9/20 first: 800 of 800 left; nothing is left for 10/20 to cancel.
      expect(changes[0], isEmpty);
      expect(changes[1].first, (BusinessDate(2026, 9, 20), 800));
    });
  });

  test('nothing in instalments is nothing each month (mutation review 11)', () {
    expect(installmentShares(0, 3), [0, 0, 0]);
  });

  test('instalments bill on the days in effect at each close, one a '
      'statement, across a change of billing days (review 104 #3)', () {
    // Closing on the 25th until the close of 2028-06-10, on the 10th
    // since: a purchase of 2028-03-05 starts on the close of 03-25, keeps
    // the 25th while it holds, then bills on the 10th.
    final schedule = CardSchedule(
      closingDay: 10,
      dueDay: 25,
      history: [
        CardScheduleChange(
          until: BusinessDate(2028, 6, 10),
          closingDay: 25,
          dueDay: 10,
        ),
      ],
    );
    expect(installmentBillingDays(schedule, BusinessDate(2028, 3, 5), 5), [
      BusinessDate(2028, 3, 25),
      BusinessDate(2028, 4, 25),
      BusinessDate(2028, 5, 25),
      BusinessDate(2028, 6, 10),
      BusinessDate(2028, 7, 10),
    ]);
    // 31 to 30 from the close of 2028-04-30: each statement bills one,
    // none is skipped and none bills two.
    final thirty = CardSchedule(
      closingDay: 30,
      dueDay: 15,
      history: [
        CardScheduleChange(
          until: BusinessDate(2028, 4, 30),
          closingDay: 31,
          dueDay: 15,
        ),
      ],
    );
    expect(installmentBillingDays(thirty, BusinessDate(2028, 3, 10), 4), [
      BusinessDate(2028, 3, 31),
      BusinessDate(2028, 4, 30),
      BusinessDate(2028, 5, 30),
      BusinessDate(2028, 6, 30),
    ]);
  });

  test('the statements are walked as cycleFor walks them, close by close '
      '(review 106 #2)', () {
    // Each statement's close, as cycleFor gives the day after the last.
    List<BusinessDate> walked(CardSchedule schedule, BusinessDate from, int n) {
      final days = <BusinessDate>[];
      var day = from;
      for (var k = 0; k < n; k++) {
        final close = schedule.cycleFor(day).closesOn;
        days.add(close);
        day = close.addDays(1);
      }
      return days;
    }

    final schedules = [
      CardSchedule(closingDay: 31, dueDay: 15),
      CardSchedule(closingDay: 5, dueDay: 25),
      CardSchedule(
        closingDay: 5,
        dueDay: 25,
        history: [
          CardScheduleChange(
            until: BusinessDate(2026, 4, 5),
            closingDay: 29,
            dueDay: 12,
          ),
        ],
        overrides: [
          // The old days' 3/29 joined into 4/5, then moved to 4/7.
          CardCycleOverride(
            scheduledClose: BusinessDate(2026, 3, 29),
            closesOn: BusinessDate(2026, 4, 7),
            dueOn: BusinessDate(2026, 4, 25),
            joined: true,
          ),
          CardCycleOverride(
            scheduledClose: BusinessDate(2026, 4, 5),
            closesOn: BusinessDate(2026, 4, 7),
            dueOn: BusinessDate(2026, 4, 25),
          ),
          CardCycleOverride(
            scheduledClose: BusinessDate(2026, 6, 5),
            closesOn: BusinessDate(2026, 6, 1),
            dueOn: BusinessDate(2026, 6, 25),
          ),
        ],
      ),
    ];
    for (final schedule in schedules) {
      for (var d = 0; d < 200; d += 3) {
        final from = BusinessDate(2026, 1, 1).addDays(d);
        expect(
          installmentBillingDays(schedule, from, 36),
          walked(schedule, from, 36),
          reason: '$from',
        );
      }
    }
    expect(
      installmentBillingDays(schedules.first, BusinessDate(2026, 1, 1), 0),
      [],
    );
  });

  test('a plan running past the last month a date may be in bills the rest '
      'on the last close, rather than failing (review 106 #3)', () {
    final schedule = CardSchedule(closingDay: 5, dueDay: 25);
    expect(installmentBillingDays(schedule, BusinessDate(9999, 10, 10), 3), [
      BusinessDate(9999, 11, 5),
      BusinessDate(9999, 11, 5),
      BusinessDate(9999, 11, 5),
    ]);
    expect(
      installmentBillingDays(schedule, BusinessDate(9997, 6, 1), 36),
      hasLength(36),
    );
  });
}
