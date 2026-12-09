import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/ledger_data_source.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../baseline/baseline_ledger.dart';

/// D82: an account deleted or archived is told with 復原, which sets it
/// back as it was.
void main() {
  Ledger book() => ledgerOf(
    today: day(2026, 10, 4),
    accounts: const [
      Account('bank', '銀行', AccountKind.bank, 0),
      Account('spare', '備用金', AccountKind.cash, 0),
      Account('cash', '現金', AccountKind.cash, 0),
    ],
    entries: [entryOf('x', day(2026, 10, 1), EntryType.expense, 50, 'bank')],
  );

  List<String> ids(Ledger l) => [for (final a in l.accounts.all) a.id];

  test('a closing day moved a day later makes one statement across the '
      'change, not one of a single day (R59 #2)', () {
    var now = day(2026, 6, 9);
    final l = ledgerOf(
      today: now,
      clock: () => now,
      accounts: const [
        Account('card', '卡', AccountKind.card, 0, closingDay: 5, dueDay: 20),
      ],
    );
    Account card() => l.accounts.byId('card')!;
    // 6/9: closes on the 17th from 6/17.
    l.accountCommands.updateAccount(
      card().copyWith(closingDay: 17, dueDay: 11),
    );
    final (juneStart, juneDue) = card().cycleEnding(day(2026, 6, 17));
    // 7/6: closes on the 18th; the 7/17 close would leave 7/18 alone.
    now = day(2026, 7, 6);
    l.checkDay();
    l.accountCommands.updateAccount(
      card().copyWith(closingDay: 18, dueDay: 17),
    );
    expect(card().closingOn(day(2026, 7, 17)), day(2026, 6, 17));
    expect(card().closingOn(day(2026, 7, 18)), day(2026, 7, 18));
    final (start, _) = card().cycleEnding(day(2026, 7, 18));
    expect(start, day(2026, 6, 18));
    // The statement already closed keeps its days.
    expect(card().cycleEnding(day(2026, 6, 17)), (juneStart, juneDue));
    // And the next is a whole month on the new days.
    expect(_closeAfter(card(), day(2026, 7, 18)), day(2026, 8, 18));
  });

  test('a statement joined across a change of days is due on the new days '
      '(review 106 #1)', () {
    for (final (closing, due, now, newClosing, newDue, end, dueOn) in [
      // 29 / 12 to 5 / 25 on 3/25: 3/29 joins 4/5, due 4/25 not 4/12.
      (29, 12, day(2026, 3, 25), 5, 25, day(2026, 4, 5), day(2026, 4, 25)),
      // 25 / 10 to 28 / 13 on 1/20: 1/25 joins 1/28, due 2/13 not 2/10.
      (25, 10, day(2026, 1, 20), 28, 13, day(2026, 1, 28), day(2026, 2, 13)),
    ]) {
      final l = ledgerOf(
        today: now,
        accounts: [
          Account(
            'card',
            '卡',
            AccountKind.card,
            0,
            closingDay: closing,
            dueDay: due,
          ),
        ],
      );
      l.accountCommands.updateAccount(
        l.accounts
            .byId('card')!
            .copyWith(closingDay: newClosing, dueDay: newDue),
      );
      final card = l.accounts.byId('card')!;
      expect(card.closingOn(end), end);
      expect(card.cycleEnding(end).$2, dueOn);
    }
  });

  group('R59, then the days changed again before they came (review 104 '
      '#1)', () {
    /// A card closing on the 29th, due on the 12th, changed on 3/25 to
    /// 5 / 25 (R59 joins 3/29 into 4/5), [between] run on 3/26, then
    /// changed on 3/27 to [closing]: the closes from March on.
    List<DateTime> closes(int closing, [void Function(Ledger)? between]) {
      var now = day(2026, 3, 25);
      final l = ledgerOf(
        today: now,
        clock: () => now,
        accounts: const [
          Account('card', '卡', AccountKind.card, 0, closingDay: 29, dueDay: 12),
        ],
      );
      Account card() => l.accounts.byId('card')!;
      l.accountCommands.updateAccount(
        card().copyWith(closingDay: 5, dueDay: 25),
      );
      expect(card().closes, {day(2026, 3, 29): day(2026, 4, 5)});
      now = day(2026, 3, 26);
      l.checkDay();
      between?.call(l);
      now = day(2026, 3, 27);
      l.checkDay();
      l.accountCommands.updateAccount(
        card().copyWith(closingDay: closing, dueDay: 20),
      );
      final found = <DateTime>[];
      var end = day(2026, 2, 28);
      for (var i = 0; i < 3; i++) {
        end = _closeAfter(card(), end);
        found.add(end);
      }
      return found;
    }

    test('to the 3rd: joined into the bank\'s 4/3 close, no 4/5 left', () {
      expect(closes(3), [day(2026, 4, 3), day(2026, 5, 3), day(2026, 6, 3)]);
    });

    test('to the 10th: too far to join; no statement of a few days', () {
      expect(closes(10), [
        day(2026, 3, 29),
        day(2026, 4, 10),
        day(2026, 5, 10),
      ]);
    });

    test('moved to 4/2, then to the 8th: the join and its move go', () {
      expect(
        closes(
          8,
          (l) => l.accountCommands.moveClose(
            'card',
            day(2026, 3, 29),
            day(2026, 4, 2),
          ),
        ),
        [day(2026, 3, 29), day(2026, 4, 8), day(2026, 5, 8)],
      );
    });
  });

  group('a moved close, then a change of days (review 104 #2)', () {
    /// A card closing on the 29th, due on the 12th, its 3/29 close moved
    /// on 3/20 to each of [moves] in turn, its days changed on 3/21 to 5 /
    /// 25: its moved closes, and the closes from March on.
    (Map<DateTime, DateTime>, List<DateTime>) after(List<DateTime> moves) {
      var now = day(2026, 3, 20);
      final l = ledgerOf(
        today: now,
        clock: () => now,
        accounts: const [
          Account('card', '卡', AccountKind.card, 0, closingDay: 29, dueDay: 12),
        ],
      );
      Account card() => l.accounts.byId('card')!;
      for (final to in moves) {
        l.accountCommands.moveClose('card', day(2026, 3, 29), to);
      }
      final moved = card().closes;
      now = day(2026, 3, 21);
      l.checkDay();
      l.accountCommands.updateAccount(
        card().copyWith(closingDay: 5, dueDay: 25),
      );
      return (
        moved,
        [
          _closeAfter(card(), day(2026, 2, 28)),
          _closeAfter(card(), day(2026, 4, 5)),
        ],
      );
    }

    test('moved to 4/2: still joined into 4/5, no 3-day statement', () {
      expect(after([day(2026, 4, 2)]).$2, [day(2026, 4, 5), day(2026, 5, 5)]);
    });

    test('moved and moved back: nothing kept, and joined as if never '
        'moved', () {
      final (moved, closes) = after([day(2026, 4, 2), day(2026, 3, 29)]);
      expect(moved, isEmpty);
      expect(closes, [day(2026, 4, 5), day(2026, 5, 5)]);
    });
  });

  test('a close is moved only strictly between the closes before and after '
      'it, so no statement is lost (review 96 #2)', () {
    var now = day(2026, 3, 31);
    final l = ledgerOf(
      today: now,
      clock: () => now,
      accounts: const [
        Account('card', '卡', AccountKind.card, 0, closingDay: 29, dueDay: 12),
      ],
    );
    Account card() => l.accounts.byId('card')!;
    // After the 3/29 close: the cycle under way is 3/30 to 4/5.
    l.accountCommands.updateAccount(card().copyWith(closingDay: 5, dueDay: 25));
    expect(card().closes, isEmpty);
    // Onto the last close (3/29) its statement would vanish.
    expect(card().closesMoved(day(2026, 4, 5), day(2026, 3, 29)), isNull);
    expect(
      () => l.accountCommands.moveClose(
        'card',
        day(2026, 4, 5),
        day(2026, 3, 29),
      ),
      throwsA(isA<RecordRefused>()),
    );
    expect(card().closes, isEmpty);
    // The picker offers the day after the last close to a week on.
    expect(card().closeMoveRange(day(2026, 4, 5)), (
      day(2026, 3, 30),
      day(2026, 4, 12),
    ));
    l.accountCommands.moveClose('card', day(2026, 4, 5), day(2026, 3, 30));
    now = day(2026, 4, 10);
    expect(card().closingOn(now), day(2026, 3, 30));
    expect(card().cycleEnding(day(2026, 3, 30)).$1, day(2026, 3, 30));
    // A close not on the schedule cannot be moved at all.
    expect(card().closeMoveRange(day(2026, 4, 6)), isNull);
  });

  test('a deleted account comes back where it stood', () {
    final l = book();
    final undo = l.accountCommands.removeAccount('spare')!;
    expect(ids(l), ['bank', 'cash']);
    undo();
    expect(ids(l), ['bank', 'spare', 'cash']);
    // Run again, it adds no second one.
    undo();
    expect(ids(l), ['bank', 'spare', 'cash']);
  });

  test('one in use, or none, is not deleted and gives no undo', () {
    final l = book();
    expect(l.accountCommands.removeAccount('bank'), isNull);
    expect(l.accountCommands.removeAccount('none'), isNull);
    expect(ids(l), ['bank', 'spare', 'cash']);
  });

  test('archiving gives an undo that brings it back; again, nothing', () {
    final l = book();
    final undo = l.accountCommands.setArchived('bank', archived: true)!;
    expect(l.account('bank').archived, isTrue);
    expect(l.accountCommands.setArchived('bank', archived: true), isNull);
    expect(l.accountCommands.setArchived('none', archived: true), isNull);
    undo();
    expect(l.account('bank').archived, isFalse);
    // Brought back by hand since: the undo leaves it.
    final again = l.accountCommands.setArchived('bank', archived: true)!;
    l.accountCommands.setArchived('bank', archived: false);
    again();
    expect(l.account('bank').archived, isFalse);
  });

  group('DEB-01: a person who still owes money', () {
    Ledger lent() => ledgerOf(
      today: day(2026, 10, 4),
      accounts: const [
        Account('bank', '銀行', AccountKind.bank, 100000),
        Account('ann', '阿安', AccountKind.receivable, 0),
      ],
      entries: [
        entryOf(
          'lend',
          day(2026, 10, 1),
          EntryType.transfer,
          5000,
          'bank',
          to: 'ann',
        ),
      ],
    );

    test('is not archived, and stays in sight', () {
      final l = lent();
      expect(
        () => l.accountCommands.setArchived('ann', archived: true),
        throwsA(
          isA<RecordRefused>().having((r) => r.issues, 'issues', [
            isA<ArchivedOwing>(),
          ]),
        ),
      );
      expect(l.account('ann').archived, isFalse);
      // A bank account keeps its balance archived.
      expect(l.accountCommands.setArchived('bank', archived: true), isNotNull);
    });

    test('paid back, is archived; brought back and owing again, the undo '
        'of bringing them back leaves them in sight', () {
      final l = lent();
      l.entryCommands.add(
        entryOf(
          'back',
          day(2026, 10, 2),
          EntryType.transfer,
          5000,
          'ann',
          to: 'bank',
        ),
      );
      expect(l.accountCommands.setArchived('ann', archived: true), isNotNull);
      expect(l.account('ann').archived, isTrue);
      final undo = l.accountCommands.setArchived('ann', archived: false)!;
      l.entryCommands.add(
        entryOf(
          'again',
          day(2026, 10, 3),
          EntryType.transfer,
          300,
          'bank',
          to: 'ann',
        ),
      );
      undo();
      expect(l.account('ann').archived, isFalse);
    });

    test('lent money on a day still to come, is not archived; settled '
        'today, is', () {
      final l = ledgerOf(
        today: day(2026, 10, 4),
        accounts: const [
          Account('bank', '銀行', AccountKind.bank, 100000),
          Account('ann', '阿安', AccountKind.receivable, 0),
        ],
        entries: [
          // Six days ahead: nothing owed today, 5000 from 2026-10-10.
          entryOf(
            'lend',
            day(2026, 10, 10),
            EntryType.transfer,
            5000,
            'bank',
            to: 'ann',
          ),
        ],
      );
      expect(l.balanceService.balance('ann'), 0);
      expect(l.balanceService.finalBalance('ann'), 5000);
      expect(
        () => l.accountCommands.setArchived('ann', archived: true),
        throwsA(
          isA<RecordRefused>().having((r) => r.issues, 'issues', [
            isA<ArchivedOwing>(),
          ]),
        ),
      );
      expect(l.account('ann').archived, isFalse);
      // Paid back today: 5000 - 5000 = 0 once the lend's day has come.
      l.entryCommands.add(
        entryOf(
          'back',
          day(2026, 10, 4),
          EntryType.transfer,
          5000,
          'ann',
          to: 'bank',
        ),
      );
      expect(l.accountCommands.setArchived('ann', archived: true), isNotNull);
    });

    test('review 36: lent money dated 400 days ahead, beyond the year an '
        'entry may now be dated on, is still owed, and archived once settled on '
        'its day (D121)', () {
      final l = ledgerOf(
        today: day(2026, 10, 4),
        accounts: const [
          Account('bank', '銀行', AccountKind.bank, 100000),
          Account('ann', '阿安', AccountKind.receivable, 0),
        ],
        entries: [
          // 2026-10-04 + 400 days = 2027-11-08, as a clock set forward and
          // corrected, or a restore, can leave in the book.
          entryOf(
            'lend',
            day(2027, 11, 8),
            EntryType.transfer,
            5000,
            'bank',
            to: 'ann',
          ),
        ],
      );
      expect(l.balanceService.finalBalance('ann'), 5000);
      expect(l.balanceService.lastDayAhead('ann'), day(2027, 11, 8));
      expect(
        () => l.accountCommands.setArchived('ann', archived: true),
        throwsA(
          isA<RecordRefused>().having((r) => r.issues, 'issues', [
            isA<ArchivedOwing>(),
          ]),
        ),
      );
      expect(l.account('ann').archived, isFalse);
      // Settled on that day, beyond the year ahead (D121), then archived.
      final back = entryOf(
        'back',
        day(2027, 11, 8),
        EntryType.transfer,
        5000,
        'ann',
        to: 'bank',
      );
      expect(() => l.entryCommands.add(back), throwsA(isA<RecordRefused>()));
      l.entryCommands.addSettlement(back, 'ann');
      expect(l.balanceService.finalBalance('ann'), 0);
      expect(l.accountCommands.setArchived('ann', archived: true), isNotNull);
      expect(l.account('ann').archived, isTrue);
    });

    test('review 38 1: the settlement dated 400 days ahead is edited and '
        'brought back from the trash on its day, but not moved to a day '
        'that far ahead', () {
      final l = ledgerOf(
        today: day(2026, 10, 4),
        accounts: const [
          Account('bank', '銀行', AccountKind.bank, 100000),
          Account('ann', '阿安', AccountKind.receivable, 0),
        ],
        entries: [
          // 2026-10-04 + 400 days = 2027-11-08, beyond 2027-10-04.
          entryOf(
            'lend',
            day(2027, 11, 8),
            EntryType.transfer,
            5000,
            'bank',
            to: 'ann',
          ),
        ],
      );
      final back = entryOf(
        'back',
        day(2027, 11, 8),
        EntryType.transfer,
        5000,
        'ann',
        to: 'bank',
      );
      l.entryCommands.addSettlement(back, 'ann');
      // An edit of its note keeps its day.
      l.entryCommands.save(
        [back.withLabels(merchant: 'x')],
        replacing: ['back'],
      );
      expect(l.entries.byId('back')!.merchant, 'x');
      // Deleted by mistake and brought back (復原).
      final removed = l.entryCommands.remove('back')!;
      expect(l.entries.byId('back'), isNull);
      expect(l.entryCommands.restore(removed), isTrue);
      expect(l.entries.byId('back'), isNotNull);
      expect(l.balanceService.finalBalance('ann'), 0);
      // The lend, edited on its own day, too.
      l.entryCommands.replaceAll([
        l.entries.byId('lend')!.withLabels(merchant: 'y'),
      ]);
      expect(l.entries.byId('lend')!.merchant, 'y');
      // A day moved, still beyond the year ahead, is refused.
      expect(
        () => l.entryCommands.save(
          [
            entryOf(
              'back',
              day(2027, 11, 9),
              EntryType.transfer,
              5000,
              'ann',
              to: 'bank',
            ),
          ],
          replacing: ['back'],
        ),
        throwsA(
          isA<RecordRefused>().having((r) => r.issues, 'issues', [
            isA<DateTooFarAhead>(),
          ]),
        ),
      );
      expect(l.entries.byId('back')!.date, day(2027, 11, 8));
    });
  });

  test('review 77, 1: 復原 of a deleted loan after a refused write and a '
      'reload brings its terms back', () async {
    Ledger book(LedgerDataSource? source, {bool withLoan = true}) => Ledger(
      today: DateTime.utc(2026, 10, 4),
      loans: withLoan
          ? {'car': const LoanTerms(rate: 200, months: 120)}
          : const {},
      accounts: [
        const Account('bank', '銀行', AccountKind.bank, 5000),
        if (withLoan) const Account('car', '車貸', AccountKind.loan, -1000),
      ],
      categories: const [],
      entries: const [],
      holdings: const [],
      budgets: const [],
      recurring: const [],
      dataSource: source,
    );
    // The disk once the loan is dropped; the second write is refused.
    final source = _RefusesSecond(() async => book(null, withLoan: false));
    final ledger = book(source);
    final undo = ledger.accountCommands.removeAccount('car')!;
    ledger.accountCommands.setArchived('bank', archived: true);
    await ledger.settled;
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await ledger.settled;
    expect(source.refused, 1);
    expect(ledger.loanOf('car'), isNull);
    undo();
    expect(ledger.accounts.contains('car'), isTrue);
    expect(ledger.loanOf('car')?.rate, 200);
    expect(ledger.loanOf('car')?.months, 120);
  });
}

final class _RefusesSecond implements LedgerDataSource {
  _RefusesSecond(this._load);
  final Future<Ledger> Function() _load;
  var _n = 0;
  var refused = 0;

  @override
  Future<Ledger> load() => _load();

  @override
  Future<void> keep(WriteBatch batch) async {
    if (++_n == 2) {
      refused++;
      throw const DataSourceException('disk full (injected)');
    }
  }
}

/// The first statement close after [end]: the close of the statement that
/// starts the day after it.
DateTime _closeAfter(Account card, DateTime end) => const ScheduleBilling()
    .statementOf(card, end.add(const Duration(days: 1)))
    .$2;
