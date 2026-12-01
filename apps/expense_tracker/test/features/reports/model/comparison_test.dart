import 'package:expense_tracker/src/core/ledger/persistence/ledger_data_source.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/tags/model/tag_summary.dart';
import 'package:expense_tracker/src/features/reports/model/comparison.dart';
import 'package:flutter_test/flutter_test.dart';

/// Keeps nothing.
final class _Nowhere implements LedgerDataSource {
  @override
  Future<void> keep(WriteBatch batch) async {}

  @override
  Future<Ledger> load() => throw UnimplementedError();
}

void main() {
  Entry entry(
    String id,
    DateTime date,
    int amount, {
    EntryType type = EntryType.expense,
    String category = '飲食',
    List<String> tags = const [],
  }) => Entry(
    id: id,
    date: date,
    type: type,
    amount: amount,
    account: 'bank',
    category: category,
    tags: tags,
  );

  final ledger = Ledger(
    today: DateTime.utc(2026, 10, 20),
    accounts: const [Account('bank', '銀行', AccountKind.bank, 0)],
    categories: [],
    entries: [
      entry('a', DateTime.utc(2026, 9, 3), 300),
      entry(
        'b',
        DateTime.utc(2026, 9, 10),
        1200,
        category: '交通',
        tags: const ['花蓮'],
      ),
      entry(
        'c',
        DateTime.utc(2026, 9, 12),
        800,
        category: '住宿',
        tags: const ['花蓮'],
      ),
      entry(
        's',
        DateTime.utc(2026, 9, 25),
        50000,
        type: EntryType.income,
        category: '薪資',
      ),
      entry('d', DateTime.utc(2026, 10, 2), 500),
      entry('e', DateTime.utc(2026, 10, 15), 400, category: '交通'),
    ],
    holdings: const [],
    budgets: const [],
    recurring: const [],
    dataSource: _Nowhere(),
  );

  test('two stretches side by side, the largest difference first', () {
    final october = sumsBetween(
      ledger.reportService,
      ledger.categories,
      DateTime.utc(2026, 10),
      DateTime.utc(2026, 10, 20),
    );
    final september = sumsBetween(
      ledger.reportService,
      ledger.categories,
      DateTime.utc(2026, 9),
      DateTime.utc(2026, 9, 30),
    );
    expect(october.expense, 900);
    expect(september.income, 50000);
    final rows = compare(october, september);
    expect(rows.take(3), [
      ('收入', 0, 50000),
      ('支出', 900, 2300),
      ('結餘', -900, 47700),
    ]);
    // 交通 and 住宿 differ alike (800): they keep the order first met.
    expect(rows.skip(3), [('交通', 400, 1200), ('住宿', 0, 800), ('飲食', 500, 300)]);
  });

  test('a subcategory is counted under its top category, as the report\'s '
      'blocks count it (review 48 #4)', () {
    final family = Ledger(
      today: DateTime.utc(2026, 11, 25),
      accounts: const [Account('bank', '銀行', AccountKind.bank, 0)],
      categories: [
        Category('飲食', 'food', 0xFF000000),
        Category('早餐', 'food', 0xFF000000, parent: '飲食'),
      ],
      entries: [
        entry('a', DateTime.utc(2025, 11, 3), 1000),
        entry('b', DateTime.utc(2026, 11, 3), 600),
        entry('c', DateTime.utc(2026, 11, 4), 900, category: '早餐'),
      ],
      holdings: const [],
      budgets: const [],
      recurring: const [],
      dataSource: _Nowhere(),
    );
    final now = sumsBetween(
      family.reportService,
      family.categories,
      DateTime.utc(2026, 11),
      DateTime.utc(2026, 11, 25),
    );
    final before = sumsBetween(
      family.reportService,
      family.categories,
      DateTime.utc(2025, 11),
      DateTime.utc(2025, 11, 25),
    );
    // 飲食 600 + 早餐 900 = 1,500 against 1,000: one row, +500 (it was
    // 飲食 −400 and 早餐 +900 while the block said 1,500 ▲50%).
    expect(compare(now, before).skip(3), [('飲食', 1500, 1000)]);
  });

  test('a tag as a project: when it ran, what it cost, on what', () {
    final trip = tagSummaryOf(ledger.entries, '花蓮', ledger.today)!;
    expect(trip.from, DateTime.utc(2026, 9, 10));
    expect(trip.to, DateTime.utc(2026, 9, 12));
    expect(trip.days, 3);
    expect(trip.spent, 2000);
    expect(trip.perDay, 666);
    expect(trip.byCategory, [('交通', 1200), ('住宿', 800)]);
    expect([for (final e in trip.entries) e.id], ['c', 'b']);
    expect(tagSummaryOf(ledger.entries, '沒有', ledger.today), isNull);
  });
}
