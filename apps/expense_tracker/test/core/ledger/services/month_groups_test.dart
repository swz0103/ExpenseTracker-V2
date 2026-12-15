import 'dart:math';

import 'package:core/time/utc_days.dart' show monthStart, monthStarts;
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fuzz.dart';

/// Review 152 R152-2: what 記一筆 offers (usual, usualTransfers) and the
/// categories it lists first (categoriesByUse) are put together from
/// groups kept with each month's list, so a save groups its month again
/// rather than 90 days. Whatever the book went through (saves, edits that
/// move a day in or out of the 90 days, deletes and undo, back-dated and
/// 預定 entries, a batch, days and months on, an account becoming money
/// lent), each must equal the pass over the 90 days it was before: that
/// working, as it was, below.
void main() {
  const merchants = ['全家', '7-11', '星巴克', ''];

  for (var seed = 0; seed < fuzzSeeds; seed++) {
    test('what 記一筆 offers is what the pass over 90 days gave ($seed)', () {
      final r = Random(seed);
      var today = DateTime.utc(2026, 1, 3);
      var n = 0;
      T pick<T>(List<T> xs) => xs[r.nextInt(xs.length)];
      Entry make({String? id}) {
        final type = switch (r.nextInt(8)) {
          0 || 1 => EntryType.income,
          2 || 3 => EntryType.transfer,
          _ => EntryType.expense,
        };
        final odd = r.nextInt(12);
        return Entry(
          id: id ?? 'e${n++}',
          // Back to well before the 90 days, and a few weeks ahead (預定);
          // most within them, so groups form.
          date: today.add(
            Duration(
              days: r.nextInt(4) == 0
                  ? r.nextInt(240) - 210
                  : r.nextInt(100) - 92,
            ),
          ),
          type: type,
          amount: pick([100, 250]),
          account: type == EntryType.transfer
              ? pick(['cash', 'bank'])
              : pick(['cash', 'bank', 'card']),
          to: type == EntryType.transfer ? pick(['bank', 'card', 'amy']) : null,
          category: switch (type) {
            EntryType.income => pick(['薪資', '獎金']),
            EntryType.transfer => '',
            _ => pick(['飲食', '交通']),
          },
          merchant: type == EntryType.transfer ? '' : pick(merchants),
          // Now and then one 記一筆 leaves out: instalments.
          installments: type == EntryType.expense && odd == 0 ? 3 : 1,
        );
      }

      final ledger = Ledger(
        today: today,
        clock: () => today,
        accounts: const [
          Account('cash', '現金', AccountKind.cash, 5000),
          Account('bank', '銀行', AccountKind.bank, 20000),
          Account('card', '卡', AccountKind.card, 0, closingDay: 10, dueDay: 25),
          Account('amy', 'Amy', AccountKind.receivable, 0),
        ],
        categories: [
          Category('飲食', 'food', 0xFF000001),
          Category('交通', 'car', 0xFF000002),
          Category('薪資', 'pay', 0xFF000003, income: true),
          Category('獎金', 'gift', 0xFF000004, income: true),
        ],
        entries: [for (var i = 0; i < 60; i++) make()],
        holdings: const [],
        budgets: const [],
        recurring: const [],
      );
      final removed = <Entry>[];
      void guard(void Function() f) {
        try {
          f();
        } on RecordRefused {
          // Refused: the book stays as it was.
        }
      }

      for (var step = 0; step < 60; step++) {
        final all = ledger.entries.all;
        switch (r.nextInt(10)) {
          case 0 || 1 || 2:
            guard(() => ledger.entryCommands.add(make()));
          case 3 when all.isNotEmpty:
            // An edit: its day may move in or out of the 90 days.
            final e = pick(all);
            guard(() => ledger.entryCommands.replace(make(id: e.id)));
          case 4 when all.isNotEmpty:
            if (ledger.entryCommands.remove(pick(all).id) case final x?) {
              removed.add(x);
            }
          case 5 when removed.isNotEmpty:
            ledger.entryCommands.restore(
              removed.removeAt(r.nextInt(removed.length)),
            );
          case 6:
            guard(
              () => ledger.entryCommands.addAll([
                for (var i = 0; i < 1 + r.nextInt(40); i++) make(),
              ]),
            );
          case 7:
            // A day, a week or a month on: the 90 days move, 預定 entries
            // come due.
            today = today.add(Duration(days: pick([1, 7, 31])));
            ledger.checkDay();
          case 8:
            // The bank becomes money lent, or back: no entry changed.
            final bank = ledger.account('bank');
            guard(
              () => ledger.accountCommands.updateAccount(
                bank.copyWith(
                  kind: bank.kind == AccountKind.bank
                      ? AccountKind.receivable
                      : AccountKind.bank,
                ),
              ),
            );
          default:
        }
        if (r.nextInt(3) > 0) _expectAsBefore(ledger, 'seed $seed step $step');
      }
    });
  }
}

