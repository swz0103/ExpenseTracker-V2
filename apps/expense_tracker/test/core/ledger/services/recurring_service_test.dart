import 'package:core/foundation_values.dart' show BusinessDate;
import 'package:core/fx/dated_figures.dart' show DatedFigures, MarketHistory;
import 'package:expense_tracker/src/core/ledger/models/models.dart';
import 'package:expense_tracker/src/core/ledger/services/recurring_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/book.dart';
import '../../../support/fuzz/recurring_fuzz.dart';

const _rent = Recurring(
  id: 'rent',
  name: '房租',
  amount: 12000,
  day: 1,
  account: 'bank',
  category: '居家',
);

/// [_rent], due on the [day] instead.
Recurring _rentOn(int day) => Recurring(
  id: 'rent',
  name: '房租',
  amount: 12000,
  day: day,
  account: 'bank',
  category: '居家',
);

const _phone = Recurring(
  id: 'phone',
  name: '電話費',
  amount: 500,
  day: 20,
  account: 'bank',
  category: '居家',
);

void main() {
  recurringFuzz();

  test('a day that came and was not booked is due', () {
    final book = Book(recurring: [_rent, _phone]);
    expect(book.recurringService.pendingDate(_rent), DateTime.utc(2026, 10, 1));
    expect(book.recurringService.due, [_rent]);
    expect(book.recurringService.upcoming, [_phone]);
    expect(book.recurringService.nextDate(_phone), DateTime.utc(2026, 10, 20));
  });

  test('a booked day is no longer due; the next is next month', () {
    final booked = entry(
      'r1',
      recurring: 'rent',
      amount: 12000,
      date: DateTime.utc(2026, 10, 1),
    );
    final book = Book(recurring: [_rent], entries: [booked]);
    expect(book.recurringService.due, isEmpty);
    expect(book.recurringService.nextDate(_rent), DateTime.utc(2026, 11, 1));
    expect(book.recurringService.dueDayOf(booked), DateTime.utc(2026, 10, 1));
  });

  test('a booking is dated its pending day and carries the item', () {
    final book = Book(recurring: [_rent]);
    final e = book.recurringService.booking(_rent);
    expect(
      (e.date, e.amount, e.recurring, e.note),
      (DateTime.utc(2026, 10, 1), 12000, 'rent', '房租'),
    );
    expect(e.home, isNull);
  });

  test('a foreign item is worth its amount at the rate, none without', () {
    final usd = _phone.copyWith(account: 'usd');
    final accounts = const [
      Account('usd', '美元', AccountKind.bank, 0, currency: 'USD'),
    ];
    expect(Book(accounts: accounts).recurringService.worth(usd), 0);
    final rated = Book(accounts: accounts, rates: {'USD': 30});
    // 500 cents is 5 dollars.
    expect(rated.recurringService.worth(usd), 150);
    expect(rated.recurringService.booking(usd).home, 150);
  });

  test('a currency only the dated table still keeps is rated, at '
      'its last board', () {
    // The last board dropped USD: the rates map has none, the dated
    // table kept 9/28's. Net worth counts it there; so does recurring.
    final usd = _phone.copyWith(account: 'usd');
    final book = Book(
      accounts: const [
        Account('usd', '美元', AccountKind.bank, 0, currency: 'USD'),
      ],
      history: MarketHistory(
        buying: DatedFigures({
          'USD': {BusinessDate(2026, 9, 28): 31.5},
        }),
      ),
    );
    expect(book.recurringService.rated(usd), isTrue);
    // 5 dollars x 31.5 = 157.5, rounded half away from zero.
    expect(book.recurringService.worth(usd), 158);
  });

  test('recurring and net worth value one amount alike', () {
    final history = MarketHistory(
      buying: DatedFigures({
        'USD': {BusinessDate(2026, 9, 28): 31.5, BusinessDate(2026, 10, 4): 32},
        'JPY': {BusinessDate(2026, 9, 30): 0.2117},
      }),
      selling: DatedFigures({
        'USD': {BusinessDate(2026, 10, 4): 32.5},
      }),
    );
    for (final (currency, rates) in [
      ('USD', {'USD': 30.0}),
      ('USD', <String, double>{}),
      ('JPY', <String, double>{}),
      ('JPY', {'JPY': 0.25}),
    ]) {
      for (final amount in [1, 49, 500, 12345, 9220000]) {
        final account = Account(
          'fx',
          currency,
          AccountKind.bank,
          amount,
          currency: currency,
        );
        final book = Book(accounts: [account], rates: rates, history: history);
        final item = _phone.copyWith(account: 'fx', amount: amount);
        final net = book.balances.netWorth(book.today).net;
        expect(net, book.balances.worthOf(account));
        expect(
          book.recurringService.worth(item),
          net,
          reason: '$amount $currency at $rates',
        );
        expect(book.recurringService.rated(item), isTrue);
      }
    }
  });

  test('an item paused has nothing pending', () {
    final paused = _rent.copyWith(active: false);
    expect(
      Book(recurring: [paused]).recurringService.pendingDate(paused),
      isNull,
    );
  });

  // Today is Sunday 2026-10-04 (support/book.dart).
  group('unpostedDates', () {
    test('the days still to book in a range skip a day let go, and '
        'begin where pendingDate does', () {
      final gym = Recurring(
        id: 'gym',
        name: '健身房',
        amount: 1200,
        day: 5,
        account: 'bank',
        category: '居家',
        start: DateTime.utc(2026, 1, 5),
        skipped: {DateTime.utc(2026, 11, 5)},
      );
      final book = Book(recurring: [gym]);
      final days = book.recurringService.unpostedDates(
        gym,
        from: DateTime.utc(2026, 9, 1),
        to: DateTime.utc(2026, 12, 31),
      );
      // September is before this month with nothing ever booked, so it is
      // not asked for; November 5 was let go.
      expect(days, [DateTime.utc(2026, 10, 5), DateTime.utc(2026, 12, 5)]);
      expect(book.recurringService.pendingDate(gym), days.first);
    });

    test('a booked month moves the days still to book on', () {
      final booked = entry(
        'g1',
        recurring: 'gym',
        date: DateTime.utc(2026, 10, 3),
        amount: 1200,
      );
      const gym = Recurring(
        id: 'gym',
        name: '健身房',
        amount: 1200,
        day: 5,
        account: 'bank',
        category: '居家',
      );
      final book = Book(recurring: [gym], entries: [booked]);
      expect(
        book.recurringService.unpostedDates(
          gym,
          from: DateTime.utc(2026, 10, 1),
          to: DateTime.utc(2026, 11, 30),
        ),
        [DateTime.utc(2026, 11, 5)],
      );
    });

    test('a day missed since the last booking stays, inside the range only; '
        'a paused item has none', () {
      final booked = entry(
        'g1',
        recurring: 'gym',
        date: DateTime.utc(2026, 8, 5),
        amount: 1200,
      );
      const gym = Recurring(
        id: 'gym',
        name: '健身房',
        amount: 1200,
        day: 5,
        account: 'bank',
        category: '居家',
      );
      final service = Book(
        recurring: [gym],
        entries: [booked],
      ).recurringService;
      expect(
        service.unpostedDates(
          gym,
          from: DateTime.utc(2026, 9, 1),
          to: DateTime.utc(2026, 10, 31),
        ),
        [DateTime.utc(2026, 9, 5), DateTime.utc(2026, 10, 5)],
      );
      expect(
        service.unpostedDates(
          gym,
          from: DateTime.utc(2026, 9, 6),
          to: DateTime.utc(2026, 10, 4),
        ),
        isEmpty,
      );
      expect(
        service.unpostedDates(
          gym.copyWith(active: false),
          from: DateTime.utc(2026, 9, 1),
          to: DateTime.utc(2026, 10, 31),
        ),
        isEmpty,
      );
    });
  });

  // Today is Sunday 2026-10-04; the rent falls due Oct 1.
  group('a day already entered by hand', () {
    Entry byHand({
      String account = 'bank',
      int amount = 12000,
      String category = '居家',
      EntryType type = EntryType.expense,
      String? recurring,
      int day = 1,
    }) => entry(
      'hand',
      date: DateTime.utc(2026, 10, day),
      account: account,
      amount: amount,
      category: category,
      type: type,
      recurring: recurring,
    );

    test('same account, kind, amount and category that day: not due', () {
      final hand = byHand();
      final service = Book(
        recurring: [_rent],
        entries: [hand],
      ).recurringService;
      expect(service.enteredByHand(_rent, DateTime.utc(2026, 10, 1)), hand);
      expect(service.pendingDate(_rent), isNull);
      expect(service.nextDate(_rent), DateTime.utc(2026, 11, 1));
      expect(service.due, isEmpty);
    });

    test('anything different, or another day, leaves the day due', () {
      for (final other in [
        byHand(account: 'cash'),
        byHand(amount: 11999),
        byHand(category: '飲食'),
        byHand(type: EntryType.income),
        byHand(recurring: 'phone'),
        byHand(day: 2),
      ]) {
        final service = Book(
          recurring: [_rent],
          entries: [other],
        ).recurringService;
        expect(service.enteredByHand(_rent, DateTime.utc(2026, 10, 1)), isNull);
        expect(service.pendingDate(_rent), DateTime.utc(2026, 10, 1));
      }
    });
  });

  // Recurring items. Today is Sunday 2026-10-04.
  group('matching bookings to days', () {
    Entry booking(String id, DateTime date) =>
        entry(id, recurring: 'rent', amount: 12000, date: date);

    test('a booking moved to the day before still settles its '
        'own period', () {
      final book = Book(
        recurring: [_rent],
        entries: [
          booking('a', DateTime.utc(2026, 9, 1)),
          // October's, moved to September 30.
          booking('b', DateTime.utc(2026, 9, 30)),
        ],
      );
      final service = book.recurringService;
      expect(service.settled(_rent), {
        'a': DateTime.utc(2026, 9, 1),
        'b': DateTime.utc(2026, 10, 1),
      });
      expect(service.pendingDate(_rent), isNull);
      expect(
        service.dueDayOf(book.entries.byId('b')!),
        DateTime.utc(2026, 10, 1),
      );
      expect(service.bookedDays(_rent).keys, [
        DateTime.utc(2026, 9, 1),
        DateTime.utc(2026, 10, 1),
      ]);
    });

    test('a booking on its day takes it first; the rest take the earliest '
        'left in their month', () {
      final book = Book(
        recurring: [_rent],
        entries: [
          booking('early', DateTime.utc(2026, 8, 31)),
          booking('oct', DateTime.utc(2026, 10, 1)),
        ],
      );
      expect(book.recurringService.settled(_rent), {
        'oct': DateTime.utc(2026, 10, 1),
        // The days open from August, the month of the earliest booking.
        'early': DateTime.utc(2026, 8, 1),
      });
      // September was neither booked nor let go.
      expect(
        book.recurringService.pendingDate(_rent),
        DateTime.utc(2026, 9, 1),
      );
    });

    test('the nearest day: the date itself, else the earliest in its '
        'month, else the nearest, the earlier of two as near', () {
      final days = [
        DateTime.utc(2026, 9, 28),
        DateTime.utc(2026, 10, 2),
        DateTime.utc(2026, 10, 20),
      ];
      DateTime? near(DateTime d, [List<DateTime>? among]) =>
          RecurringService.nearestDay(d, among ?? days);
      expect(near(DateTime.utc(2026, 10, 20)), DateTime.utc(2026, 10, 20));
      expect(near(DateTime.utc(2026, 10, 25)), DateTime.utc(2026, 10, 2));
      // Nov 1: none in November; Oct 20 is 12 days off, the nearest.
      expect(near(DateTime.utc(2026, 11, 1)), DateTime.utc(2026, 10, 20));
      // Sep 30 among Oct 2 and Sep 28 only: both 2 days off, the earlier.
      expect(
        near(DateTime.utc(2026, 9, 30), [
          DateTime.utc(2026, 10, 2),
          DateTime.utc(2026, 9, 28),
        ]),
        DateTime.utc(2026, 9, 28),
      );
      expect(near(DateTime.utc(2026, 11, 1), const []), isNull);
    });

    test('a day 恢復 brought back before every booking is due again', () {
      final back = _rent.copyWith(openFrom: DateTime.utc(2026, 7, 1));
      final book = Book(
        recurring: [back],
        entries: [booking('s', DateTime.utc(2026, 9, 1))],
      );
      expect(book.recurringService.pendingDate(back), DateTime.utc(2026, 7, 1));
      // July and August, then October: September is booked.
      expect(
        book.recurringService.unpostedDates(
          back,
          from: DateTime.utc(2000),
          to: DateTime.utc(2026, 10, 31),
        ),
        [
          DateTime.utc(2026, 7, 1),
          DateTime.utc(2026, 8, 1),
          DateTime.utc(2026, 10, 1),
        ],
      );
    });
  });

  group('booking', () {
    test('on the day asked for, not the pending one', () {
      final book = Book(recurring: [_rent]);
      final e = book.recurringService.booking(
        _rent,
        day: DateTime.utc(2026, 9, 1),
      );
      expect(e.date, DateTime.utc(2026, 9, 1));
    });

    test("a foreign day gone by takes no worth at today's rate", () {
      final usd = _rent.copyWith(account: 'usd');
      final book = Book(
        accounts: const [
          Account('usd', '美元', AccountKind.bank, 0, currency: 'USD'),
        ],
        rates: {'USD': 30},
      );
      // October 1 was three days ago: no rate of that day is kept.
      final late = book.recurringService.booking(usd);
      expect((late.date, late.home), (DateTime.utc(2026, 10, 1), null));
      // Today: today's rate. 12000 cents is 120 dollars; × 30 = 3600.
      final now = book.recurringService.booking(
        usd,
        day: DateTime.utc(2026, 10, 4),
      );
      expect(now.home, 3600);
    });

    test('a foreign day gone by takes the rate kept for its day, or '
        'the nearest earlier day\'s', () {
      final usd = _rent.copyWith(account: 'usd');
      final book = Book(
        accounts: const [
          Account('usd', '美元', AccountKind.bank, 0, currency: 'USD'),
        ],
        rates: {'USD': 30},
        history: MarketHistory(
          buying: DatedFigures({
            'USD': {BusinessDate(2026, 9, 28): 31.5},
          }),
        ),
      );
      // October 1: 9/28's board stands for it. 120 dollars x 31.5 = 3780.
      final late = book.recurringService.booking(usd);
      expect((late.date, late.home), (DateTime.utc(2026, 10, 1), 3780));
      // Before any board kept: none, as before.
      final early = book.recurringService.booking(
        usd,
        day: DateTime.utc(2026, 9, 1),
      );
      expect(early.home, isNull);
    });
  });

  test('the next day of a yearly item every three years is found', () {
    final rare = Recurring(
      id: 'rare',
      name: '換照',
      amount: 450,
      day: 3,
      account: 'bank',
      category: '居家',
      unit: RepeatUnit.year,
      every: 3,
      start: DateTime.utc(2026, 3, 3),
    );
    final service = Book(recurring: [rare]).recurringService;
    // 2026-03-03, then three years on.
    expect(service.nextDate(rare), DateTime.utc(2029, 3, 3));
    expect(service.nextDate(rare.copyWith(active: false)), isNull);
  });

  group('edges', () {
    Entry booking(String id, int month, int d) => entry(
      id,
      recurring: 'rent',
      amount: 12000,
      date: DateTime.utc(2026, month, d),
    );

    test('a booking written months ahead settles its own day', () {
      final book = Book(
        recurring: [_rent],
        entries: [booking('oct', 10, 1), booking('dec', 12, 1)],
      );
      expect(book.recurringService.settled(_rent), {
        'oct': DateTime.utc(2026, 10, 1),
        'dec': DateTime.utc(2026, 12, 1),
      });
    });

    test('a second booking of a month settles nothing: the next month is '
        'still to book when its day comes', () {
      final book = Book(
        recurring: [_rent],
        entries: [booking('sep', 9, 1), booking('extra', 9, 2)],
      );
      for (final today in [
        DateTime.utc(2026, 9, 30),
        DateTime.utc(2026, 10, 1),
        DateTime.utc(2026, 10, 20),
      ]) {
        book.today = today;
        expect(book.recurringService.settled(_rent), {
          'sep': DateTime.utc(2026, 9, 1),
        });
        expect(
          [for (final e in book.recurringService.unmatched(_rent)) e.id],
          ['extra'],
        );
        expect(
          book.recurringService.pendingDate(_rent),
          today.month == 9 ? isNull : DateTime.utc(2026, 10, 1),
        );
      }
    });

    test('one dated in the last week of a month whose own is booked settles '
        'the next, once its day has come', () {
      final book = Book(
        recurring: [_rent],
        entries: [booking('sep', 9, 1), booking('early', 9, 24)],
      )..today = DateTime.utc(2026, 9, 30);
      expect(book.recurringService.settled(_rent), {
        'sep': DateTime.utc(2026, 9, 1),
      });
      book.today = DateTime.utc(2026, 10, 1);
      expect(book.recurringService.settled(_rent), {
        'sep': DateTime.utc(2026, 9, 1),
        'early': DateTime.utc(2026, 10, 1),
      });
      // A day sooner, 8 before the month: one too many.
      final sooner = Book(
        recurring: [_rent],
        entries: [booking('sep', 9, 1), booking('early', 9, 23)],
      )..today = DateTime.utc(2026, 10, 1);
      expect(sooner.recurringService.settled(_rent), {
        'sep': DateTime.utc(2026, 9, 1),
      });
    });

    test('one that slipped seven days past the month is still of the day '
        'before; one of eight is of its own month', () {
      final item = _rentOn(28);
      for (final (late, settles) in [
        // 2026-09-28 to 10-05 is 7 days, to 10-06 it is 8.
        (5, DateTime.utc(2026, 9, 28)),
        (6, DateTime.utc(2026, 10, 28)),
      ]) {
        final book = Book(
          recurring: [item],
          entries: [booking('aug', 8, 28), booking('late', 10, late)],
        )..today = DateTime.utc(2026, 10, 10);
        expect(book.recurringService.settled(item), {
          'aug': DateTime.utc(2026, 8, 28),
          'late': settles,
        }, reason: 'booked on October $late');
      }
    });

    test('paid ahead is less than 28 days ahead: one further off is one too '
        'many', () {
      for (final (day, settles) in [
        // 2026-08-31 to 09-27 is 27 days, to 09-28 it is 28.
        (27, DateTime.utc(2026, 9, 27)),
        (28, null),
      ]) {
        final item = _rentOn(day);
        final book = Book(
          recurring: [item],
          entries: [booking('aug', 8, day), booking('ahead', 8, 31)],
        )..today = DateTime.utc(2026, 9, 30);
        expect(book.recurringService.settled(item), {
          'aug': DateTime.utc(2026, 8, day),
          'ahead': ?settles,
        }, reason: 'due on the $day');
      }
    });

    test('bookings of a schedule it no longer has take none of its days to '
        'come, nor does the last of them as one paid ahead', () {
      // Every week until 9/28, then on the 1st of every month.
      final weekly = [
        for (final d in [1, 7, 14, 21, 28]) booking('w$d', 9, d),
      ];
      final book = Book(recurring: [_rent], entries: weekly)
        ..today = DateTime.utc(2026, 10, 1);
      expect(book.recurringService.settled(_rent), {
        'w1': DateTime.utc(2026, 9, 1),
      });
    });

    test('of two days as near in other months, the earlier', () {
      // 10/16 is 30 days from 9/16 and from 11/15.
      expect(
        RecurringService.nearestDay(DateTime.utc(2026, 10, 16), [
          DateTime.utc(2026, 11, 15),
          DateTime.utc(2026, 9, 16),
        ]),
        DateTime.utc(2026, 9, 16),
      );
    });

    test('the days still to book include the last day asked', () {
      final book = Book(recurring: [_rent]);
      expect(
        book.recurringService.unpostedDates(
          _rent,
          from: DateTime.utc(2026, 10, 1),
          to: DateTime.utc(2026, 11, 1),
        ),
        [DateTime.utc(2026, 10, 1), DateTime.utc(2026, 11, 1)],
      );
    });

    test('the next day skips a day let go; a paused item has none', () {
      final book = Book(
        recurring: [
          _rent.copyWith(skipped: {DateTime.utc(2026, 11, 1)}),
        ],
        entries: [booking('oct', 10, 1)],
      );
      final item = book.recurring.all.single;
      expect(book.recurringService.nextDate(item), DateTime.utc(2026, 12, 1));
      expect(
        book.recurringService.nextDate(item.copyWith(active: false)),
        isNull,
      );
    });

    test('an item due today is due, not still to come', () {
      const today = Recurring(
        id: 'gym',
        name: '健身',
        amount: 800,
        day: 4,
        account: 'bank',
        category: '娛樂',
      );
      final book = Book(recurring: [today]);
      expect(book.recurringService.due, [today]);
      expect(book.recurringService.upcoming, isEmpty);
    });

    test('a booking for a day still to come is dated today', () {
      final book = Book(recurring: [_rent]);
      expect(
        book.recurringService
            .booking(_rent, day: DateTime.utc(2026, 10, 20))
            .date,
        day,
      );
    });
  });

  test('still to come this month: soonest first; an income item books '
      'income', () {
    const tenth = Recurring(
      id: 'tenth',
      name: '保險',
      amount: 900,
      day: 10,
      account: 'bank',
      category: '居家',
    );
    const pay = Recurring(
      id: 'pay',
      name: '薪水',
      amount: 50000,
      day: 25,
      income: true,
      account: 'bank',
      category: '薪水',
    );
    final book = Book(recurring: [_phone, tenth, pay]);
    // 10/10, 10/20, 10/25.
    expect(book.recurringService.upcoming, [tenth, _phone, pay]);
    expect(book.recurringService.booking(pay).type, EntryType.income);
    expect(book.recurringService.booking(tenth).type, EntryType.expense);
  });
}
