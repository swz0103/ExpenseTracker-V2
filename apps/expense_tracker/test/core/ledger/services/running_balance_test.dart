import 'dart:math';

import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/services/running_balance.dart';
import 'package:flutter_test/flutter_test.dart';

/// The running balances `BalanceService` keeps are brought up to date
/// with each change of an account's entries ([RunningBalance], review 93,
/// R93-1), not built again. Over random runs, every balance, flow, week's
/// change and net worth the book reads is the same as a book built afresh
/// from the same entries (review 102, R102-4, from its probe):
/// - entries added, edited, deleted, restored, added together and undone;
///   purchases in instalments and their refunds, transfers, a foreign
///   account, loan repayments with and without a period and interest
///   apart, card payments, entries dated back far or ahead;
/// - a batch import of more than the repository follows one by one;
/// - a quiet stretch of more than 128 changes of one account between
///   reads, past what its change log keeps;
/// - an opening corrected, a card's closing day changed, the day moving
///   on, the book reloaded;
/// - read about one step in three, so changes pile up between reads.
void main() {
  const accounts0 = [
    Account('cash', '現金', AccountKind.cash, 5000),
    Account('bank', '銀行', AccountKind.bank, 20000),
    Account('usd', '美元', AccountKind.bank, 300, currency: 'USD'),
    Account('c1', '卡1', AccountKind.card, 0, closingDay: 10, dueDay: 25),
    Account('c2', '卡2', AccountKind.card, 0, closingDay: 28, dueDay: 12),
    Account('loan', '貸', AccountKind.loan, -300000),
  ];
  final ids = [for (final a in accounts0) a.id];
  final first = DateTime.utc(2026, 5, 1);
  final last = DateTime.utc(2027, 4, 30);

  Ledger fresh(Ledger l, DateTime now) => Ledger(
    today: now,
    accounts: l.accounts.all,
    categories: const [],
    entries: [...l.entries.all],
    entryPlaces: [for (final e in l.entries.all) l.entries.orderOf(e.id)],
    holdings: const [],
    budgets: const [],
    recurring: const [],
    rates: const {'USD': 32},
  );

  List<Object> read(Ledger l, DateTime now) {
    final b = l.balanceService;
    return [
      for (final id in ids) ...[
        b.balance(id),
        b.finalBalance(id),
        for (
          var d = first;
          !d.isAfter(last);
          d = d.add(const Duration(days: 3))
        )
          b.balance(id, until: d),
        for (var m = 0; m < 12; m++)
          b.flowOf(id, DateTime.utc(2026, 5 + m)).toString(),
        b.weeklyChanges(id, weeks: 8).toString(),
      ],
      b.netWorth(now).net,
    ];
  }

  final seeds = [for (var s = 1; s <= 8; s++) s];
  for (final seed in seeds) {
    test('seed $seed', () {
      final r = Random(seed);
      var now = DateTime.utc(2026, 10, 15);
      final ledger = Ledger(
        today: now,
        clock: () => now,
        accounts: accounts0,
        categories: const [],
        entries: const [],
        holdings: const [],
        budgets: const [],
        recurring: const [],
        rates: const {'USD': 32},
      );
      var n = 0;
      final deleted = <Entry>[];
      final undos = <Undo>[];
      DateTime day() => r.nextInt(5) == 0
          ? now.add(Duration(days: r.nextInt(300) - 200))
          : now.subtract(Duration(days: r.nextInt(30)));
      String plain() => ['cash', 'bank', 'usd', 'c1', 'c2'][r.nextInt(5)];
      Entry make([String? id, String? only]) {
        id ??= 'e${n++}';
        final kind = only != null ? 9 : r.nextInt(11);
        final purchases = [
          for (final e in ledger.entries.all)
            if (e.type == EntryType.expense && e.account.startsWith('c')) e,
        ];
        if (kind == 0) {
          return Entry(
            id: id,
            date: day(),
            type: EntryType.expense,
            amount: 1200 + r.nextInt(5000),
            account: r.nextBool() ? 'c1' : 'c2',
            category: '購物',
            installments: [3, 6, 12][r.nextInt(3)],
          );
        }
        if (kind == 1 && purchases.isNotEmpty) {
          final p = purchases[r.nextInt(purchases.length)];
          return Entry(
            id: id,
            date: p.date.add(Duration(days: r.nextInt(40))),
            type: EntryType.income,
            amount: 1 + r.nextInt(max(1, p.amount ~/ 2)),
            account: p.account,
            refundOf: p.id,
          );
        }
        if (kind == 2) {
          final from = plain();
          var to = plain();
          if (to == from) to = from == 'cash' ? 'bank' : 'cash';
          final foreign = from == 'usd' || to == 'usd';
          return Entry(
            id: id,
            date: day(),
            type: EntryType.transfer,
            amount: 100 + r.nextInt(3000),
            account: from,
            to: to,
            fee: r.nextInt(3) == 0 ? 15 : 0,
            received: foreign ? 3 + r.nextInt(90) : null,
          );
        }
        if (kind == 3) {
          return Entry(
            id: id,
            date: day(),
            type: EntryType.income,
            amount: 100 + r.nextInt(5000),
            account: plain(),
            category: '薪資',
          );
        }
        if (kind == 4) {
          // A loan repayment, perhaps naming its period, interest apart.
          final split = r.nextBool();
          return Entry(
            id: id,
            date: day(),
            type: EntryType.transfer,
            amount: 1000 + r.nextInt(9000),
            account: 'bank',
            to: 'loan',
            fee: split ? 200 : 0,
            feeAs: split ? '利息' : null,
            loanPeriod: r.nextBool() ? 1 + r.nextInt(24) : null,
          );
        }
        if (kind == 5) {
          // Paying a card off.
          return Entry(
            id: id,
            date: day(),
            type: EntryType.transfer,
            amount: 100 + r.nextInt(3000),
            account: 'bank',
            to: r.nextBool() ? 'c1' : 'c2',
          );
        }
        return Entry(
          id: id,
          date: day(),
          type: EntryType.expense,
          amount: 1 + r.nextInt(900),
          account: only ?? plain(),
          category: '飲食',
        );
      }

      final commands = ledger.entryCommands;
      read(ledger, now);
      var checks = 0;
      for (var step = 0; step < 150; step++) {
        final ids = [for (final e in ledger.entries.all) e.id];
        final op = r.nextInt(20);
        try {
          if (op < 5 || ids.isEmpty) {
            commands.add(make());
          } else if (op < 8) {
            commands.replace(make(ids[r.nextInt(ids.length)]));
          } else if (op == 8) {
            if (commands.remove(ids[r.nextInt(ids.length)]) case final e?) {
              deleted.add(e);
            }
          } else if (op == 9 && deleted.isNotEmpty) {
            commands.restore(deleted.removeAt(r.nextInt(deleted.length)));
          } else if (op == 10) {
            undos.add(commands.addAll([make(), make()]));
          } else if (op == 11 && undos.isNotEmpty) {
            undos.removeLast()();
          } else if (op == 12) {
            // A batch import, more than the repository follows one by one.
            undos.add(commands.addAll([for (var i = 0; i < 70; i++) make()]));
          } else if (op == 13) {
            // A quiet stretch: >128 changes of one account, no read.
            final acc = plain();
            for (var i = 0; i < 140; i++) {
              commands.add(make(null, acc));
            }
          } else if (op == 14) {
            ledger.accountCommands.setBalance(plain(), r.nextInt(50000));
          } else if (op == 15) {
            final c = ledger.accounts.byId(r.nextBool() ? 'c1' : 'c2')!;
            ledger.accountCommands.updateAccount(
              c.copyWith(closingDay: 1 + r.nextInt(28)),
            );
          } else if (op == 16) {
            now = now.add(Duration(days: 1 + r.nextInt(10)));
            ledger.checkDay();
          } else if (op == 17) {
            ledger.resetTo(fresh(ledger, now));
          } else {
            commands.add(make());
          }
        } on RecordRefused {
          // Refused: nothing changed.
        }
        if (r.nextInt(3) == 0 || step == 149) {
          checks++;
          expect(
            read(ledger, now),
            read(fresh(ledger, now), now),
            reason: 'seed $seed step $step op $op',
          );
        }
      }
      expect(checks, greaterThan(25));
    }, timeout: const Timeout(Duration(minutes: 5)));
  }
}