void _expectAsBefore(Ledger ledger, String reason) {
  final queries = ledger.entryQueryService;
  List<String> ids(List<Entry> es) => [for (final e in es) e.id];
  for (final most in [6, 2]) {
    for (final income in [false, true]) {
      expect(
        ids(queries.usual(most: most, income: income)),
        ids(_Before(ledger).usual(most: most, income: income)),
        reason: '$reason usual $most $income',
      );
    }
    expect(
      ids(queries.usualTransfers(most: most)),
      ids(_Before(ledger).usualTransfers(most: most)),
      reason: '$reason usualTransfers $most',
    );
  }
  for (final income in [false, true]) {
    expect(
      ledger.reportService.categoriesByUse(income: income),
      _Before(ledger).categoriesByUse(income: income),
      reason: '$reason categoriesByUse $income',
    );
  }
}

/// The working before review 152: one pass over the entries of the 90
/// days for each, in the months' order, oldest month first.
final class _Before {
  _Before(this.ledger);

  final Ledger ledger;

  DateTime get today => ledger.today;

  Iterable<(Entry, int)> _lately(DateTime since) sync* {
    for (final m in monthStarts(since, today)) {
      for (final e in ledger.entries.inMonth(m.year, m.month)) {
        if (countsOn(e.date, today) && !e.date.isBefore(since)) {
          yield (e, ledger.entries.orderOf(e.id));
        }
      }
    }
  }

  List<Entry> _alike<K extends Object>(
    K? Function(Entry e) keyOf, {
    required int least,
    required int most,
  }) {
    final found = <K, _Alike>{};
    for (final (e, place) in _lately(
      today.subtract(const Duration(days: 90)),
    )) {
      final key = keyOf(e);
      if (key == null) continue;
      final kept = found[key];
      if (kept == null) {
        found[key] = _Alike(e, place);
      } else {
        kept.add(e, place);
      }
    }
    final keys = [
      for (final MapEntry(:key, :value) in found.entries)
        if (value.count >= least) key,
    ]..sort((a, b) => found[a]!.first.compareTo(found[b]!.first));
    keys.sort((a, b) => found[b]!.count.compareTo(found[a]!.count));
    return [for (final key in keys.take(most)) found[key]!.latest];
  }

  List<Entry> usual({int most = 6, bool income = false}) {
    final kind = income ? EntryType.income : EntryType.expense;
    return _alike(
      (e) =>
          e.type != kind ||
              e.refundOf != null ||
              e.parts.isNotEmpty ||
              e.installments > 1 ||
              e.home != null
          ? null
          : (e.category, e.merchant, e.account),
      least: 3,
      most: most,
    );
  }

  List<Entry> usualTransfers({int most = 4}) => _alike(
    (e) => switch (e.to) {
      final to?
          when e.type == EntryType.transfer &&
              ledger.account(e.account).kind != AccountKind.receivable &&
              ledger.account(to).kind != AccountKind.receivable =>
        (e.account, to, e.amount),
      _ => null,
    },
    least: 2,
    most: most,
  );

  List<String> categoriesByUse({required bool income}) {
    final type = income ? EntryType.income : EntryType.expense;
    final counts = <String, int>{};
    for (final back in const [0, 1]) {
      final month = monthStart(today, -back);
      for (final e in countedOn(
        ledger.entries.inMonth(month.year, month.month),
        today,
      )) {
        if (e.type == type) {
          counts[e.category] = (counts[e.category] ?? 0) + 1;
        }
      }
    }
    final names = [
      for (final c in ledger.categories.forEntries(income: income)) c.name,
    ];
    return names..sort((a, b) => (counts[b] ?? 0).compareTo(counts[a] ?? 0));
  }
}

final class _Alike {
  _Alike(this.latest, int place) : _latestPlace = place, first = place;

  var count = 1;
  Entry latest;
  int _latestPlace;
  int first;

  void add(Entry e, int place) {
    count++;
    if (e.date.isAfter(latest.date) ||
        (e.date == latest.date && place > _latestPlace)) {
      latest = e;
      _latestPlace = place;
    }
    if (place < first) first = place;
  }
}
