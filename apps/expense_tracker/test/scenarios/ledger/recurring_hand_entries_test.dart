// Review 66 2 and 3: a day of a recurring item entered by hand.
import 'package:expense_tracker/src/app/ledger_recurring.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/codec/record_json.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_recurring/ledger_recurring.dart' show Due, monthPlan;

void main() {
  const accounts = [Account('bank', '銀行', AccountKind.bank, 500000)];
  final cats = [
    Category('娛樂', 'fun', 0xFF5B8DB0),
    Category('居家', 'home', 0xFF5B8DB0),
  ];
  final nov5 = DateTime.utc(2026, 11, 5);

  Recurring item(String id, {bool auto = false, String merchant = ''}) =>
      Recurring(
        id: id,
        name: id,
        amount: 390,
        day: 5,
        account: 'bank',
        category: '娛樂',
        auto: auto,
        merchant: merchant,
        start: DateTime.utc(2026, 1, 1),
      );

  Entry hand(
    String id,
    DateTime d, {
    int amount = 390,
    String merchant = '',
    String? recurring,
  }) => Entry(
    id: id,
    date: d,
    type: EntryType.expense,
    amount: amount,
    account: 'bank',
    category: '娛樂',
    merchant: merchant,
    recurring: recurring,
  );

  Ledger book(List<Recurring> r, List<Entry> e) => Ledger(
    today: DateTime.utc(2026, 11, 20),
    accounts: accounts,
    categories: cats,
    entries: e,
    holdings: const [],
    budgets: const [],
    recurring: r,
  );

  // 2026-12-26: what is due said it was booked, the month's list asked for
  // it again until the ledger was next opened, and 入帳 booked it twice.
  test('the month\'s list has a day entered by hand as booked at once', () {
    final netflix = item('netflix');
    final ledger = book([netflix], const []);
    final reads = LedgerRecurring(ledger);
    Due due() => monthPlan(reads, 2026, 11)[5]!.single;
    expect(due().open, isTrue);
    expect(reads.due, [netflix]);

    ledger.entryCommands.add(hand('h', nov5));
    expect(due().open, isFalse);
    expect(due().booked?.id, 'h');
    expect(reads.due, isEmpty);
  });

  group('review 66 2: one hand entry stands for one item-day', () {
    test('R66-2: of two items alike, the first by id takes it', () {
      final a = item('netflix');
      final b = item('spotify');
      final s = book([a, b], [hand('h', nov5)]).recurringService;
      expect(s.unpostedDates(a, from: nov5, to: nov5), isEmpty);
      expect(s.unpostedDates(b, from: nov5, to: nov5), [nov5]);
      expect(s.enteredByHand(a, nov5)?.id, 'h');
      expect(s.enteredByHand(b, nov5), isNull);
    });

    test('two hand entries stand for both', () {
      final a = item('netflix');
      final b = item('spotify');
      final s = book(
        [a, b],
        [hand('h1', nov5), hand('h2', nov5)],
      ).recurringService;
      expect(s.enteredByHand(a, nov5)?.id, 'h1');
      expect(s.enteredByHand(b, nov5)?.id, 'h2');
    });

    test("an item naming a shop takes only that shop's entry, first", () {
      final a = item('a');
      final b = item('b', merchant: 'Spotify');
      final s = book(
        [a, b],
        [
          hand('h1', nov5, merchant: 'Spotify'),
          hand('h2', nov5, merchant: '其他'),
        ],
      ).recurringService;
      expect(s.enteredByHand(b, nov5)?.id, 'h1');
      expect(s.enteredByHand(a, nov5)?.id, 'h2');
      final only = book([b], [hand('h', nov5, merchant: '其他')]);
      expect(only.recurringService.enteredByHand(b, nov5), isNull);
    });
  });

  group('review 70 3: the shop compared as a search compares it', () {
    test('R70-3: an item naming 「Netflix」 takes a hand entry 「netflix 」', () {
      final ledger = book(
        [item('n', auto: true, merchant: 'Netflix')],
        [
          hand(
            'b10',
            DateTime.utc(2026, 10, 5),
            merchant: 'Netflix',
            recurring: 'n',
          ),
          hand('h', nov5, merchant: 'netflix '),
        ],
      );
      expect(ledger.recurringCommands.bookDue().booked, 0);
      expect(
        [
          for (final e in ledger.entries.all)
            if (e.date == nov5) e.id,
        ],
        ['h'],
      );
    });

    test('an entry naming no shop stands for an item naming one, last', () {
      final named = item('b', merchant: 'Spotify');
      final s = book([named], [hand('h', nov5)]).recurringService;
      expect(s.enteredByHand(named, nov5)?.id, 'h');
      // With an item naming no shop due the same day, that one takes it
      // first, and an entry of another shop still goes to it, not to the
      // item naming Spotify.
      final loose = item('a');
      final both = book([loose, named], [hand('h', nov5)]).recurringService;
      expect(both.enteredByHand(loose, nov5)?.id, 'h');
      expect(both.enteredByHand(named, nov5), isNull);
      final other = book(
        [loose, named],
        [hand('h1', nov5, merchant: '其他'), hand('h2', nov5)],
      ).recurringService;
      expect(other.enteredByHand(loose, nov5)?.id, 'h1');
      expect(other.enteredByHand(named, nov5)?.id, 'h2');
    });

    test('upgrade: months written by hand under the old rule still count', () {
      // A non-auto item naming its shop, months written by hand with no
      // shop or another spelling before the shop was compared: none is
      // listed as waiting, and bookDue links them all, booking nothing.
      final named = item('n', merchant: 'Netflix');
      final ledger = book(
        [named],
        [
          hand('h8', DateTime.utc(2026, 8, 5)),
          hand('h9', DateTime.utc(2026, 9, 5), merchant: 'NETFLIX'),
          hand('h10', DateTime.utc(2026, 10, 5), merchant: ' Net flix'),
          hand('h11', nov5, merchant: 'netflix'),
          hand('b7', DateTime.utc(2026, 7, 5), recurring: 'n'),
        ],
      );
      expect(
        ledger.recurringService.unpostedDates(
          named,
          from: DateTime.utc(2026, 8),
          to: nov5,
        ),
        isEmpty,
      );
      expect(ledger.recurringCommands.bookDue().booked, 0);
      expect(
        [
          for (final id in ['h8', 'h9', 'h10', 'h11'])
            ledger.entries.byId(id)!.recurring,
        ],
        ['n', 'n', 'n', 'n'],
      );
    });
  });

  group('review 66 3: a day found entered by hand stays booked', () {
    List<Entry> start() => [
      hand('b10', DateTime.utc(2026, 10, 5), recurring: 'netflix'),
      hand('h', nov5),
    ];

    test('R66-3: the hand entry corrected to 420 is not booked again', () {
      final ledger = book([item('netflix', auto: true)], start());
      expect(ledger.recurringCommands.bookDue().booked, 0);
      // Linked to the item when it was found.
      expect(ledger.entries.byId('h')!.recurring, 'netflix');
      // Corrected as the form writes it, the link kept.
      ledger.entryCommands.save(
        [hand('h', nov5, amount: 420, recurring: 'netflix')],
        replacing: ['h'],
      );
      expect(ledger.recurringCommands.bookDue().booked, 0);
      // Or written over with no link at all: the day is let go.
      ledger.entryCommands.save(
        [hand('h', nov5, amount: 430)],
        replacing: ['h'],
      );
      expect(ledger.recurringCommands.bookDue().booked, 0);
      expect(
        [
          for (final e in ledger.entries.all)
            if (e.date == nov5) e.amount,
        ],
        [430],
      );
    });

    // Review 70, 4: the link was bookDue's, not the person's choice.
    test('deleting it opens the day again, not lets it go', () {
      // Booked since October, as book step 7 keeps it.
      final ledger = book([
        item('netflix', auto: true).copyWith(firstDue: DateTime.utc(2026, 10)),
      ], start());
      ledger.recurringCommands.bookDue();
      expect(ledger.recurring.all.single.byHand, {nov5});
      ledger.entryCommands.remove('h');
      expect(ledger.recurring.all.single.skipped, isNot(contains(nov5)));
      expect(ledger.recurring.all.single.byHand, isEmpty);
      // An auto item books its day by itself again.
      expect(ledger.recurringCommands.bookDue().booked, 1);
      // A booking it made itself, deleted, lets the day go as before.
      final booking = ledger.entries.all.singleWhere((e) => e.date == nov5);
      ledger.entryCommands.remove(booking.id);
      expect(ledger.recurringCommands.bookDue().booked, 0);
      expect(ledger.recurring.all.single.skipped, contains(nov5));
    });

    test('deleted with others, it opens the day again too', () {
      final ledger = book([
        item('netflix').copyWith(firstDue: DateTime.utc(2026, 10)),
      ], start());
      ledger.recurringCommands.bookDue();
      ledger.entryCommands.removeAll(['h']);
      final s = ledger.recurringService;
      expect(
        s.unpostedDates(ledger.recurring.all.single, from: nov5, to: nov5),
        [nov5],
      );
    });

    test('the day linked is kept with the item', () {
      final ledger = book([item('netflix')], start());
      ledger.recurringCommands.bookDue();
      final kept = ledger.recurring.all.single;
      expect(recurringFromJson(recurringToJson(kept)).byHand, {nov5});
    });

    test('links are saved one by one; a refused one is told once', () {
      // A legacy entry of no amount, which no write takes now, beside a
      // day of another item that links as usual.
      final zero = Recurring(
        id: 'zero',
        name: 'zero',
        amount: 0,
        day: 5,
        account: 'bank',
        category: '居家',
        start: DateTime.utc(2026, 1, 1),
      );
      final ledger = book(
        [item('netflix'), zero],
        [
          hand('h', nov5),
          Entry(
            id: 'h0',
            date: nov5,
            type: EntryType.expense,
            amount: 0,
            account: 'bank',
            category: '居家',
          ),
        ],
      );
      var told = 0;
      ledger.problem.addListener(() {
        if (ledger.problem.value != null) told++;
      });
      ledger.recurringCommands.bookDue();
      expect(ledger.entries.byId('h')!.recurring, 'netflix');
      expect(ledger.entries.byId('h0')!.recurring, isNull);
      expect(told, 1);
      ledger.problem.value = null;
      ledger.recurringCommands.bookDue();
      ledger.recurringCommands.bookDue();
      expect(told, 1);
    });
  });
}
