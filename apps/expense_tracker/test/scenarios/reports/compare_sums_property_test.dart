import 'dart:math';

import 'package:expense_tracker/src/app/ledger_reports.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/ledger_data_source.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_reports/calc/comparison.dart';

import '../../support/fuzz.dart';

/// Keeps nothing.
final class _Nowhere implements LedgerDataSource {
  @override
  Future<void> keep(WriteBatch batch) async {}

  @override
  Future<Ledger> load() => throw UnimplementedError();
}

/// 比較's sums of a stretch of days, summed from every entry of those exact
/// days that counts today: what `sumsBetween` worked out on every build
/// before review 93's R93-3, the reference its month tallies must equal.
PeriodSums _raw(Ledger ledger, DateTime from, DateTime to) {
  var income = 0;
  var expense = 0;
  final spending = <String, int>{};
  for (final e in countedOn(ledger.entries.all, ledger.today)) {
    if (e.date.isBefore(from) || e.date.isAfter(to)) continue;
    income += e.earning;
    expense += e.spending;
    for (final (name, value) in e.spendingParts) {
      spending[name] = (spending[name] ?? 0) + value;
    }
  }
  return PeriodSums(
    income,
    expense,
    byTopCategory(spending, (name) => ledger.categories.byName(name).parent),
  );
}

void main() {
  final today = DateTime.utc(2026, 10, 20);

  for (var seed = 0; seed < fuzzSeeds; seed++) {
    test('比較 from the month tallies equals the sum of every entry of the '
        'exact days, through saves ($seed)', () {
      final r = Random(seed);
      var serial = 0;
      DateTime someDay() => today.subtract(Duration(days: r.nextInt(900) - 40));
      Entry some() {
        final kind = r.nextInt(6);
        return Entry(
          id: 'e${serial++}',
          date: someDay(),
          type: kind == 0 ? EntryType.income : EntryType.expense,
          amount: kind == 5 ? 150 : 1 + r.nextInt(3000),
          account: 'bank',
          category: kind == 0 ? '薪水' : ['早餐', '午餐', '交通', '居家'][r.nextInt(4)],
          parts: kind == 5 ? const [('早餐', 100), ('交通', 50)] : const [],
        );
      }

      final ledger = Ledger(
        today: today,
        accounts: const [Account('bank', '銀行', AccountKind.bank, 0)],
        categories: [
          Category('飲食', 'food', 0xFF5C9A83),
          Category('早餐', 'food', 0xFF5C9A83, parent: '飲食'),
          Category('午餐', 'food', 0xFF5C9A83, parent: '飲食'),
          Category('交通', 'bus', 0xFF5B8DB0),
          Category('居家', 'home', 0xFF5B8DB0),
          Category('薪水', 'pay', 0xFF5B8DB0, income: true),
        ],
        entries: [for (var i = 0; i < 300; i++) some()],
        holdings: const [],
        budgets: const [],
        recurring: const [],
        dataSource: _Nowhere(),
      );
      final reports = LedgerReports(ledger);
      void same(DateTime from, DateTime to) {
        final kept = sumsBetween(reports, from, to);
        final raw = _raw(ledger, from, to);
        final reason = '$from–$to';
        expect(kept.income, raw.income, reason: reason);
        expect(kept.expense, raw.expense, reason: reason);
        expect(kept.byCategory, raw.byCategory, reason: reason);
        // The same rows in the same order, whichever order the sums met
        // the categories in: 比較 breaks a tie in the difference by name.
        final last = _raw(
          ledger,
          from.subtract(const Duration(days: 365)),
          to.subtract(const Duration(days: 365)),
        );
        expect(compare(kept, last), compare(raw, last), reason: reason);
        expect(compare(last, kept), compare(last, raw), reason: reason);
      }

      for (var round = 0; round < 12; round++) {
        // Exact days, cut months at either end, one month or several
        // years, a span ahead of today with only 預定 entries.
        final a = someDay();
        final b = a.add(Duration(days: r.nextInt(round.isEven ? 40 : 800)));
        same(a, b);
        same(DateTime.utc(today.year), today);
        same(
          DateTime.utc(today.year - 1),
          DateTime.utc(today.year - 1, 12, 31),
        );
        // A save, an edit or a backdated insert between two builds.
        switch (r.nextInt(3)) {
          case 0:
            ledger.entryCommands.add(some());
          case 1:
            final e = ledger.entries.all[r.nextInt(ledger.entries.all.length)];
            ledger.entryCommands.replace(
              Entry(
                id: e.id,
                date: someDay(),
                type: e.type,
                amount: e.amount + 1,
                account: e.account,
                category: e.category,
              ),
            );
          default:
            final e = ledger.entries.all[r.nextInt(ledger.entries.all.length)];
            ledger.entryCommands.remove(e.id);
        }
      }
    });
  }
}
