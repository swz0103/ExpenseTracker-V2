import 'dart:math';

import 'package:expense_tracker/src/core/ledger/journal/parity.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/journal_keeper.dart';
import 'package:expense_tracker/src/core/ledger/persistence/write_batch.dart';
import 'package:expense_tracker/src/core/ledger/persistence/write_scope.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kernel/kernel.dart';

import '../../../baseline/baseline_ledger.dart';
import '../../../core/ledger/journal/posted_book.dart';

/// Review 126: the check after a save, scoped to what it touched
/// ([scopeOfWrite], PRF-01), against the whole check. A save is made
/// (an entry moved to another day, amount or account, or taken away),
/// then the journal gets that record wrong (its lines dated earlier, its
/// amounts doubled, its postings lost, or those of one taken away left
/// behind). Whatever the whole check finds, the scoped one must. Fixed
/// seeds, so a narrower scope shows here as a seed that fails.
void main() {
  final today = day(2026, 10, 4);
  const names = ['bank', 'cash', 'card'];

  Ledger bookOf(Random r) {
    DateTime d() => today.subtract(Duration(days: r.nextInt(150) - 20));
    final entries = <Entry>[];
    for (var i = 0; i < 60; i++) {
      final k = r.nextInt(10);
      final account = names[r.nextInt(3)];
      final category = r.nextBool() ? '飲食' : '居家';
      if (k < 5) {
        entries.add(
          entryOf(
            'x$i',
            d(),
            EntryType.expense,
            100 + r.nextInt(900),
            account,
            category: category,
          ),
        );
      } else if (k < 6) {
        entries.add(
          entryOf(
            'x$i',
            d(),
            EntryType.expense,
            3000 + r.nextInt(9000),
            'card',
            category: '居家',
            installments: 3,
          ),
        );
      } else if (k < 7) {
        entries.add(
          entryOf('x$i', d(), EntryType.income, 5000, 'bank', category: '薪水'),
        );
      } else if (k < 8) {
        entries.add(
          entryOf('x$i', d(), EntryType.transfer, 2000, 'bank', to: 'card'),
        );
      } else {
        final purchases = [
          for (final e in entries)
            if (e.account == 'card' && e.type == EntryType.expense) e,
        ];
        if (purchases.isEmpty) continue;
        final p = purchases[r.nextInt(purchases.length)];
        entries.add(
          entryOf(
            'x$i',
            p.date.add(Duration(days: r.nextInt(30))),
            EntryType.income,
            300,
            'card',
            category: p.category,
            refundOf: p.id,
          ),
        );
      }
    }
    return ledgerOf(
      today: today,
      accounts: [
        const Account('bank', '銀行', AccountKind.bank, 100000),
        const Account('cash', '現金', AccountKind.cash, 5000),
        Account('card', '信用卡', AccountKind.card, 0, closingDay: 20, dueDay: 5),
      ],
      categories: [
        Category('飲食', 'food', 0xFF000000, id: 'c-food'),
        Category('居家', 'home', 0xFF000000, id: 'c-home'),
        Category('薪水', 'salary', 0xFF000000, id: 'c-pay', income: true),
      ],
      entries: entries,
    );
  }

  List<Posting> wrongOf(List<Posting> ps, int how, Random r) => [
    for (final p in ps)
      if (how < 2)
        Posting(
          intent: p.intent,
          line: p.line,
          account: p.account,
          amount: how == 1 ? p.amount * 2 : p.amount,
          currency: p.currency,
          date: how == 0
              ? Day.of(p.date.date.addDays(-1 - r.nextInt(60)))
              : p.date,
          seq: p.seq,
          quantity: p.quantity,
          sub: p.sub,
        ),
  ];

  for (var seed = 0; seed < 40; seed++) {
    test(
      'seed $seed: the scoped check finds what the whole one does',
      () async {
        final r = Random(seed);
        DateTime d() => today.subtract(Duration(days: r.nextInt(150) - 20));
        final ledger = bookOf(r);
        var revision = 0;
        final store = MemoryPostingStore();
        final keeper = JournalKeeper(
          store: store,
          revision: () => revision,
          entrySeqs: () => {
            for (final (i, e) in ledger.entries.all.indexed) e.id: i + 1,
          },
          recordOf: (id) => switch (ledger.entries.byId(id)) {
            final e? => (entry: e, seq: ledger.entries.orderOf(id) + 1),
            null => null,
          },
          isOpen: () => true,
          compares: false,
        );
        keeper.open(ledger);
        await keeper.settled;
        Future<Parity> check(ParityScope scope) => checkParity(
          today: figuresOf(ledger),
          reader: keeper.reader,
          scope: scope,
        );
        expect(await check(everything), isA<InParity>());

        for (var step = 0; step < 6; step++) {
          final all = ledger.entries.all.toList();
          final e = all[r.nextInt(all.length)];
          final id = IntentId(e.id);
          final touched = {
            id,
            for (final x in ledger.entries.refundsOf(e.id)) IntentId(x.id),
            if (e.refundOf case final of?)
              for (final x in ledger.entries.refundsOf(of)) IntentId(x.id),
          };
          final before = [
            for (final i in touched) ...store.postingsOfIntent(i),
          ];
          final was = store.intent(id)!;
          final dropping =
              r.nextInt(4) == 0 && ledger.entries.refundsOf(e.id).isEmpty;
          final moved = Entry(
            id: e.id,
            date: r.nextBool() ? e.date : d(),
            type: e.type,
            amount: r.nextBool() ? e.amount : e.amount + 7,
            account:
                e.to == null &&
                    e.refundOf == null &&
                    ledger.entries.refundsOf(e.id).isEmpty &&
                    e.installments < 2 &&
                    r.nextBool()
                ? names[r.nextInt(2)]
                : e.account,
            category: e.category,
            to: e.to,
            installments: e.installments,
            refundOf: e.refundOf,
          );
          try {
            dropping
                ? ledger.entryCommands.remove(e.id)
                : ledger.entryCommands.replace(moved);
          } on Object {
            continue; // refused as the app would
          }
          revision++;
          final batch = dropping
              ? WriteBatch(dropped: [(Collection.entry, e.id)])
              : WriteBatch(entries: [moved]);
          keeper.kept(batch);
          await keeper.settled;
          // The journal gets it wrong: dated earlier, doubled, lost, or (one
          // taken away) left behind as it was.
          final ps = store.postingsOfIntent(id);
          final row = dropping ? was : store.intent(id)!;
          final how = dropping ? 3 : r.nextInt(3);
          final wrong = how == 3
              ? before.where((p) => p.intent == id).toList()
              : wrongOf(ps, how, r);
          store.transaction(() => store.put(row, wrong));
          final scope = scopeOfWrite(
            batch,
            postings: [
              ...before,
              ...wrong,
              for (final i in touched)
                if (i != id) ...store.postingsOfIntent(i),
            ],
            unknownGone: false,
            accounts: ledger.accounts.all,
          );
          final whole = await check(everything);
          final scoped = await check(scope);
          expect(whole, isA<OutOfParity>(), reason: 'step $step how $how');
          expect(
            scoped,
            isA<OutOfParity>(),
            reason:
                'step $step how $how ${e.id}: scope $scope missed '
                '${(whole as OutOfParity).differences.take(4).toList()}',
          );
          // Put right for the next step.
          if (dropping) {
            store.transaction(() => store.remove(id));
          } else {
            store.transaction(() => store.put(row, ps));
          }
          expect(await check(everything), isA<InParity>());
        }
      },
    );
  }

  for (var seed = 0; seed < 10; seed++) {
    test(
      'prepareRunning seed $seed: a running balance built in slices is '
      'the one built cold, a change made while it is built included',
      () async {
        final r = Random(1000 + seed);
        DateTime d() => today.subtract(Duration(days: r.nextInt(300) - 30));
        Ledger make() => bookOf(Random(seed));
        final sliced = make();
        final cold = make();
        var n = 0;
        final change = r.nextInt(3); // none, the card or the bank mid-way
        await sliced.balanceService.prepareRunning(names, () async {
          if (++n == 3 && change > 0) {
            final e = entryOf(
              'late',
              d(),
              EntryType.expense,
              777,
              change == 1 ? 'card' : 'bank',
              category: '飲食',
            );
            sliced.entryCommands.add(e);
            cold.entryCommands.add(e);
          }
        });
        for (var i = 0; i < 60; i++) {
          final on = d();
          for (final account in names) {
            expect(
              sliced.balanceService.balanceThrough(account, on),
              cold.balanceService.balanceThrough(account, on),
              reason: '$account $on change $change',
            );
          }
        }
      },
    );
  }
}
