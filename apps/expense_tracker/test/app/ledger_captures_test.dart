import 'package:expense_tracker/src/app/ledger_book.dart';
import 'package:expense_tracker/src/app/ledger_captures.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_captures/ledger_captures.dart' show draftsOf;
import 'package:shell/book.dart' show BookTopic;

import '../baseline/baseline_ledger.dart';
import '../support/captures.dart';

/// 通知匣 reads and changes the app's own book.
void main() {
  final today = day(2026, 12, 21);

  Ledger bookOf({List<Entry> entries = const []}) => Ledger(
    today: today,
    accounts: const [
      Account('bank', '銀行', AccountKind.bank, 0),
      Account('cube', '日常卡', AccountKind.card, 0, lastFour: '1234'),
      Account('other', '另一張卡', AccountKind.card, 0),
      Account('old', '舊卡', AccountKind.card, 0, archived: true),
    ],
    categories: starterCategories(),
    entries: entries,
    holdings: const [],
    budgets: const [],
    recurring: const [],
  );

  test('its cards are those in use, with the digits typed for them', () {
    final book = LedgerCaptures(bookOf());
    expect(
      [for (final c in book.cards) (c.id, c.name, c.fours.join())],
      [('cube', '日常卡', '1234'), ('other', '另一張卡', '')],
    );
    expect(book.today, today);
  });

  test('a shop given another name in 商家 is booked under it from then on', () {
    const told = 'GOOGLE*YOUTUBE MEMBER';
    final ledger = bookOf();
    final book = LedgerCaptures(ledger);
    ledger.captureCommands.hear([captureOf('a', merchant: told)]);
    book.book([draftsOf(book).single.entry]);
    ledger.entryCommands.renameMerchant(told, 'YouTube');
    final next = DateTime.utc(2027, 1, 20, 16, 53);
    ledger.captureCommands.hear([captureOf('b', merchant: told, at: next)]);
    expect(draftsOf(book).single.entry.merchant, 'YouTube');
  });

  test('what waits is booked as an entry, taken out again by its undo', () {
    final ledger = bookOf();
    final book = LedgerCaptures(ledger);
    ledger.captureCommands.hear([captureOf('a')]);
    final draft = draftsOf(book).single;
    final undo = book.book([draft.entry]);
    expect(ledger.entries.byId('capture-a')?.account, 'cube');
    expect(book.waiting, isEmpty);
    final booked = book.done.single;
    expect(book.entryOf(booked), ledger.entries.byId('capture-a'));
    expect(book.canPutBack('a'), isFalse);
    expect(book.spentOn(day(2026, 12, 20)), [book.entryOf(booked)]);
    undo();
    expect(ledger.entries.all, isEmpty);
    expect(book.waiting, hasLength(1));
  });

  test('left out, then put back to wait, each with its undo', () {
    final ledger = bookOf();
    final book = LedgerCaptures(ledger);
    ledger.captureCommands.hear([captureOf('a')]);
    book.ignore(['a']);
    expect(book.waiting, isEmpty);
    expect(book.canPutBack('a'), isTrue);
    final undo = book.putBack('a')!;
    expect(book.waiting, hasLength(1));
    undo();
    expect(book.waiting, isEmpty);
  });

  test('a card takes the digits it is picked for, and gives them back', () {
    final ledger = bookOf();
    final book = LedgerCaptures(ledger);
    expect(book.endsIn('cube', '1234'), isNull);
    final undo = book.endsIn('other', '5678')!;
    expect(ledger.account('other').lastFour, '5678');
    undo();
    expect(ledger.account('other').lastFour, isNull);
    // A phone pays under a number of its own: the card keeps both, and
    // both name it (A56, G30).
    final back = book.endsIn('cube', '9999')!;
    expect(ledger.account('cube').fours, ['1234', '9999']);
    expect(book.cards.first.mayEndIn('1234'), isTrue);
    expect(book.endsIn('cube', '1234'), isNull);
    back();
    expect(ledger.account('cube').fours, ['1234']);
  });

  test('a shop goes under its last category, else one its name hints at', () {
    final ledger = bookOf(
      entries: [
        Entry(
          id: 'e',
          date: day(2026, 12, 1),
          type: EntryType.expense,
          amount: 60,
          account: 'bank',
          category: starterShopping,
          merchant: '早餐店',
        ),
      ],
    );
    final book = LedgerCaptures(ledger);
    expect(book.categoryFor('早餐店'), starterShopping);
    expect(book.categoryFor('GOOGLE*YOUTUBE MEMBER'), starterSubscriptions);
    expect(book.categoryFor('UBER *TRIP'), starterTravel);
    expect(book.categoryFor('某間小店'), feeCategory);
    // With no shop named, by what the bank says; never by the last
    // spending that named none either.
    expect(book.categoryFor('', kind: '餐飲'), starterFood);
    expect(book.categoryFor('某間小店', kind: '超市∕量販'), starterHome);
    ledger.entryCommands.add(
      Entry(
        id: 'none',
        date: day(2026, 12, 2),
        type: EntryType.expense,
        amount: 60,
        account: 'bank',
        category: starterShopping,
      ),
    );
    expect(book.categoryFor(''), feeCategory);
  });

  test('a shop renamed in 記一筆 is known by that name from then on', () {
    final ledger = bookOf();
    final book = LedgerCaptures(ledger);
    ledger.captureCommands.hear([
      captureOf('a', merchant: 'GOOGLE*YOUTUBE MEMBER'),
    ]);
    ledger.entryCommands.add(
      Entry(
        id: 'capture-a',
        date: day(2026, 12, 20),
        type: EntryType.expense,
        amount: 75,
        account: 'cube',
        category: starterSubscriptions,
        merchant: 'YouTube Premium',
      ),
    );
    ledger.captureCommands
      ..settle(['capture-a'])
      ..hear([
        captureOf(
          'b',
          merchant: 'GOOGLE*YOUTUBE MEMBER',
          at: DateTime.utc(2026, 12, 21, 9),
        ),
      ]);
    expect(
      book.lastBookedAt('GOOGLE*YOUTUBE MEMBER')?.merchant,
      'YouTube Premium',
    );
    final next = draftsOf(book).single.entry;
    expect(
      (next.id, next.merchant, next.category),
      ('capture-b', 'YouTube Premium', starterSubscriptions),
    );
  });

  group('what pays the e-invoices', () {
    test('is an account in use, in NT\$, a shop is paid from', () {
      final ledger = bookOf();
      ledger.accountCommands
        ..addAccount(
          const Account('usd', '美元', AccountKind.bank, 0, currency: 'USD'),
        )
        ..addAccount(const Account('loan', '貸款', AccountKind.loan, 0));
      expect(
        [for (final p in LedgerCaptures(ledger).payers) p.id],
        ['bank', 'cube', 'other'],
      );
    });

    test('is what most of the latest month\'s were booked on', () {
      final ledger = bookOf();
      final book = LedgerCaptures(ledger);
      void booked(String id, DateTime at, String account) {
        ledger.captureCommands.hear([invoiced(id, at)]);
        final entry = draftsOf(
          book,
          payer: account,
        ).singleWhere((d) => d.capture.id == id).entry;
        // Exception to undo rule: a test's own book.
        book.book([entry]);
      }

      // What a bank told of says nothing of it.
      ledger.captureCommands.hear([captureOf('a')]);
      book.book([draftsOf(book).single.entry]);
      expect(book.lastPayer, isNull);
      for (final id in ['m', 'n', 'o']) {
        booked(id, day(2026, 10, 5), 'other');
      }
      expect(book.lastPayer, 'other');
      booked('p', day(2026, 11, 7), 'cube');
      booked('q', day(2026, 11, 6), 'bank');
      booked('r', day(2026, 11, 5), 'bank');
      expect(book.lastPayer, 'bank');
      // Moved to another account since, it counts there.
      final moved = ledger.entries.byId('capture-q')!;
      ledger.entryCommands.moveToAccount([moved], 'cube');
      expect(book.lastPayer, 'cube');
    });
  });

  test('a page watching the captures hears of one', () {
    final ledger = bookOf();
    var heard = 0;
    LedgerBook(ledger)
        .watch(const {BookTopic.captures})
        .addListener(() => heard++);
    ledger.captureCommands.hear([captureOf('a')]);
    expect(heard, 1);
  });

  test('a shop is known once money was spent there under a category still '
      'in use', () {
    Entry spent(String id, String shop, {String category = starterFood}) =>
        Entry(
          id: id,
          date: day(2026, 12, 1),
          type: EntryType.expense,
          amount: 60,
          account: 'bank',
          category: category,
          merchant: shop,
        );
    final book = LedgerCaptures(
      bookOf(
        entries: [
          spent('a', '早餐店'),
          spent('b', '舊店', category: '不用的分類'),
        ],
      ),
    );
    expect(book.knows('早餐店'), isTrue);
    for (final shop in ['舊店', '書店', '']) {
      expect(book.knows(shop), isFalse, reason: shop);
    }
  });

  test('something repeating takes its sum from its card while it runs', () {
    Recurring item(String id, int amount, {bool active = true}) => Recurring(
      id: id,
      name: id,
      amount: amount,
      day: 5,
      account: 'cube',
      category: starterFood,
      active: active,
      start: day(2026, 10, 5),
    );
    final ledger = bookOf();
    ledger.recurringCommands
      ..saveRecurring(item('video', 390))
      ..saveRecurring(item('music', 149, active: false));
    final book = LedgerCaptures(ledger);
    expect(book.repeats(390, 'cube'), isTrue);
    expect(book.repeats(390, 'other'), isFalse);
    expect(book.repeats(391, 'cube'), isFalse);
    expect(book.repeats(149, 'cube'), isFalse);
  });
}
