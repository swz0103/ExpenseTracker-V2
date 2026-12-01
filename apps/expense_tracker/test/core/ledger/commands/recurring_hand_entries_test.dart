// Review 66 2 and 3: a day of a recurring item entered by hand.
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:flutter_test/flutter_test.dart';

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

    test('deleting it lets the day go, as for any booking', () {
      final ledger = book([item('netflix', auto: true)], start());
      ledger.recurringCommands.bookDue();
      ledger.entryCommands.remove('h');
      expect(ledger.recurringCommands.bookDue().booked, 0);
      expect(ledger.recurring.all.single.skipped, contains(nov5));
    });
  });
}
