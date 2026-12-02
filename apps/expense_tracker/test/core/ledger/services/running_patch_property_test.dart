import 'dart:math';

import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:flutter_test/flutter_test.dart';

/// The running balances `BalanceService` keeps are brought up to date
/// with each change of an account's entries rather than built again from
/// every entry (review 93, R93-1). Over random sequences of entries added,
/// edited, deleted, undone and restored, among them purchases in
/// instalments and their refunds, transfers, a foreign account and
/// entries dated back or ahead, every balance, flow and week's change the
/// book reads after each change is the same as a book built afresh from
/// the same entries, whose balances are built whole.
void main() {
  final today = DateTime.utc(2026, 10, 15);
  const accounts = [
    Account('cash', '現金', AccountKind.cash, 5000),
    Account('bank', '銀行', AccountKind.bank, 20000),
    Account('usd', '美元', AccountKind.bank, 300, currency: 'USD'),
    Account('c1', '卡1', AccountKind.card, 0, closingDay: 10, dueDay: 25),
    Account('c2', '卡2', AccountKind.card, 0, closingDay: 28, dueDay: 12),
  ];
  final first = DateTime.utc(2026, 5, 1);
  final last = DateTime.utc(2027, 4, 30);

  Ledger fresh(Ledger l) => Ledger(
    today: today,
    accounts: l.accounts.all,
    categories: const [],
    entries: [...l.entries.all],
    entryPlaces: [for (final e in l.entries.all) l.entries.orderOf(e.id)],
    holdings: const [],
    budgets: const [],
    recurring: const [],
    rates: const {'USD': 32},
  );

  /// Every figure the running balances give, of every account.
  List<Object> read(Ledger l) {
    final b = l.balanceService;
    return [
      for (final a in accounts) ...[
        b.balance(a.id),
        b.finalBalance(a.id),
        for (
          var d = first;
          !d.isAfter(last);
          d = d.add(const Duration(days: 1))
        )
          b.balance(a.id, until: d),
        for (var m = 0; m < 12; m++)
          b.flowOf(a.id, DateTime.utc(2026, 5 + m)).toString(),
        b.weeklyChanges(a.id, weeks: 8).toString(),
      ],
      b.netWorth(today).net,
    ];
  }

  for (final seed in [1, 2, 3, 4, 5, 6]) {
    test('seed $seed: kept up to date as built afresh', () {
      final r = Random(seed);
      final ledger = Ledger(
        today: today,
        accounts: accounts,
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
          // Dated back far, or ahead.
          ? today.add(Duration(days: r.nextInt(300) - 200))
          : today.subtract(Duration(days: r.nextInt(30)));
      String plain() => ['cash', 'bank', 'usd', 'c1', 'c2'][r.nextInt(5)];
      Entry make([String? id]) {
        id ??= 'e${n++}';
        final kind = r.nextInt(10);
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
        return Entry(
          id: id,
          date: day(),
          type: EntryType.expense,
          amount: 1 + r.nextInt(900),
          account: plain(),
          category: '飲食',
        );
      }

      final commands = ledger.entryCommands;
      // What the book reads, so each change is followed from it.
      read(ledger);
      for (var step = 0; step < 160; step++) {
        final ids = [for (final e in ledger.entries.all) e.id];
        final op = r.nextInt(10);
        try {
          if (op < 4 || ids.isEmpty) {
            commands.add(make());
          } else if (op < 6) {
            // Edited: another day, account, amount, or kind altogether.
            commands.replace(make(ids[r.nextInt(ids.length)]));
          } else if (op == 6) {
            if (commands.remove(ids[r.nextInt(ids.length)]) case final e?) {
              deleted.add(e);
            }
          } else if (op == 7 && deleted.isNotEmpty) {
            commands.restore(deleted.removeAt(r.nextInt(deleted.length)));
          } else if (op == 8) {
            undos.add(commands.addAll([make(), make()]));
          } else if (undos.isNotEmpty) {
            undos.removeLast()();
          }
        } on RecordRefused {
          // Refused by the write rules: nothing changed.
        }
        expect(read(ledger), read(fresh(ledger)), reason: 'step $step');
      }
      expect(ledger.entries.length, greaterThan(20));
      expect(
        ledger.entries.all.any((e) => e.installments > 1),
        isTrue,
        reason: 'some purchase in instalments',
      );
    });
  }
}
