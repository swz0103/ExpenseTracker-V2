import 'dart:math';

import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fuzz.dart';

/// Review 93, R93-4: a tag's entries and a merchant's visits are read from
/// the month counts as they stand, the newest month first and each month
/// as the book keeps it, with no sort. They must still come in
/// [newestFirst] order: by day, the later written first on a day. A few
/// crowded days, so most entries share theirs; a backdated insert lands
/// in an old month among entries written before it; a move puts an
/// entry on a crowded day; each read is made before the change too, so a
/// kept list must not outlive it.
void main() {
  const tags = ['家用', '出差'];
  const merchants = ['全家', '星巴克'];

  for (var seed = 0; seed < fuzzSeeds; seed++) {
    test('tagged and visitsTo come newest first, the later written first '
        'on a day, through backdated saves ($seed)', () {
      final r = Random(seed);
      final today = DateTime.utc(2026, 10, 15);
      // Six days over three months, and one ahead (預定).
      final days = [
        for (final back in [-3, 0, 1, 20, 45, 46, 80])
          today.subtract(Duration(days: back)),
      ];
      var n = 0;
      T pick<T>(List<T> xs) => xs[r.nextInt(xs.length)];
      Entry make({String? id, DateTime? date}) => Entry(
        id: id ?? 'e${n++}',
        date: date ?? pick(days),
        type: EntryType.expense,
        amount: 1 + r.nextInt(500),
        account: 'cash',
        category: '飲食',
        merchant: pick([...merchants, '']),
        tags: [if (r.nextBool()) pick(tags), if (r.nextInt(4) == 0) pick(tags)],
      );

      final ledger = Ledger(
        today: today,
        clock: () => today,
        accounts: const [Account('cash', '現金', AccountKind.cash, 5000)],
        categories: const [],
        entries: [for (var i = 0; i < 30; i++) make()],
        holdings: const [],
        budgets: const [],
        recurring: const [],
      );
      final reports = ledger.reportService;
      List<String> ids(Iterable<Entry> es) => [for (final e in es) e.id];
      List<String> expected(bool Function(Entry) keep) => ids(
        ledger.entries.all.where(keep).toList()
          ..sort(newestFirst(ledger.entries)),
      );
      void same(String reason) {
        for (final tag in tags) {
          expect(
            ids(reports.tagged(tag)),
            expected((e) => e.tags.contains(tag)),
            reason: '$reason tagged $tag',
          );
        }
        for (final m in merchants) {
          expect(
            ids(reports.visitsTo(m)),
            expected((e) => e.merchant == m),
            reason: '$reason visitsTo $m',
          );
        }
      }

      same('seed $seed start');
      for (var step = 0; step < 40; step++) {
        final all = ledger.entries.all;
        switch (r.nextInt(4)) {
          case 0:
            // Backdated: the oldest days, among entries written earlier.
            ledger.entryCommands.add(make(date: pick(days.sublist(4))));
          case 1:
            ledger.entryCommands.add(make());
          case 2:
            // Moved to another day, often a crowded one.
            final e = pick(all);
            ledger.entryCommands.replace(make(id: e.id, date: pick(days)));
          default:
            ledger.entryCommands.remove(pick(all).id);
        }
        same('seed $seed step $step');
      }
    });
  }
}
