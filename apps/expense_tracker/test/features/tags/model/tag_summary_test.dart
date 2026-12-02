import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/tags/model/tag_summary.dart';
import 'package:flutter_test/flutter_test.dart';

/// Review 88, R88-4: a refund carries its purchase's tags (D65), days
/// later. It is summed in the trip, but does not stretch the trip, take
/// 標籤與商家's cover, or move the tag to a later year.
void main() {
  Entry spent(String id, DateTime date, int amount, List<String> tags) => Entry(
    id: id,
    date: date,
    type: EntryType.expense,
    amount: amount,
    account: 'bank',
    category: '旅遊',
    tags: tags,
  );

  Entry refund(String id, DateTime date, int amount, String of, String tag) =>
      Entry(
        id: id,
        date: date,
        type: EntryType.income,
        amount: amount,
        account: 'bank',
        category: '旅遊',
        tags: [tag],
        refundOf: of,
      );

  Ledger book(List<Entry> entries) => Ledger(
    today: DateTime.utc(2026, 1, 20),
    accounts: const [Account('bank', '銀行', AccountKind.bank, 0)],
    categories: const [],
    entries: entries,
    holdings: const [],
    budgets: const [],
    recurring: const [],
  );

  List<List<Object>> years(List<(int, List<String>)> all) => [
    for (final (year, tags) in all) [year, ...tags],
  ];

  test('the probe: 900 a day over 5 days, the cover stays with 台南, 東京 '
      'under 2025', () {
    final ledger = book([
      spent('t1', DateTime.utc(2025, 12, 1), 3000, const ['東京']),
      spent('t2', DateTime.utc(2025, 12, 5), 2000, const ['東京']),
      spent('n1', DateTime.utc(2026, 1, 3), 600, const ['台南']),
      spent('n2', DateTime.utc(2026, 1, 5), 400, const ['台南']),
      refund('r', DateTime.utc(2026, 1, 15), 500, 't1', '東京'),
    ]);
    final reports = ledger.reportService;
    final tokyo = tagSummaryOf(reports, '東京', ledger.today)!;
    expect(tokyo.from, DateTime.utc(2025, 12, 1));
    expect(tokyo.to, DateTime.utc(2025, 12, 5));
    expect(tokyo.days, 5);
    expect(tokyo.spent, 4500);
    expect(tokyo.perDay, 900);
    // The refund stays in its list.
    expect([for (final e in tokyo.entries) e.id], ['r', 't2', 't1']);
    expect(reports.latestTag, '台南');
    expect(years(reports.tagsByYear), [
      [2026, '台南'],
      [2025, '東京'],
    ]);
  });

  test('a tag on refunds alone still has its days and year', () {
    final ledger = book([
      spent('t1', DateTime.utc(2025, 12, 1), 3000, const []),
      refund('r', DateTime.utc(2026, 1, 15), 500, 't1', '退貨'),
    ]);
    final reports = ledger.reportService;
    final back = tagSummaryOf(reports, '退貨', ledger.today)!;
    expect(back.from, DateTime.utc(2026, 1, 15));
    expect(back.to, DateTime.utc(2026, 1, 15));
    expect(reports.latestTag, isNull);
    expect(years(reports.tagsByYear), [
      [2026, '退貨'],
    ]);
  });

  test('review 88, R88-7: of a day\'s tags, the first written first, past '
      '32 of them', () {
    final day = DateTime.utc(2026, 1, 10);
    final ledger = book([
      for (var i = 0; i < 40; i++) spent('e$i', day, 100, ['t$i']),
      spent('later', DateTime.utc(2026, 1, 12), 100, const ['t20']),
    ]);
    expect(years(ledger.reportService.tagsByYear), [
      [
        2026,
        't20',
        for (var i = 0; i < 40; i++)
          if (i != 20) 't$i',
      ],
    ]);
  });
}
