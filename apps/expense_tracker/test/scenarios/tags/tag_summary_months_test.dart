import 'dart:math';

import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/tags/model/tag_summary.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fuzz.dart';

/// Review 152 R152-3: a tag as a project (標籤's card, the tag's page) is
/// put together from sums kept with each month's list, so a save sums its
/// month again rather than every entry of the tag. Whatever the book went
/// through (saves, edits that move a day across months, deletes and undo,
/// refunds days later, splits, 預定 entries, a tag on 預定 entries or
/// refunds alone, days and months on), it must equal what the pass over
/// every entry of the tag gave before: that working, as it was, below.
void main() {
  const tags = ['旅行', '家用', '退貨'];

  /// Tags on refunds alone, and on 預定 entries alone (as they are made).
  const only = ['退款', '預定'];

  for (var seed = 0; seed < fuzzSeeds; seed++) {
    test('a tag as a project is what the pass over its entries gave '
        '($seed)', () {
      final r = Random(seed);
      var today = DateTime.utc(2026, 2, 20);
      var n = 0;
      T pick<T>(List<T> xs) => xs[r.nextInt(xs.length)];
      late Ledger ledger;
      Entry make({String? id}) {
        final date = today.add(Duration(days: r.nextInt(160) - 130));
        final tagged = [
          for (var i = r.nextInt(3); i > 0; i--) pick(tags),
          if (date.isAfter(today)) '預定',
        ];
        final spending = [
          for (final e in ledger.entries.all)
            if (e.type == EntryType.expense && e.id != id) e,
        ];
        switch (r.nextInt(6)) {
          case 0 when spending.isNotEmpty:
            // A refund of an earlier spending, carrying a tag, days later.
            final of = pick(spending);
            return Entry(
              id: id ?? 'e${n++}',
              date: of.date.add(Duration(days: r.nextInt(40))),
              type: EntryType.income,
              amount: 1 + r.nextInt(of.amount),
              account: of.account,
              category: of.category,
              // 退款 on refunds alone: a tag of refunds only.
              tags: [...tagged, '退款'],
              refundOf: of.id,
            );
          case 1:
            return Entry(
              id: id ?? 'e${n++}',
              date: date,
              type: EntryType.income,
              amount: pick([500, 1200]),
              account: 'bank',
              category: '薪資',
              tags: tagged,
            );
          case 2:
            // A split across two categories.
            return Entry(
              id: id ?? 'e${n++}',
              date: date,
              type: EntryType.expense,
              amount: 900,
              account: pick(['cash', 'bank']),
              category: '飲食',
              parts: [
                (pick(['飲食', '住宿']), 600),
                ('交通', 300),
              ],
              tags: tagged,
            );
          default:
            return Entry(
              id: id ?? 'e${n++}',
              date: date,
              type: EntryType.expense,
              amount: pick([100, 250, 999]),
              account: pick(['cash', 'bank']),
              category: pick(['飲食', '交通', '住宿']),
              tags: tagged,
            );
        }
      }

      ledger = Ledger(
        today: today,
        clock: () => today,
        accounts: const [
          Account('cash', '現金', AccountKind.cash, 5000),
          Account('bank', '銀行', AccountKind.bank, 20000),
        ],
        categories: const [],
        entries: const [],
        holdings: const [],
        budgets: const [],
        recurring: const [],
      );
      void guard(void Function() f) {
        try {
          f();
        } on RecordRefused {
          // Refused: the book stays as it was.
        }
      }

      for (var i = 0; i < 30; i++) {
        guard(() => ledger.entryCommands.add(make()));
      }
      final removed = <Entry>[];
      for (var step = 0; step < 60; step++) {
        final all = ledger.entries.all;
        switch (r.nextInt(9)) {
          case 0 || 1 || 2:
            guard(() => ledger.entryCommands.add(make()));
          case 3 when all.isNotEmpty:
            // An edit: its day may move to another month.
            final e = pick(all);
            guard(() => ledger.entryCommands.replace(make(id: e.id)));
          case 4 when all.isNotEmpty:
            guard(() {
              if (ledger.entryCommands.remove(pick(all).id) case final x?) {
                removed.add(x);
              }
            });
          case 5 when removed.isNotEmpty:
            guard(
              () => ledger.entryCommands.restore(
                removed.removeAt(r.nextInt(removed.length)),
              ),
            );
          case 6:
            guard(
              () => ledger.entryCommands.addAll([
                for (var i = 0; i < 1 + r.nextInt(20); i++) make(),
              ]),
            );
          case 7:
            // A day, a week or a month on: 預定 entries come due.
            today = today.add(Duration(days: pick([1, 7, 31])));
            ledger.checkDay();
          default:
        }
        if (r.nextInt(3) == 0) continue;
        final reports = ledger.reportService;
        for (final tag in [...tags, ...only, '沒有']) {
          final now = tagSummaryOf(reports, tag, ledger.today);
          expect(
            now == null
                ? null
                : [
                    now.tag,
                    now.from,
                    now.to,
                    now.spent,
                    now.income,
                    now.byCategory,
                    [for (final e in now.entries) e.id],
                  ],
            _before(tag, reports.tagged(tag), ledger.today),
            reason: 'seed $seed step $step $tag',
          );
        }
      }
    });
  }
}

/// The working before review 152: one pass over every entry of the tag.
List<Object>? _before(String tag, List<Entry> entries, DateTime today) {
  if (entries.isEmpty) return null;
  final counted = countedOn(entries, today).toList();
  final bought = [
    for (final e in counted)
      if (!e.isRefund) e,
  ];
  final span = bought.isNotEmpty
      ? bought
      : counted.isNotEmpty
      ? counted
      : entries;
  var spent = 0;
  var income = 0;
  final byCategory = <String, int>{};
  for (final e in counted) {
    spent += e.spending;
    income += e.earning;
    for (final (name, value) in e.spendingParts) {
      byCategory[name] = (byCategory[name] ?? 0) + value;
    }
  }
  return [
    tag,
    span.last.date,
    span.first.date,
    spent,
    income,
    [for (final MapEntry(:key, :value) in byCategory.entries) (key, value)]
      ..sort((a, b) => b.$2.compareTo(a.$2)),
    [for (final e in entries) e.id],
  ];
}
