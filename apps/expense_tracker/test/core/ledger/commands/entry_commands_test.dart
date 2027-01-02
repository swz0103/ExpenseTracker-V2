import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:flutter_test/flutter_test.dart';

/// Putting a deleted entry back from the trash (what holds it back, all or
/// nothing) and which let-go day a restored booking takes back; A
/// restore told once, groups weighed whole, an undo held like the trash.
void main() {
  // A purchase of 300 and its refund on 銀行; g1 on 銀行 and g2 on 舊
  // written as one (group G); a on 銀行 alone.
  // With [refundIn], the refund is written in that group too.
  Ledger book20({
    int refund = 100,
    String refundOn = 'bank',
    String? refundIn,
  }) => Ledger(
    today: DateTime.utc(2026, 10, 1),
    accounts: const [
      Account('bank', '銀行', AccountKind.bank, 1000),
      Account('old', '舊', AccountKind.bank, 1000),
    ],
    categories: const [],
    entries: [
      Entry(
        id: 'buy',
        date: DateTime.utc(2026, 9, 20),
        type: EntryType.expense,
        amount: 300,
        account: 'bank',
      ),
      Entry(
        id: 'ref',
        date: DateTime.utc(2026, 9, 21),
        type: EntryType.income,
        amount: refund,
        account: refundOn,
        refundOf: 'buy',
        group: refundIn,
      ),
      Entry(
        id: 'g1',
        date: DateTime.utc(2026, 9, 22),
        type: EntryType.expense,
        amount: 5,
        account: 'bank',
        group: 'G',
      ),
      Entry(
        id: 'g2',
        date: DateTime.utc(2026, 9, 22),
        type: EntryType.expense,
        amount: 5,
        account: 'old',
        group: 'G',
      ),
      Entry(
        id: 'a',
        date: DateTime.utc(2026, 9, 23),
        type: EntryType.expense,
        amount: 7,
        account: 'bank',
      ),
    ],
    holdings: const [],
    budgets: const [],
    recurring: const [],
  );

  void close(Ledger l, String id) =>
      l.accountCommands.updateAccount(l.account(id).copyWith(archived: true));

  List<String> live(Ledger l) => [for (final e in l.entries.all) e.id];

  List<String> trashed(Ledger l) =>
      [for (final t in l.trash.all) t.entry.id]..sort();

  /// What a listener sees of [l]: the entries, the trash, whether 銀行 is
  /// closed and its balance.
  String seen(Ledger l) =>
      '${live(l)} ${trashed(l)} ${l.account('bank').archived} '
      '${l.balanceService.balance('bank')}';

  group('a restore is one quiet change', () {
    test('restored with its purchase: every listener, and the problem, hear '
        'of it once, at rest', () {
      final ledger = book20();
      ledger.entryCommands.remove('ref');
      ledger.entryCommands.remove('buy');
      close(ledger, 'bank');
      final before = seen(ledger);
      final states = <String>[];
      final watched = <String>[];
      ledger.addListener(() => states.add(seen(ledger)));
      ledger
          .watch(const {Topic.entries})
          .addListener(() => watched.add(seen(ledger)));
      ledger.problem.addListener(() => states.add('problem'));
      final ok = ledger.entryCommands.restoreTrashed(
        ledger.trash.all.firstWhere((t) => t.entry.id == 'ref'),
        reopen: true,
        withOriginal: true,
      );
      expect(ok, isTrue);
      // 1000 - 300 + 100 - 5 - 7.
      const after = '[buy, ref, g1, g2, a] [] false 788';
      expect(before, '[g1, g2, a] [buy, ref] true 988');
      expect(states, [after]);
      expect(watched, [after]);
    });

    test('refused (a refund of 400 for a purchase of 300): the problem and '
        'one change, both after it is all undone', () {
      final ledger = book20(refund: 400);
      ledger.entryCommands.remove('ref');
      ledger.entryCommands.remove('buy');
      close(ledger, 'bank');
      final before = seen(ledger);
      final states = <String>[];
      ledger.addListener(() => states.add(seen(ledger)));
      ledger.problem.addListener(() => states.add('problem ${seen(ledger)}'));
      final ok = ledger.entryCommands.restoreTrashed(
        ledger.trash.all.firstWhere((t) => t.entry.id == 'ref'),
        reopen: true,
        withOriginal: true,
      );
      expect(ok, isFalse);
      expect(seen(ledger), before);
      expect(states, ['problem $before', before]);
    });
  });

  group('what comes back with a group is weighed with it', () {
    test('a group member on a closed account holds the whole group', () {
      final ledger = book20();
      ledger.entryCommands.removeAll(['g1', 'g2']);
      close(ledger, 'old');
      final g1 = ledger.trash.all.firstWhere((t) => t.entry.id == 'g1');
      final holds = ledger.entryCommands.holdsOf(g1);
      expect(holds, [isA<ClosedAccounts>()]);
      expect((holds.single as ClosedAccounts).accounts.map((a) => a.id), [
        'old',
      ]);
      expect(ledger.entryCommands.restoreTrashed(g1), isFalse);
      expect(trashed(ledger), ['g1', 'g2']);
      expect(ledger.entryCommands.restoreTrashed(g1, reopen: true), isTrue);
      expect(ledger.account('old').archived, isFalse);
      expect(trashed(ledger), isEmpty);
    });

    test('a refund among the group, its purchase in the trash, holds the '
        'group until the purchase comes back with it', () {
      final ledger = book20(refundIn: 'G');
      ledger.entryCommands.remove('buy');
      ledger.entryCommands.removeAll(['g1', 'g2', 'ref']);
      final g1 = ledger.trash.all.firstWhere((t) => t.entry.id == 'g1');
      final holds = ledger.entryCommands.holdsOf(g1);
      expect(holds, [isA<OriginalInTrash>()]);
      expect((holds.single as OriginalInTrash).original.entry.id, 'buy');
      expect(ledger.entryCommands.restoreTrashed(g1), isFalse);
      expect(trashed(ledger), ['buy', 'g1', 'g2', 'ref']);
      expect(
        ledger.entryCommands.restoreTrashed(g1, withOriginal: true),
        isTrue,
      );
      expect(live(ledger), ['buy', 'ref', 'g1', 'g2', 'a']);
      expect(trashed(ledger), isEmpty);
    });

    test('a refund among the group goes for good with its purchase, and '
        'the rest of the group comes back', () {
      final ledger = book20(refundIn: 'G');
      ledger.entryCommands.remove('buy');
      ledger.entryCommands.removeAll(['g1', 'g2', 'ref']);
      final emptied = ledger.entryCommands.discardTrashed(
        ledger.trash.all.where((t) => t.entry.id == 'buy').toList(),
      );
      expect(emptied, 2);
      expect(trashed(ledger), ['g1', 'g2']);
      final g1 = ledger.trash.all.firstWhere((t) => t.entry.id == 'g1');
      expect(ledger.entryCommands.holdsOf(g1), isEmpty);
      expect(ledger.entryCommands.restoreTrashed(g1), isTrue);
      expect(trashed(ledger), isEmpty);
    });
  });

  group('an undo puts back only what nothing stands in the way of', () {
    test('a group with a member on a closed account stays in the trash; the '
        'rest comes back, and the page is told how many stayed', () {
      final ledger = book20();
      final removed = ledger.entryCommands.removeAll(['g1', 'g2', 'a']);
      close(ledger, 'old');
      final ok = ledger.entryCommands.restoreAll(removed);
      expect(ok, isFalse);
      expect(live(ledger), ['buy', 'ref', 'a']);
      expect(trashed(ledger), ['g1', 'g2']);
      expect(ledger.account('old').archived, isTrue);
      expect(
        ledger.problem.value,
        isA<StayedInTrash>().having((p) => p.count, 'count', 2),
      );
      // From the trash, one by one, once agreed.
      final g1 = ledger.trash.all.firstWhere((t) => t.entry.id == 'g1');
      expect(ledger.entryCommands.restoreTrashed(g1, reopen: true), isTrue);
      expect(live(ledger), ['buy', 'ref', 'g1', 'g2', 'a']);
    });

    test('one put back from the trash already: the undo brings back the '
        'rest', () {
      final ledger = book20();
      final removed = ledger.entryCommands.removeAll(['a', 'buy']);
      final a = ledger.trash.all.firstWhere((t) => t.entry.id == 'a');
      expect(ledger.entryCommands.restoreTrashed(a), isTrue);
      expect(ledger.entryCommands.restoreAll(removed), isTrue);
      expect(trashed(ledger), isEmpty);
      expect(live(ledger), containsAll(['a', 'buy', 'ref']));
      expect(ledger.problem.value, isNull);
    });

    test('a purchase stays with its refund', () {
      // The refund is on 舊, closed; the purchase on 銀行, open.
      final ledger = book20(refundOn: 'old');
      final removed = ledger.entryCommands.removeAll(['buy', 'ref', 'a']);
      close(ledger, 'old');
      expect(ledger.entryCommands.restoreAll(removed), isFalse);
      expect(trashed(ledger), ['buy', 'ref']);
      expect(live(ledger), ['g1', 'g2', 'a']);
      expect((ledger.problem.value! as StayedInTrash).count, 2);
    });

    test('a refund whose purchase is not in the book stays; with its '
        'purchase it comes back', () {
      final ledger = book20();
      // The refund first: deleting the purchase takes it along.
      final refund = ledger.entryCommands.removeAll(['ref']);
      ledger.entryCommands.remove('buy');
      expect(ledger.entryCommands.restoreAll(refund), isFalse);
      expect(trashed(ledger), ['buy', 'ref']);
      expect((ledger.problem.value! as StayedInTrash).count, 1);

      final again = book20();
      final both = again.entryCommands.removeAll(['buy', 'ref']);
      expect(again.entryCommands.restoreAll(both), isTrue);
      expect(live(again), ['buy', 'ref', 'g1', 'g2', 'a']);
      expect(again.problem.value, isNull);
    });

    test('nothing in the way: all of it is back, nothing said', () {
      final ledger = book20();
      final removed = ledger.entryCommands.removeAll(['g1', 'g2']);
      expect(ledger.entryCommands.restoreAll(removed), isTrue);
      expect(live(ledger), ['buy', 'ref', 'g1', 'g2', 'a']);
      expect(ledger.problem.value, isNull);
    });

    test('the undo of one entry whose account closed meanwhile is refused '
        'the same way', () {
      final ledger = book20();
      final a = ledger.entryCommands.remove('a')!;
      close(ledger, 'bank');
      final states = <String>[];
      ledger.addListener(() => states.add('changed'));
      ledger.problem.addListener(() => states.add('problem'));
      expect(ledger.entryCommands.restore(a), isFalse);
      expect(trashed(ledger), ['a']);
      expect((ledger.problem.value! as StayedInTrash).count, 1);
      expect(states, ['problem']);
    });
  });
  group('restore holds', () {
    // A purchase of 300 and its refund of 100, both deleted, then the
    // account closed.
    Ledger book({bool closed = true, int refund = 100}) {
      final ledger = Ledger(
        today: DateTime.utc(2026, 10, 1),
        accounts: const [Account('bank', '銀行', AccountKind.bank, 1000)],
        categories: const [],
        entries: [
          Entry(
            id: 'buy',
            date: DateTime.utc(2026, 9, 20),
            type: EntryType.expense,
            amount: 300,
            account: 'bank',
          ),
          Entry(
            id: 'ref',
            date: DateTime.utc(2026, 9, 21),
            type: EntryType.income,
            amount: refund,
            account: 'bank',
            refundOf: 'buy',
          ),
        ],
        holdings: const [],
        budgets: const [],
        recurring: const [],
      );
      ledger.entryCommands.remove('ref');
      ledger.entryCommands.remove('buy');
      if (closed) {
        ledger.accountCommands.updateAccount(
          ledger.account('bank').copyWith(archived: true),
        );
      }
      return ledger;
    }

    Trashed refundOf(Ledger l) =>
        l.trash.all.firstWhere((t) => t.entry.id == 'ref');

    test(
      'every hold is worked out first, the purchase before the accounts',
      () {
        final ledger = book();
        final holds = ledger.entryCommands.holdsOf(refundOf(ledger));
        expect(holds, [isA<OriginalInTrash>(), isA<ClosedAccounts>()]);
        // The purchase's accounts are asked about too (here the same one).
        expect((holds[1] as ClosedAccounts).accounts.map((a) => a.id), [
          'bank',
        ]);
      },
    );

    test('emptying the purchase empties its refund with it', () {
      final ledger = book();
      ledger.entryCommands.discardTrashed(
        ledger.trash.all.where((t) => t.entry.id == 'buy').toList(),
      );
      expect(ledger.trash.all, isEmpty);
    });

    test('a hold left unagreed changes nothing, in either order', () {
      for (final (reopen, withOriginal) in [(true, false), (false, true)]) {
        final ledger = book();
        final ok = ledger.entryCommands.restoreTrashed(
          refundOf(ledger),
          reopen: reopen,
          withOriginal: withOriginal,
        );
        expect(ok, isFalse, reason: 'reopen $reopen, original $withOriginal');
        expect(ledger.account('bank').archived, isTrue);
        expect(ledger.entries.all, isEmpty);
        expect(ledger.trash.all.length, 2);
      }
    });

    test('all agreed: the account is reopened, purchase and refund are back '
        'together (one write)', () {
      final ledger = book();
      final ok = ledger.entryCommands.restoreTrashed(
        refundOf(ledger),
        reopen: true,
        withOriginal: true,
      );
      expect(ok, isTrue);
      expect(ledger.account('bank').archived, isFalse);
      expect([for (final e in ledger.entries.all) e.id], ['buy', 'ref']);
      expect(ledger.trash.all, isEmpty);
      // 1000 - 300 + 100.
      expect(ledger.balanceService.balance('bank'), 800);
    });

    test('the refund cannot come back: nothing changes, the account stays '
        'closed', () {
      // A refund of 400 of a purchase of 300 is refused by the write rules.
      final ledger = book(refund: 400);
      final ok = ledger.entryCommands.restoreTrashed(
        refundOf(ledger),
        reopen: true,
        withOriginal: true,
      );
      expect(ok, isFalse);
      expect(ledger.account('bank').archived, isTrue);
      expect(ledger.entries.all, isEmpty);
      expect(ledger.trash.all.length, 2);
    });

    test(
      'a purchase needs only its account reopened, and brings its refund',
      () {
        final ledger = book();
        final buy = ledger.trash.all.firstWhere((t) => t.entry.id == 'buy');
        expect(ledger.entryCommands.holdsOf(buy), [isA<ClosedAccounts>()]);
        expect(ledger.entryCommands.restoreTrashed(buy, reopen: true), isTrue);
        expect(ledger.account('bank').archived, isFalse);
        expect([for (final e in ledger.entries.all) e.id], ['buy', 'ref']);
      },
    );
  });

  group('restoring a recurring booking', () {
    Recurring rent() => Recurring(
      id: 'r',
      name: '房租',
      amount: 100,
      day: 1,
      account: 'bank',
      category: '房租',
      start: DateTime.utc(2026, 1, 1),
    );

    // Ten months booked, today 15 October.
    Ledger book() {
      final item = rent();
      final ledger = Ledger(
        today: DateTime.utc(2026, 10, 15),
        accounts: const [Account('bank', '銀行', AccountKind.bank, 20000)],
        categories: const [],
        entries: const [],
        holdings: const [],
        budgets: const [],
        recurring: [item],
      );
      ledger.recurringCommands.bookDays(item, [
        for (var m = 1; m <= 10; m++) DateTime.utc(2026, m, 1),
      ]);
      return ledger;
    }

    Entry on(Ledger l, int m) => l.entries.all.firstWhere(
      (e) => e.recurring == 'r' && e.date == DateTime.utc(2026, m, 1),
    );

    test('only the day it settled is brought back, never another month '
        'let go on purpose', () {
      final ledger = book();
      expect(
        ledger.recurringService.pendingDate(ledger.recurring.all.single),
        isNull,
      );
      // June is let go for good.
      ledger.entryCommands.remove(on(ledger, 6).id);
      ledger.entryCommands.discardTrashed(
        ledger.trash.all.where((t) => t.entry.date.month == 6).toList(),
      );
      // March deleted, its day brought back and booked anew.
      final march = ledger.entryCommands.remove(on(ledger, 3).id)!;
      ledger.recurringCommands.unskip(
        ledger.recurring.all.single,
        DateTime.utc(2026, 3, 1),
      );
      ledger.recurringCommands.confirm(
        ledger.recurring.all.single,
        day: DateTime.utc(2026, 3, 1),
      );
      expect(ledger.recurring.all.single.skipped, {DateTime.utc(2026, 6, 1)});
      // The old March entry comes back (a second booking of the day).
      ledger.entryCommands.restoreTrashed(
        ledger.trash.all.firstWhere((t) => t.entry.id == march.id),
      );
      expect(ledger.recurring.all.single.skipped, {DateTime.utc(2026, 6, 1)});
      expect(
        ledger.recurringService.pendingDate(ledger.recurring.all.single),
        isNull,
      );
    });

    test('restoring the booking takes back exactly the day it let go', () {
      final ledger = book();
      final march = ledger.entryCommands.remove(on(ledger, 3).id)!;
      ledger.entryCommands.remove(on(ledger, 6).id);
      expect(ledger.recurring.all.single.skipped, {
        DateTime.utc(2026, 3, 1),
        DateTime.utc(2026, 6, 1),
      });
      ledger.entryCommands.restoreTrashed(
        ledger.trash.all.firstWhere((t) => t.entry.id == march.id),
      );
      expect(ledger.recurring.all.single.skipped, {DateTime.utc(2026, 6, 1)});
    });

    test('an undo takes back the day that deletion let go', () {
      final ledger = book();
      final first = ledger.entryCommands.remove(on(ledger, 3).id)!;
      expect(ledger.recurring.all.single.skipped, {DateTime.utc(2026, 3, 1)});
      expect(ledger.entryCommands.restore(first), isTrue);
      expect(ledger.recurring.all.single.skipped, isEmpty);
    });
  });

  group('the undo of an import, a tag or a merchant', () {
    Ledger plain() => Ledger(
      today: DateTime.utc(2026, 10, 4),
      accounts: const [Account('bank', '銀行', AccountKind.bank, 1000)],
      categories: [Category('飲食', 'food', 0xFF111111)],
      entries: [
        Entry(
          id: 'old',
          date: DateTime.utc(2026, 10, 1),
          type: EntryType.expense,
          amount: 80,
          account: 'bank',
          category: '飲食',
          merchant: '全聯',
          tags: const ['家用'],
        ),
      ],
      holdings: const [],
      budgets: const [Budget('#家用', 900)],
      recurring: [
        Recurring(
          id: 'r',
          name: '採買',
          amount: 500,
          day: 1,
          account: 'bank',
          category: '飲食',
          merchant: '全聯',
        ),
      ],
    );

    Entry imported(String id, {String account = 'bank', String c = '飲食'}) =>
        Entry(
          id: id,
          date: DateTime.utc(2026, 10, 2),
          type: EntryType.expense,
          amount: 40,
          account: account,
          category: c,
        );

    test('takes the import back, not to the trash, with the accounts and '
        'categories it brought', () {
      final l = plain();
      final undo = l.entryCommands.addAll(
        [imported('i1', account: 'wallet', c: '咖啡'), imported('i2')],
        accounts: const [Account('wallet', '錢包', AccountKind.cash, 0)],
        categories: [Category('咖啡', 'food', 0xFF222222)],
      );
      expect(l.entries.length, 3);
      undo();
      expect([for (final e in l.entries.all) e.id], ['old']);
      expect(l.trash.all, isEmpty);
      expect(l.accounts.contains('wallet'), isFalse);
      expect(l.categories.all.any((c) => c.name == '咖啡'), isFalse);
      expect(l.balanceService.balance('bank'), 920);
    });

    test('keeps an account or category the book named since', () {
      final l = plain();
      final undo = l.entryCommands.addAll(
        [imported('i1', account: 'wallet', c: '咖啡')],
        accounts: const [Account('wallet', '錢包', AccountKind.cash, 0)],
        categories: [Category('咖啡', 'food', 0xFF222222)],
      );
      l.entryCommands.add(imported('mine', account: 'wallet', c: '咖啡'));
      undo();
      expect([for (final e in l.entries.all) e.id], ['old', 'mine']);
      expect(l.accounts.contains('wallet'), isTrue);
      expect(l.categories.all.any((c) => c.name == '咖啡'), isTrue);
    });

    test('an import marks a purchase as booked from a '
        'line, and its undo takes the mark back', () {
      final l = plain();
      final old = l.entries.byId('old')!;
      Entry marked(Entry e) => e.withLinks(
        group: e.group,
        recurring: e.recurring,
        mark: EntryMark.readAsSpending,
        dayTrade: e.dayTrade,
      );
      var undo = l.entryCommands.addAll(
        [imported('i1')],
        marking: [marked(old), marked(imported('none'))],
      );
      expect(l.entries.byId('old')!.mark, EntryMark.readAsSpending);
      expect(l.entries.byId('old')!.tags, ['家用']);
      expect(l.entries.length, 2);
      undo();
      expect([for (final e in l.entries.all) e.id], ['old']);
      expect(l.entries.byId('old')!.mark, isNull);
      // A mark alone, nothing added, is still one change taken back.
      undo = l.entryCommands.addAll(const [], marking: [marked(old)]);
      expect(l.entries.byId('old')!.mark, EntryMark.readAsSpending);
      undo();
      expect(l.entries.byId('old')!.mark, isNull);
      // Edited since, it is left as edited.
      undo = l.entryCommands.addAll(const [], marking: [marked(old)]);
      l.entryCommands.replace(
        l.entries.byId('old')!.withLabels(merchant: '小七'),
      );
      undo();
      expect(l.entries.byId('old')!.merchant, '小七');
      expect(l.entries.byId('old')!.mark, EntryMark.readAsSpending);
      // And the person is told.
      expect(
        l.problem.value,
        isA<StayedInBook>()
            .having((p) => p.count, 'count', 0)
            .having((p) => p.marks, 'marks', 1),
      );
    });

    test('only the mark is put on the entry as it is '
        'now; one marked is left; an undo whose entries stay unmarks', () {
      final l = plain();
      Entry marked(Entry e) => e.withLinks(
        group: e.group,
        recurring: e.recurring,
        mark: EntryMark.readAsSpending,
        dayTrade: e.dayTrade,
      );
      // Read before the purchase changed: the change is kept.
      final read = l.entries.byId('old')!;
      l.entryCommands.replace(read.withLabels(merchant: '小七'));
      var undo = l.entryCommands.addAll(
        [imported('i1')],
        marking: [marked(read)],
      );
      expect(l.entries.byId('old')!.merchant, '小七');
      expect(l.entries.byId('old')!.mark, EntryMark.readAsSpending);
      // Every entry added edited since: they stay, the mark still goes.
      l.entryCommands.replace(l.entries.byId('i1')!.withLabels(merchant: '全家'));
      undo();
      expect(l.entries.byId('i1'), isNotNull);
      expect(l.entries.byId('old')!.mark, isNull);
      expect(
        l.problem.value,
        isA<StayedInBook>()
            .having((p) => p.count, 'count', 1)
            .having((p) => p.marks, 'marks', 0),
      );
      // One with a mark of its own keeps it, and its undo leaves it; it
      // is not told as marked.
      final invoice = l.entries.byId('old')!.withLinks(mark: EntryMark.invoice);
      l.entryCommands.replace(invoice);
      var told = -1;
      undo = l.entryCommands.addAll(
        const [],
        marking: [marked(invoice)],
        marked: (count) => told = count,
      );
      expect(told, 0);
      expect(l.entries.byId('old')!.mark, EntryMark.invoice);
      undo();
      expect(l.entries.byId('old')!.mark, EntryMark.invoice);
    });

    test('a tag renamed or merged keeps its place, and '
        'the cover with it', () {
      final l = plain();
      final old = l.entries.byId('old')!;
      l.entryCommands.replace(old.withLabels(tags: const ['旅行', '家用']));
      expect(l.nameService.latestTag, '旅行');
      l.entryCommands.renameTag('旅行', '日本');
      expect(l.entries.byId('old')!.tags, ['日本', '家用']);
      expect(l.nameService.latestTag, '日本');
      // Merged into one already there: once, where first.
      l.entryCommands.renameTag('家用', '日本');
      expect(l.entries.byId('old')!.tags, ['日本']);
      l.entryCommands.replace(
        l.entries.byId('old')!.withLabels(tags: const ['家用', '日本']),
      );
      l.entryCommands.renameTag('日本', '家用');
      expect(l.entries.byId('old')!.tags, ['家用']);
      // Taken off: the others keep their order.
      l.entryCommands.replace(
        l.entries.byId('old')!.withLabels(tags: const ['a', 'b', 'c']),
      );
      l.entryCommands.renameTag('b', '');
      expect(l.entries.byId('old')!.tags, ['a', 'c']);
    });

    test('a purchase marked, then deleted, is unmarked in '
        'the trash by the undo, or the person is told', () {
      final l = plain();
      Entry marked(Entry e) => e.withLinks(
        group: e.group,
        recurring: e.recurring,
        mark: EntryMark.readAsSpending,
        dayTrade: e.dayTrade,
      );
      var undo = l.entryCommands.addAll(
        [imported('i1')],
        marking: [marked(l.entries.byId('old')!)],
      );
      final gone = l.entryCommands.remove('old')!;
      undo();
      expect(l.problem.value, isNull);
      l.entryCommands.restore(l.trash.all.single.entry);
      expect(l.entries.byId('old')!.mark, isNull);
      expect(gone.mark, EntryMark.readAsSpending);
      // Changed, then deleted: it stays marked in the trash, and is told.
      undo = l.entryCommands.addAll(
        [imported('i2')],
        marking: [marked(l.entries.byId('old')!)],
      );
      l.entryCommands.replace(
        l.entries.byId('old')!.withLabels(merchant: '小七'),
      );
      l.entryCommands.remove('old');
      undo();
      expect(
        l.problem.value,
        isA<StayedInBook>().having((p) => p.marks, 'marks', 1),
      );
      expect(l.trash.all.single.entry.mark, EntryMark.readAsSpending);
    });

    test('an import of nothing gives an undo of nothing', () {
      final l = plain();
      l.entryCommands.addAll(const [])();
      expect(l.entries.length, 1);
    });

    test('takeBack takes only what the book holds; none is false', () {
      final l = plain();
      final old = l.entries.byId('old')!;
      expect(l.entryCommands.takeBack([imported('none')]), isFalse);
      expect(l.entryCommands.takeBack([old, imported('none')]), isTrue);
      expect(l.entries.length, 0);
      expect(l.trash.all, isEmpty);
      expect(l.problem.value, isNull);
    });

    test('an import undo leaves an entry edited since, and says so', () {
      final l = plain();
      final undo = l.entryCommands.addAll([imported('i1'), imported('i2')]);
      final i2 = l.entries.byId('i2')!;
      l.entryCommands.replace(i2.withLabels(merchant: '小七'));
      undo();
      expect([for (final e in l.entries.all) e.id], ['old', 'i2']);
      expect(l.entries.byId('i2')!.merchant, '小七');
      expect(l.trash.all, isEmpty);
      expect(
        l.problem.value,
        isA<StayedInBook>().having((p) => p.count, 'count', 1),
      );
    });

    test('an import undo leaves an entry a later refund names', () {
      final l = plain();
      final undo = l.entryCommands.addAll(
        [imported('i1', account: 'imp'), imported('i2')],
        accounts: const [Account('imp', '匯入', AccountKind.bank, 0)],
      );
      l.entryCommands.add(
        Entry(
          id: 'r1',
          date: DateTime.utc(2026, 10, 3),
          type: EntryType.income,
          amount: 10,
          account: 'imp',
          category: '飲食',
          refundOf: 'i1',
        ),
      );
      undo();
      expect([for (final e in l.entries.all) e.id], ['old', 'i1', 'r1']);
      expect(l.accounts.contains('imp'), isTrue);
      expect(l.integrityService.problems(), isEmpty);
      expect((l.problem.value! as StayedInBook).count, 1);
    });

    test('one entry put back is the trash\'s copy, under its category and '
        'tags as they are now', () {
      final l = plain();
      final gone = l.entryCommands.remove('old')!;
      l.categoryCommands.updateCategory(
        '飲食',
        l.category('飲食').copyWith(name: '吃飯'),
      );
      l.entryCommands.renameTag('家用', '日用');
      expect(l.entryCommands.restore(gone), isTrue);
      final back = l.entries.byId('old')!;
      expect(back.category, '吃飯');
      expect(back.tags, ['日用']);
      expect(l.trash.all, isEmpty);
      expect(l.entryCommands.restore(gone), isFalse, reason: 'it is back');
    });

    group('an import undo leaves a category it brought', () {
      (Ledger, void Function()) brought([List<Category> more = const []]) {
        final l = plain();
        final undo = l.entryCommands.addAll(
          [imported('i1', c: '咖啡'), imported('i2')],
          categories: [Category('咖啡', 'food', 0xFF222222), ...more],
        );
        return (l, undo);
      }

      List<String> names(Ledger l) => [
        for (final c in l.categories.all) c.name,
      ];

      test('a budget was set for since', () {
        final (l, undo) = brought();
        l.budgetCommands.setBudget('咖啡', 600);
        undo();
        expect(l.entries.byId('i1'), isNull);
        expect(names(l), ['飲食', '咖啡']);
        expect(l.budgets.forCategory('咖啡').limit, 600);
      });

      test('another category was put under since', () {
        final (l, undo) = brought();
        l.categoryCommands.updateCategory(
          '飲食',
          l.category('飲食').copyWith(parent: '咖啡'),
        );
        undo();
        expect(names(l), ['飲食', '咖啡']);
        expect(l.category('飲食').parent, '咖啡');
      });

      test('the interest of a repayment went under since', () {
        final (l, undo) = brought();
        l.accountCommands.addAccount(
          const Account('loan', '貸款', AccountKind.loan, -90000),
        );
        l.entryCommands.add(
          Entry(
            id: 'pay',
            date: DateTime.utc(2026, 10, 3),
            type: EntryType.transfer,
            amount: 500,
            account: 'bank',
            to: 'loan',
            category: transferCategory,
            fee: 20,
            feeAs: '咖啡',
          ),
        );
        undo();
        expect(names(l), ['飲食', '咖啡']);
        expect(l.entries.byId('pay')!.spendingParts, [('咖啡', 20)]);
      });

      test('given another name since, and not one made with its old name', () {
        final (l, undo) = brought();
        l.categoryCommands
          ..updateCategory('咖啡', l.category('咖啡').copyWith(name: '飲料'))
          ..addCategory(Category('咖啡', 'food', 0xFF333333));
        undo();
        expect(names(l), ['飲食', '飲料', '咖啡']);
      });

      test('but takes one and the one under it when both are unused', () {
        final (l, undo) = brought([
          Category('手沖', 'food', 0xFF333333, parent: '咖啡'),
        ]);
        undo();
        expect(names(l), ['飲食']);
      });
    });

    test('an import of a purchase and its refund goes back whole', () {
      final l = plain();
      final undo = l.entryCommands.addAll([
        imported('i1'),
        Entry(
          id: 'r1',
          date: DateTime.utc(2026, 10, 3),
          type: EntryType.income,
          amount: 10,
          account: 'bank',
          category: '飲食',
          refundOf: 'i1',
        ),
      ]);
      undo();
      expect([for (final e in l.entries.all) e.id], ['old']);
      expect(l.problem.value, isNull);
    });

    test('an import undo with every entry edited takes nothing', () {
      final l = plain();
      final undo = l.entryCommands.addAll([imported('i1')]);
      l.entryCommands.replace(l.entries.byId('i1')!.withLabels(merchant: '小七'));
      undo();
      expect([for (final e in l.entries.all) e.id], ['old', 'i1']);
      expect((l.problem.value! as StayedInBook).count, 1);
    });

    test('a tag deleted comes back on its entries, with its budget', () {
      final l = plain();
      final undo = l.entryCommands.renameTag('家用', '');
      expect(l.entries.byId('old')!.tags, isEmpty);
      expect(l.budgets.all, isEmpty);
      undo();
      expect(l.entries.byId('old')!.tags, ['家用']);
      expect(
        [for (final b in l.budgets.all) (b.category, b.limit)],
        [('#家用', 900)],
      );
    });

    test('a tag renamed goes back to its name, its budget too', () {
      final l = plain();
      final undo = l.entryCommands.renameTag('家用', '日用');
      expect(l.budgets.all.single.category, '#日用');
      undo();
      expect(l.entries.byId('old')!.tags, ['家用']);
      expect(l.budgets.all.single.category, '#家用');
    });

    test('a tag rename undo leaves a budget set since on either name', () {
      final l = plain();
      final undo = l.entryCommands.renameTag('家用', '日用');
      l.budgetCommands.setBudget('#日用', 777);
      undo();
      expect(l.entries.byId('old')!.tags, ['家用']);
      // #日用 was set since: kept at 777; #家用 is as the rename left it
      // (none), so its 900 comes back, in its place.
      expect(
        [for (final b in l.budgets.all) (b.category, b.limit)],
        [('#家用', 900), ('#日用', 777)],
      );
    });

    test('a merchant merged comes back on its entries and recurring items, '
        'one changed since left as it is', () {
      final l = plain();
      final undo = l.entryCommands.renameMerchant('全聯', '家樂福');
      expect(l.recurring.all.single.merchant, '家樂福');
      l.entryCommands.replace(
        l.entries.byId('old')!.withLabels(merchant: '美廉社'),
      );
      undo();
      expect(l.entries.byId('old')!.merchant, '美廉社');
      expect(l.recurring.all.single.merchant, '全聯');
    });
  });

  // A card purchase of 100 split 飲食 60 / 交通 40, and a
  // refund of 80 split 48 / 32, with its own receipt photo.
  group('a purchase changed carries its refunds', () {
    Ledger refunded({String paid = 'card', bool split = true}) {
      final l = Ledger(
        today: DateTime.utc(2026, 10, 4),
        accounts: const [
          Account('bank', '銀行', AccountKind.bank, 100000),
          Account('bank2', '銀行二', AccountKind.bank, 100000),
          Account('usd', '美金', AccountKind.bank, 0, currency: 'USD'),
          Account('card', '卡', AccountKind.card, 0, closingDay: 5, dueDay: 20),
        ],
        categories: [
          Category('飲食', 'food', 0xFF5C9A83),
          Category('交通', 'home', 0xFF5B8DB0),
        ],
        entries: [
          Entry(
            id: 'p',
            date: DateTime.utc(2026, 10, 4),
            type: EntryType.expense,
            amount: 100,
            account: paid,
            category: '飲食',
            parts: split ? const [('飲食', 60), ('交通', 40)] : const [],
            tags: const ['a'],
          ),
          Entry(
            id: 'r',
            date: DateTime.utc(2026, 10, 4),
            type: EntryType.income,
            amount: 80,
            account: paid,
            category: '飲食',
            parts: split ? const [('飲食', 48), ('交通', 32)] : const [],
            tags: const ['a'],
            refundOf: 'p',
          ),
        ],
        holdings: const [],
        budgets: const [],
        recurring: const [],
        receipts: const {'r': 'r.jpg'},
      );
      return l;
    }

    Map<String, int> october(Ledger l) => l.reportService.spendingBetween(
      DateTime.utc(2026, 10, 1),
      DateTime.utc(2026, 10, 31),
    );

    String? refusal(void Function() save) {
      try {
        save();
        return null;
      } on RecordRefused catch (refused) {
        return refused.issues.single.runtimeType.toString();
      }
    }

    test('an amount below what was refunded is refused, nothing changed', () {
      final l = refunded(split: false);
      final p = l.entries.byId('p')!;
      final changed = Entry(
        id: 'p',
        date: p.date,
        type: p.type,
        amount: 50,
        account: p.account,
        category: p.category,
      );
      expect(
        refusal(() => l.entryCommands.save([changed], replacing: ['p'])),
        'RefundedBeyondAmount',
      );
      expect(l.entries.byId('p')!.amount, 100);
    });

    test('a split part below what was refunded under it is refused', () {
      final l = refunded();
      final p = l.entries.byId('p')!;
      final changed = Entry(
        id: 'p',
        date: p.date,
        type: p.type,
        amount: 100,
        account: p.account,
        category: '飲食',
        parts: const [('飲食', 20), ('交通', 80)],
      );
      expect(
        refusal(() => l.entryCommands.replace(changed)),
        'RefundedBeyondPart',
      );
    });

    test('the category goes with the refund: no category below nothing', () {
      final l = refunded(split: false);
      l.entryCommands.replace(l.entries.byId('p')!.withCategory('交通'));
      expect(l.entries.byId('r')!.category, '交通');
      // 100 spent less 80 given back, all under 交通.
      expect(october(l), {'交通': 20});
      // The refund keeps its own photo.
      expect(l.receipts.of('r'), 'r.jpg');
    });

    test('tags go with the refund', () {
      final l = refunded();
      l.entryCommands.replace(
        l.entries.byId('p')!.withLabels(tags: const ['b', 'c']),
      );
      expect(l.entries.byId('r')!.tags, ['b', 'c']);
    });

    test('a card purchase moved to a bank takes its refund along', () {
      final l = refunded();
      l.entryCommands.replace(l.entries.byId('p')!.withAccount('bank2'));
      expect(l.entries.byId('r')!.account, 'bank2');
      // The card holds neither now; 銀行二 paid 100 and got 80 back.
      expect(l.balanceService.balance('card'), 0);
      expect(l.balanceService.balance('bank2'), 100000 - 100 + 80);
    });

    test('a purchase with refunds is not moved to an account of another '
        'currency', () {
      final l = refunded(paid: 'bank', split: false);
      final p = l.entries.byId('p')!;
      final r = l.entries.byId('r')!;
      expect(
        () => l.entryCommands.replace(
          Entry(
            id: 'p',
            date: p.date,
            type: p.type,
            amount: 100,
            account: 'usd',
            category: p.category,
            home: 3200,
          ),
        ),
        throwsA(
          isA<RecordRefused>().having((e) => e.issues, 'issues', [
            isA<RefundedOtherCurrency>(),
          ]),
        ),
      );
      // Nothing changed: the refund still gives back NT\$80 to 銀行.
      expect(l.entries.byId('p'), same(p));
      expect(l.entries.byId('r'), same(r));
    });

    test('a purchase with refunds is not dated after them', () {
      final l = refunded(paid: 'bank', split: false);
      final p = l.entries.byId('p')!;
      final r = l.entries.byId('r')!;
      expect(
        () => l.entryCommands.replace(
          Entry(
            id: 'p',
            date: r.date.add(const Duration(days: 2)),
            type: p.type,
            amount: p.amount,
            account: p.account,
            category: p.category,
            tags: p.tags,
          ),
        ),
        throwsA(
          isA<RecordRefused>().having((e) => e.issues, 'issues', [
            isA<RefundedBeforeSpending>(),
          ]),
        ),
      );
      expect(l.entries.byId('p'), same(p));
    });

    test('改分類 carries the category to the refunds', () {
      final l = refunded(split: false);
      final done = l.entryCommands.recategorize([l.entries.byId('p')!], '交通');
      expect(done.changed, 1);
      expect(l.entries.byId('r')!.category, '交通');
      expect(october(l), {'交通': 20});
      done.undo();
      expect(l.entries.byId('r')!.category, '飲食');
      expect(october(l), {'飲食': 20});
    });

    test('移到帳戶 moves refunded spending and its refund', () {
      final l = refunded(paid: 'bank', split: false);
      final done = l.entryCommands.moveToAccount([
        l.entries.byId('p')!,
      ], 'bank2');
      expect(done.changed, 1);
      expect(l.entries.byId('r')!.account, 'bank2');
      expect(l.balanceService.balance('bank'), 100000);
      done.undo();
      expect(l.entries.byId('r')!.account, 'bank');
      expect(l.balanceService.balance('bank'), 99980);
      expect(l.balanceService.balance('bank2'), 100000);
    });

    group('復原 of a change to those picked', () {
      test('leaves one changed again since, and its refund with it', () {
        final l = refunded(paid: 'bank', split: false);
        final p = l.entries.byId('p')!;
        final done = l.entryCommands.recategorize([p], '交通');
        final noted = l.entries.byId('p')!.withLabels(merchant: '改過');
        l.entryCommands.replace(noted);
        done.undo();
        expect(l.entries.byId('p')!.merchant, '改過');
        expect(l.entries.byId('p')!.category, '交通');
        expect(l.entries.byId('r')!.category, '交通');
      });

      test('takes a refund written since along with its spending', () {
        final l = refunded(paid: 'bank', split: false);
        l.entryCommands.remove('r');
        final done = l.entryCommands.recategorize([l.entries.byId('p')!], '交通');
        l.entryCommands.add(
          Entry(
            id: 'r2',
            date: DateTime.utc(2026, 10, 4),
            type: EntryType.income,
            amount: 30,
            account: 'bank',
            category: '交通',
            tags: const ['a'],
            refundOf: 'p',
          ),
        );
        done.undo();
        expect(l.entries.byId('r2')!.category, '飲食');
        expect(october(l), {'飲食': 70});
      });

      test('goes by what the category is called by then', () {
        final l = refunded(paid: 'bank', split: false);
        final done = l.entryCommands.recategorize([l.entries.byId('p')!], '交通');
        l.categoryCommands.updateCategory(
          '飲食',
          l.categories.byName('飲食').copyWith(name: '吃的'),
        );
        done.undo();
        expect(l.entries.byId('p')!.category, '吃的');
        expect(l.entries.byId('r')!.category, '吃的');
      });

      test('puts nothing on an account gone since', () {
        final l = refunded(paid: 'bank', split: false);
        final done = l.entryCommands.moveToAccount([
          l.entries.byId('p')!,
        ], 'bank2');
        l.accountCommands.removeAccount('bank');
        expect(l.accounts.byId('bank'), isNull);
        done.undo();
        expect(l.entries.byId('p')!.account, 'bank2');
        expect(l.entries.byId('r')!.account, 'bank2');
      });

      test('is kept as one change, and nothing is when none was made', () {
        final l = refunded(paid: 'bank', split: false);
        var told = 0;
        l.watch(const {Topic.entries}).addListener(() => told++);
        final none = l.entryCommands.recategorize([l.entries.byId('p')!], '飲食');
        expect(none.changed, 0);
        none.undo();
        expect(told, 0);
        final done = l.entryCommands.recategorize([l.entries.byId('p')!], '交通');
        expect(told, 1);
        done.undo();
        expect(told, 2);
        // Meant to run once; again, it finds nothing as the change left it.
        done.undo();
        expect(told, 2);
      });
    });

    test('an account none of the picked can go to is not offered', () {
      final l = refunded(paid: 'bank', split: false);
      final picked = [l.entries.byId('p')!];
      expect(l.entryCommands.movesToAccount(picked, 'bank2'), isTrue);
      // Where it is already.
      expect(l.entryCommands.movesToAccount(picked, 'bank'), isFalse);
      expect(l.entryCommands.movesToAccount(const [], 'bank2'), isFalse);
      for (final a in l.accounts.open) {
        final before = l.entries.byId('p')!.account;
        final offered = l.entryCommands.movesToAccount([
          l.entries.byId('p')!,
        ], a.id);
        final moved = l.entryCommands.moveToAccount([
          l.entries.byId('p')!,
        ], a.id);
        expect(moved.changed > 0, offered, reason: '$before to ${a.id}');
      }
    });
  });

  // Book20's purchase of 300 on 銀行 and its refund of 100.
  group('a purchase goes to the trash with its refunds', () {
    test('deleted: the refund goes too, no spending below nothing', () {
      final ledger = book20();
      final removed = ledger.entryCommands.removeAll(['buy']);
      expect([for (final e in removed) e.id]..sort(), ['buy', 'ref']);
      expect(trashed(ledger), ['buy', 'ref']);
      // 1000 less g1 and a (5 and 7): the purchase and refund both gone.
      expect(ledger.balanceService.balance('bank'), 988);
      // Undone: both back.
      expect(ledger.entryCommands.restoreAll(removed), isTrue);
      expect(live(ledger), ['buy', 'ref', 'g1', 'g2', 'a']);
    });

    test('remove takes the refund too, and restore brings it back', () {
      final ledger = book20();
      final buy = ledger.entryCommands.remove('buy')!;
      expect(trashed(ledger), ['buy', 'ref']);
      expect(ledger.entryCommands.restore(buy), isTrue);
      expect(trashed(ledger), isEmpty);
    });

    test('the purchase put back from the trash brings its refund', () {
      final ledger = book20();
      ledger.entryCommands.removeAll(['buy']);
      final buy = ledger.trash.all.firstWhere((t) => t.entry.id == 'buy');
      expect(ledger.entryCommands.holdsOf(buy), isEmpty);
      expect(ledger.entryCommands.restoreTrashed(buy), isTrue);
      expect(live(ledger), ['buy', 'ref', 'g1', 'g2', 'a']);
      expect(trashed(ledger), isEmpty);
    });

    // Left in the trash, it could never be put back.
    test('a refund goes for good with its purchase', () {
      final ledger = book20();
      ledger.entryCommands.removeAll(['buy']);
      final emptied = ledger.entryCommands.discardTrashed(
        ledger.trash.all.where((t) => t.entry.id == 'buy').toList(),
      );
      expect(emptied, 2);
      expect(trashed(ledger), isEmpty);
      expect(ledger.entries.byId('ref'), isNull);
    });
  });

  // Seed 57041: spend 2,468, refund 1,974, the purchase
  // edited to 1,579, the refund deleted and its delete undone.
  group('an undo puts back what its delete took away', () {
    Ledger twoSpent() => Ledger(
      today: DateTime.utc(2026, 12, 1),
      accounts: const [Account('bank', '銀行', AccountKind.bank, 10000)],
      categories: [Category('飲食', 'food', 0xFF5C9A83)],
      holdings: const [],
      budgets: const [],
      recurring: const [],
      entries: [
        for (final (id, amount) in [('a', 100), ('b', 200)])
          Entry(
            id: id,
            date: DateTime.utc(2026, 11, 30),
            type: EntryType.expense,
            amount: amount,
            account: 'bank',
            category: '飲食',
          ),
      ],
    );

    test('a later single delete undoes only itself, not an old unit', () {
      final l = twoSpent();
      l.entryCommands.removeAll(['a', 'b']);
      final ta = l.trash.all.firstWhere((t) => t.entry.id == 'a');
      expect(l.entryCommands.restoreTrashed(ta), isTrue);
      final gone = l.entryCommands.remove('a')!;
      expect(l.entryCommands.restore(gone), isTrue);
      expect(l.entries.byId('a'), isNotNull);
      expect(l.entries.byId('b'), isNull, reason: 'b was left deleted');
      expect(l.balanceService.balance('bank'), 10000 - 100);
    });

    test('a unit whose member went for good brings back only the one', () {
      final l = twoSpent();
      final gone = l.entryCommands.removeAll(['a', 'b']);
      l.entryCommands.discardTrashed(
        l.trash.all.where((t) => t.entry.id == 'b'),
      );
      expect(
        l.entryCommands.restore(gone.firstWhere((e) => e.id == 'a')),
        isTrue,
      );
      expect(l.entries.byId('a'), isNotNull);
      expect(l.entries.byId('b'), isNull);
    });

    Ledger spent() {
      final l = book20(refund: 1974);
      l.entryCommands.replace(
        l.entries.byId('buy')!.inGroup(null, amount: 2468),
      );
      return l;
    }

    test('the purchase is not edited below its refund, so the refund\'s '
        'undo is never refused', () {
      final l = spent();
      expect(
        () => l.entryCommands.replace(
          l.entries.byId('buy')!.inGroup(null, amount: 1579),
        ),
        throwsA(isA<RecordRefused>()),
      );
      final gone = l.entryCommands.remove('ref')!;
      expect(l.entryCommands.restore(gone), isTrue);
      expect(live(l), ['buy', 'ref', 'g1', 'g2', 'a']);
    });

    test('a purchase deleted after its refund comes back alone; the refund '
        'deleted before stays in the trash', () {
      final l = spent();
      l.entryCommands.remove('ref');
      final buy = l.entryCommands.remove('buy')!;
      expect(l.entryCommands.restore(buy), isTrue);
      expect(trashed(l), ['ref']);
    });

    test('a purchase deleted with its refund comes back with it, as one', () {
      final l = spent();
      final buy = l.entryCommands.remove('buy')!;
      expect(trashed(l), ['buy', 'ref']);
      expect(l.entryCommands.restore(buy), isTrue);
      expect(trashed(l), isEmpty);
    });
  });
}
