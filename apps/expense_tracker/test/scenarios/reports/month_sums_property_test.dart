import 'dart:math';

import 'package:core/time/utc_days.dart';
import 'package:expense_tracker/src/app/ledger_reports.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fuzz.dart';

/// A month's income, spending and dividends have one source (review 148
/// R148-3): the month tallies of the report service, kept with each
/// month's list. They must equal what the reports' tally of the same
/// month sums (`LedgerReports.tallyBetween`, `PeriodTally`), and what
/// every entry of the month that counts today adds up to, on random books
/// with refunds, transfer fees, dividends, reconciliations and 預定
/// entries, through saves, edits, deletes and days that pass.
void main() {
  final start = DateTime.utc(2026, 10, 20);

  for (var seed = 0; seed < fuzzSeeds; seed++) {
    test('a month\'s three sums are the same from every source ($seed)', () {
      final r = Random(seed);
      var today = start;
      var serial = 0;
      DateTime someDay() => start.subtract(Duration(days: r.nextInt(500) - 60));
      Entry some() {
        final id = 'e${serial++}';
        final date = someDay();
        final amount = 1 + r.nextInt(3000);
        return switch (r.nextInt(8)) {
          0 => Entry(
            id: id,
            date: date,
            type: EntryType.income,
            amount: amount,
            account: 'bank',
            category: '薪水',
          ),
          1 => Entry(
            id: id,
            date: date,
            type: EntryType.income,
            amount: 1 + amount % 50,
            account: 'bank',
            category: '午餐',
            refundOf: 'paid',
          ),
          2 => Entry(
            id: id,
            date: date,
            type: EntryType.transfer,
            amount: amount,
            account: 'bank',
            to: 'cash',
            fee: r.nextInt(30),
          ),
          3 => Entry(
            id: id,
            type: EntryType.dividend,
            // A trade is never 預定.
            date: date.isAfter(start) ? start : date,
            amount: amount,
            account: 'bank',
            holding: '2330',
            category: '股息收入',
            fee: r.nextInt(10),
          ),
          4 => Entry(
            id: id,
            date: date,
            type: EntryType.expense,
            amount: amount,
            account: 'bank',
            category: '其他支出',
            mark: EntryMark.reconciliation,
          ),
          _ => Entry(
            id: id,
            date: date,
            type: EntryType.expense,
            amount: amount,
            account: r.nextBool() ? 'bank' : 'cash',
            category: ['早餐', '午餐', '交通'][r.nextInt(3)],
          ),
        };
      }

      final ledger = Ledger(
        today: start,
        clock: () => today,
        accounts: const [
          Account('bank', '銀行', AccountKind.bank, 0),
          Account('cash', '現金', AccountKind.cash, 0),
        ],
        categories: [
          Category('早餐', 'food', 0xFF5C9A83),
          Category('午餐', 'food', 0xFF5C9A83),
          Category('交通', 'bus', 0xFF5B8DB0),
          Category('薪水', 'pay', 0xFF5B8DB0, income: true),
        ],
        entries: [
          // What every refund takes back from, long before.
          Entry(
            id: 'paid',
            date: start.subtract(const Duration(days: 900)),
            type: EntryType.expense,
            amount: 999999,
            account: 'bank',
            category: '午餐',
          ),
          for (var i = 0; i < 200; i++) some(),
        ],
        holdings: const [],
        budgets: const [],
        recurring: const [],
      );
      final reports = LedgerReports(ledger);
      final service = ledger.reportService;

      void same(DateTime month) {
        final (y, m) = (month.year, month.month);
        final tally = reports.tallyBetween(month, monthEnd(y, m));
        var income = 0;
        var expense = 0;
        var dividends = 0;
        for (final e in countedOn(ledger.entries.inMonth(y, m), today)) {
          income += e.earning;
          expense += e.spending;
          dividends += e.dividendNet;
        }
        final sums = (
          service.income(y, m),
          service.expense(y, m),
          service.dividends(y, m),
        );
        final reason = '$y/$m on $today';
        expect(sums, (
          tally.income,
          tally.expense,
          tally.dividends,
        ), reason: reason);
        expect(sums, (income, expense, dividends), reason: reason);
      }

      for (var round = 0; round < 10; round++) {
        for (final month in monthStarts(
          monthStart(start, -17),
          monthStart(start, 3),
        )) {
          same(month);
        }
        switch (r.nextInt(4)) {
          case 0:
            ledger.entryCommands.add(some());
          case 1:
            final e =
                ledger.entries.all[1 + r.nextInt(ledger.entries.length - 1)];
            ledger.entryCommands.replace(
              Entry(
                id: e.id,
                date: e.type == EntryType.dividend ? e.date : someDay(),
                type: e.type,
                amount: e.refundOf == null ? e.amount + 1 : e.amount,
                account: e.account,
                to: e.to,
                category: e.category,
                holding: e.holding,
                fee: e.fee,
                refundOf: e.refundOf,
                mark: e.mark,
              ),
            );
          case 2:
            final e =
                ledger.entries.all[1 + r.nextInt(ledger.entries.length - 1)];
            ledger.entryCommands.remove(e.id);
          default:
            // A day passes: a 預定 entry comes to count.
            today = today.add(Duration(days: 1 + r.nextInt(20)));
        }
      }
    });
  }
}
