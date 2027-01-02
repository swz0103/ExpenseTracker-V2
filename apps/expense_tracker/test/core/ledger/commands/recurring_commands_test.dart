import 'package:core/foundation_values.dart' show BusinessDate;
import 'package:core/fx/dated_figures.dart' show DatedFigures, MarketHistory;
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../baseline/baseline_ledger.dart' show ledgerOf;

/// What the recurring commands write when days fall due, when a
/// day is brought back and when an item changes.
void main() {
  final today = DateTime.utc(2026, 11, 13);

  Recurring rent({
    bool auto = true,
    String account = 'bank',
    Set<DateTime> skipped = const {},
  }) => Recurring(
    id: 'rent',
    name: '房租',
    amount: 15000,
    day: 1,
    account: account,
    category: '居家',
    auto: auto,
    start: DateTime.utc(2026, 1, 1),
    skipped: skipped,
  );

  Entry booked(int month) => Entry(
    id: 'r$month',
    date: DateTime.utc(2026, month, 1),
    type: EntryType.expense,
    amount: 15000,
    account: 'bank',
    category: '居家',
    recurring: 'rent',
  );

  Ledger book({
    List<Recurring>? recurring,
    List<Entry> entries = const [],
    Map<String, double> rates = const {},
  }) => Ledger(
    today: today,
    accounts: const [
      Account('bank', '銀行', AccountKind.bank, 500000),
      Account('old', '舊帳戶', AccountKind.bank, 0, archived: true),
      Account('usd', '美元', AccountKind.bank, 0, currency: 'USD'),
    ],
    categories: [Category('居家', 'home', 0xFF5B8DB0)],
    entries: entries,
    holdings: const [],
    budgets: const [],
    recurring: recurring ?? [rent()],
    rates: rates,
  );

  List<DateTime> days(Ledger ledger) => [
    for (final e in ledger.entries.all)
      if (e.recurring == 'rent') e.date,
  ]..sort();

  group('bookDue', () {
    test('one day waiting is booked by itself', () {
      final ledger = book(entries: [booked(10)]);
      final due = ledger.recurringCommands.bookDue();
      expect(due.booked, 1);
      expect(due.held, isEmpty);
      expect(days(ledger).last, DateTime.utc(2026, 11, 1));
    });

    test('more than one day waiting is held, listed with its days', () {
      final ledger = book(entries: [booked(8)]);
      final due = ledger.recurringCommands.bookDue();
      expect(due.booked, 0);
      final held = due.held.single;
      expect(held.days, [
        DateTime.utc(2026, 9, 1),
        DateTime.utc(2026, 10, 1),
        DateTime.utc(2026, 11, 1),
      ]);
      expect(
        (held.confirmable, held.closed, held.refusal),
        (true, false, null),
      );
      expect(ledger.entries.length, 1, reason: 'nothing booked yet');
    });

    test('an item into a closed account is held, not booked', () {
      final ledger = book(recurring: [rent(account: 'old')]);
      final held = ledger.recurringCommands.bookDue().held.single;
      expect((held.closed, held.confirmable), (true, false));
      expect(ledger.entries.all, isEmpty);
    });

    test('a foreign day gone by waits with why', () {
      final ledger = book(
        recurring: [rent(account: 'usd')],
        rates: const {'USD': 32.0},
      );
      final held = ledger.recurringCommands.bookDue().held.single;
      expect(held.refusal, isA<MissingHomeAmount>());
      expect(held.confirmable, isFalse);
      // No board kept at all: none too old.
      expect(held.boardTooOld, isFalse);
      expect(ledger.entries.all, isEmpty);
    });

    test('a foreign day whose nearest board is too old waits, '
        'saying so', () {
      Ledger withBoard(BusinessDate on) => Ledger(
        today: today,
        accounts: const [
          Account('usd', '美元', AccountKind.bank, 0, currency: 'USD'),
        ],
        categories: [Category('居家', 'home', 0xFF5B8DB0)],
        entries: const [],
        holdings: const [],
        budgets: const [],
        // Due only on 11/1.
        recurring: [
          Recurring(
            id: 'rent',
            name: '房租',
            amount: 15000,
            day: 1,
            account: 'usd',
            category: '居家',
            auto: true,
            start: DateTime.utc(2026, 11, 1),
          ),
        ],
        rates: const {'USD': 32.0},
        history: MarketHistory(
          buying: DatedFigures({
            'USD': {on: 30.0},
          }),
        ),
      );
      // 9/1 is 61 days before 11/1, more than doubtfulMoveKeptDays (30).
      final old = withBoard(BusinessDate(2026, 9, 1));
      final held = old.recurringCommands.bookDue().held.single;
      expect(held.refusal, isA<MissingHomeAmount>());
      expect(held.boardTooOld, isTrue);
      expect(old.entries.all, isEmpty);
      // 10/15 is 17 days before: booked by itself at 30, US\$150 = 4,500.
      final recent = withBoard(BusinessDate(2026, 10, 15));
      expect(recent.recurringCommands.bookDue().booked, 1);
      expect(recent.entries.all.single.home, 4500);
    });

    test('a booking too many is asked about once, never taken for the next '
        'day due nor booked beside it unasked', () {
      var now = today;
      final ledger = Ledger(
        today: now,
        clock: () => now,
        accounts: const [Account('bank', '銀行', AccountKind.bank, 500000)],
        categories: [Category('居家', 'home', 0xFF5B8DB0)],
        entries: [
          booked(11),
          // November's rent again, on the 5th: a mistake, or December's?
          Entry(
            id: 'again',
            date: DateTime.utc(2026, 11, 5),
            type: EntryType.expense,
            amount: 15000,
            account: 'bank',
            category: '居家',
            recurring: 'rent',
          ),
        ],
        holdings: const [],
        budgets: const [],
        recurring: [rent()],
      );
      expect(ledger.recurringCommands.bookDue().held, isEmpty);
      now = DateTime.utc(2026, 12, 1);
      ledger.checkDay();
      final december = ledger.recurringCommands.bookDue();
      expect(december.booked, 0);
      expect(december.held.single.days, [DateTime.utc(2026, 12, 1)]);
      ledger.recurringCommands.skipAll(
        december.held.single.item,
        december.held.single.days,
      );
      // Known by then: January is booked by itself.
      now = DateTime.utc(2027, 1, 1);
      ledger.checkDay();
      expect(ledger.recurringCommands.bookDue().booked, 1);
      expect(days(ledger).last, DateTime.utc(2027, 1, 1));
    });

    test('AutoBooking.none books and holds nothing', () {
      expect(AutoBooking.none.booked, 0);
      expect(AutoBooking.none.held, isEmpty);
    });
  });

  group('bookDays', () {
    test('books each day confirmed on its own day, all at once', () {
      final ledger = book(entries: [booked(8)]);
      final booked3 = ledger.recurringCommands.bookDays(
        ledger.recurring.all.single,
        [DateTime.utc(2026, 9, 1), DateTime.utc(2026, 11, 1)],
      );
      expect(booked3, 2);
      expect(days(ledger), [
        DateTime.utc(2026, 8, 1),
        DateTime.utc(2026, 9, 1),
        DateTime.utc(2026, 11, 1),
      ]);
    });

    test('at most bookedAtOnce days of one item in one go', () {
      final daily = Recurring(
        id: 'rent',
        name: '早餐',
        amount: 50,
        day: 1,
        account: 'bank',
        category: '居家',
        unit: RepeatUnit.day,
        start: DateTime.utc(2026, 1, 1),
      );
      final ledger = book(recurring: [daily]);
      final all = [
        for (var d = 0; d < 100; d++)
          DateTime.utc(2026, 1, 1).add(Duration(days: d)),
      ];
      expect(RecurringCommands.bookedAtOnce, 62);
      expect(ledger.recurringCommands.bookDays(daily, all), 62);
    });

    test('a foreign day with no rate of its own is left', () {
      final ledger = book(
        recurring: [rent(account: 'usd')],
        rates: const {'USD': 32.0},
      );
      final item = ledger.recurring.all.single;
      expect(
        ledger.recurringCommands.bookDays(item, [DateTime.utc(2026, 11, 1)]),
        0,
      );
    });
  });

  test('confirm books only a day still open; with none, '
      'nothing, never a second entry dated today', () {
    final ledger = book(recurring: [rent(auto: false)], entries: [booked(10)]);
    final item = ledger.recurring.all.single;
    // November 1 is open (today 11/13): booked on its day.
    expect(ledger.recurringCommands.confirm(item), isTrue);
    expect(days(ledger), [
      DateTime.utc(2026, 10, 1),
      DateTime.utc(2026, 11, 1),
    ]);
    // Nothing open now: neither asked again, nor a day booked, nor one it
    // does not fall on, books anything.
    expect(ledger.recurringService.pendingDate(item), isNull);
    expect(ledger.recurringCommands.confirm(item), isFalse);
    for (final day in [DateTime.utc(2026, 11, 1), DateTime.utc(2026, 11, 2)]) {
      expect(ledger.recurringCommands.confirm(item, day: day), isFalse);
    }
    expect(days(ledger), [
      DateTime.utc(2026, 10, 1),
      DateTime.utc(2026, 11, 1),
    ]);
  });

  test('confirm books the day asked for', () {
    final ledger = book(recurring: [rent(auto: false)]);
    ledger.recurringCommands.confirm(
      ledger.recurring.all.single,
      day: DateTime.utc(2026, 11, 1),
    );
    expect(days(ledger), [DateTime.utc(2026, 11, 1)]);
  });

  test('恢復 a day before every booking brings it back as due, and '
      '入帳 books that day', () {
    final ledger = book(
      recurring: [
        rent(auto: false, skipped: {DateTime.utc(2026, 6, 1)}),
      ],
      entries: [booked(10)],
    );
    final item = ledger.recurring.all.single;
    ledger.recurringCommands.unskip(item, DateTime.utc(2026, 6, 1));
    final back = ledger.recurring.all.single;
    expect(back.skipped, isEmpty);
    expect(back.openFrom, DateTime.utc(2026, 6, 1));
    expect(ledger.recurringService.pendingDate(back), DateTime.utc(2026, 6, 1));
    expect(
      ledger.recurringService.booking(back).date,
      DateTime.utc(2026, 6, 1),
    );
  });

  test('paused in June, resumed on 2026-10-04: nothing is due '
      'before then, each missed day let go and brought back one by one', () {
    final gym = Recurring(
      id: 'gym',
      name: '健身房',
      amount: 1200,
      day: 5,
      account: 'bank',
      category: '居家',
      auto: true,
      start: DateTime.utc(2026, 1, 5),
      active: false,
    );
    final ledger = Ledger(
      today: DateTime.utc(2026, 10, 4),
      accounts: const [Account('bank', '銀行', AccountKind.bank, 500000)],
      categories: [Category('居家', 'home', 0xFF5B8DB0)],
      entries: [
        for (final m in [1, 2, 3, 4, 5])
          Entry(
            id: 'g$m',
            date: DateTime.utc(2026, m, 5),
            type: EntryType.expense,
            amount: 1200,
            account: 'bank',
            category: '居家',
            recurring: 'gym',
          ),
      ],
      holdings: const [],
      budgets: const [],
      recurring: [gym],
    );
    ledger.recurringCommands.resume(gym);
    final on = ledger.recurring.all.single;
    expect(on.active, isTrue);
    // June 5 to September 5 were missed while paused.
    expect(on.skipped, {
      for (final m in [6, 7, 8, 9]) DateTime.utc(2026, m, 5),
    });
    final service = ledger.recurringService;
    expect(
      service.unpostedDates(
        on,
        from: DateTime.utc(1),
        to: DateTime.utc(2026, 10, 3),
      ),
      isEmpty,
    );
    expect(service.due, isEmpty);
    expect(service.pendingDate(on), DateTime.utc(2026, 10, 5));
    // Nothing was booked, by itself or otherwise.
    expect(ledger.recurringCommands.bookDue().booked, 0);
    expect(ledger.entries.all, hasLength(5));
    // One of them brought back is due again.
    ledger.recurringCommands.unskip(on, DateTime.utc(2026, 8, 5));
    expect(
      service.pendingDate(ledger.recurring.all.single),
      DateTime.utc(2026, 8, 5),
    );
  });

  test('略過 lets a due day go; 全部略過 every day waiting, in one save; a '
      'day the item does not fall on is not kept', () {
    final ledger = book(recurring: [rent(auto: false)], entries: [booked(8)]);
    final item = ledger.recurring.all.single;
    expect(ledger.recurringService.pendingDate(item), DateTime.utc(2026, 9, 1));
    ledger.recurringCommands.skip(item, DateTime.utc(2026, 9, 1));
    expect(ledger.recurring.all.single.skipped, {DateTime.utc(2026, 9, 1)});
    expect(
      ledger.recurringService.pendingDate(ledger.recurring.all.single),
      DateTime.utc(2026, 10, 1),
    );
    ledger.recurringCommands.skipAll(ledger.recurring.all.single, [
      DateTime.utc(2026, 10, 1),
      DateTime.utc(2026, 11, 1),
      DateTime.utc(2026, 11, 2),
    ]);
    expect(ledger.recurring.all.single.skipped, {
      DateTime.utc(2026, 9, 1),
      DateTime.utc(2026, 10, 1),
      DateTime.utc(2026, 11, 1),
    });
    expect(
      ledger.recurringService.pendingDate(ledger.recurring.all.single),
      isNull,
    );
  });

  test('a day let go that the changed item no longer falls on is '
      'forgotten', () {
    final ledger = book(
      recurring: [
        rent(
          auto: false,
          skipped: {DateTime.utc(2026, 9, 1), DateTime.utc(2026, 10, 1)},
        ),
      ],
    );
    final old = ledger.recurring.all.single;
    // Now on the 10th: neither day let go is one of its days.
    ledger.recurringCommands.saveRecurring(
      Recurring(
        id: old.id,
        name: old.name,
        amount: old.amount,
        day: 10,
        account: old.account,
        category: old.category,
        start: old.start,
        skipped: {...old.skipped, DateTime.utc(2026, 11, 10)},
      ),
    );
    expect(ledger.recurring.all.single.skipped, {DateTime.utc(2026, 11, 10)});
  });

  test('an item never booked whose day is changed is set up anew, with no '
      'days kept from before', () {
    final ledger = book();
    final old = ledger.recurring.all.single;
    Recurring on(int day) => Recurring(
      id: old.id,
      name: old.name,
      amount: old.amount,
      day: day,
      account: old.account,
      category: old.category,
      auto: old.auto,
      start: old.start,
    );
    ledger.recurringCommands.saveRecurring(on(10));
    var kept = ledger.recurring.all.single;
    expect((kept.earlierDays.length, kept.scheduledFrom), (0, null));
    expect(ledger.recurringCommands.bookDue().booked, 1);
    expect(days(ledger), [DateTime.utc(2026, 11, 10)]);
    // Booked now: the day it was booked for stays when it moves again.
    ledger.recurringCommands.saveRecurring(on(20));
    kept = ledger.recurring.all.single;
    expect(kept.earlierDays, {DateTime.utc(2026, 11, 10)});
    expect(kept.scheduledFrom, DateTime.utc(2026, 12, 1));
  });

  test('a recurring item deleted comes back where it stood', () {
    Recurring item(String id) => Recurring(
      id: id,
      name: id,
      amount: 100,
      day: 1,
      account: 'bank',
      category: '居家',
    );
    final l = Ledger(
      today: today,
      accounts: const [Account('bank', '銀行', AccountKind.bank, 0)],
      categories: const [],
      entries: const [],
      holdings: const [],
      budgets: const [],
      recurring: [item('a'), item('b'), item('c')],
    );
    final undo = l.recurringCommands.removeRecurring('b')!;
    expect([for (final r in l.recurring.all) r.id], ['a', 'c']);
    undo();
    expect([for (final r in l.recurring.all) r.id], ['a', 'b', 'c']);
    // Run again, no second copy.
    undo();
    expect(l.recurring.all, hasLength(3));
    expect(l.recurringCommands.removeRecurring('none'), isNull);
  });

  test('an item put back is under its category as that is called now, or '
      'the one it was merged into', () {
    Ledger book() => ledgerOf(
      today: DateTime.utc(2026, 10, 4),
      accounts: const [Account('bank', '銀行', AccountKind.bank, 0)],
      categories: [
        for (final name in ['居家', '交通']) Category(name, 'other', 1),
      ],
      recurring: const [
        Recurring(
          id: 'rent',
          name: '房租',
          amount: 1,
          day: 1,
          account: 'bank',
          category: '居家',
        ),
      ],
    );
    for (final merged in [false, true]) {
      final l = book();
      final undo = l.recurringCommands.removeRecurring('rent')!;
      l.categoryCommands.updateCategory(
        '居家',
        l.category('居家').copyWith(name: '住'),
      );
      if (merged) l.categoryCommands.mergeCategory('住', '交通');
      undo();
      expect(l.recurring.all.single.category, merged ? '交通' : '住');
    }
  });
}
