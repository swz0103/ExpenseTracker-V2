import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/reports/model/report.dart';
import 'package:expense_tracker/src/features/reports/model/report_period.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../baseline/baseline_ledger.dart';

void main() {
  final ledger = demoLedger();
  final period = ReportPeriod.range(
    DateTime.utc(2026, 9, 1),
    DateTime.utc(2026, 9, 30),
  );
  final inSeptember = [
    for (final e in ledger.entries.all)
      if (e.date.year == 2026 && e.date.month == 9) e,
  ];

  Report report() => Report.of(
    period,
    entries: ledger.entries,
    reports: ledger.reportService,
    balances: ledger.balanceService,
    categories: ledger.categories,
    today: ledger.today,
  );

  test('the period holds its own entries only', () {
    final between = Report.entriesBetween(
      ledger.entries,
      period.from,
      period.to,
    );
    expect(between.map((e) => e.id).toSet(), {
      for (final e in inSeptember) e.id,
    });
  });

  test('income, spending and the count are the period\'s entries', () {
    final r = report();
    expect(r.count, inSeptember.length);
    expect(r.income, inSeptember.fold(0, (n, e) => n + e.earning));
    expect(r.expense, inSeptember.fold(0, (n, e) => n + e.spending));
  });

  test('what was spent under one category, parts of splits included', () {
    final name = inSeptember
        .firstWhere((e) => e.type == EntryType.expense)
        .category;
    final (under, total) = Report.spentUnder(
      name,
      ledger.entries,
      period,
      ledger.today,
      ledger.categories,
    );
    final expected = [
      for (final e in inSeptember)
        for (final (category, amount) in e.spendingParts)
          if (category == name) amount,
    ];
    expect(total, expected.fold(0, (n, a) => n + a));
    expect(under, isNotEmpty);
    for (var i = 1; i < under.length; i++) {
      expect(under[i - 1].date.isBefore(under[i].date), isFalse);
    }
  });

  group('F34: the average per month', () {
    final book = ledgerOf(
      today: DateTime.utc(2026, 10, 9),
      categories: [Category('飲食', 'food', 0xFF5C9A83)],
      entries: [
        entryOf(
          'a',
          DateTime.utc(2026, 8, 10),
          EntryType.expense,
          1000,
          'bank',
        ),
        entryOf(
          's',
          DateTime.utc(2026, 9, 10),
          EntryType.expense,
          2001,
          'bank',
        ),
        entryOf('o', DateTime.utc(2026, 10, 5), EntryType.expense, 500, 'bank'),
      ],
    );
    Report of(ReportPeriod p) => Report.of(
      p,
      entries: book.entries,
      reports: book.reportService,
      balances: book.balanceService,
      categories: book.categories,
      today: book.today,
    );

    test('counts whole months only, rounded half away from zero', () {
      // August and September are over: (1,000 + 2,001) / 2 = 1,500.5,
      // rounded to 1,501. October is under way and left out; counted as
      // a whole month and truncated it was 3,501 / 3 = 1,167.
      final r = of(
        ReportPeriod.range(
          DateTime.utc(2026, 8, 1),
          DateTime.utc(2026, 10, 31),
        ),
      );
      expect(r.perStretch, 1501);
    });

    test('with no whole month, the month so far as it is', () {
      // Only October, 9 days in: 500 spent so far.
      final r = of(
        ReportPeriod.range(
          DateTime.utc(2026, 10, 1),
          DateTime.utc(2026, 10, 31),
        ),
      );
      expect(r.perStretch, 500);
    });
  });

  group('平均每週支出 is per seven days counted (review 48 #2)', () {
    Report month(int year, int month, int days, DateTime today) {
      final book = ledgerOf(
        today: today,
        entries: [
          for (var d = 1; d <= days; d++)
            entryOf(
              'e$d',
              DateTime.utc(year, month, d),
              EntryType.expense,
              100,
              'bank',
            ),
        ],
      );
      return Report.of(
        ReportPeriod(
          ReportSpan.month,
          DateTime.utc(year, month),
          DateTime.utc(year, month),
        ),
        entries: book.entries,
        reports: book.reportService,
        balances: book.balanceService,
        categories: book.categories,
        today: book.today,
      );
    }

    final later = DateTime.utc(2026, 11, 25);

    test('a past month of 31 days', () {
      // 100 a day: 3,100 × 7 / 31 = 700 (five "weeks" said 620).
      expect(month(2026, 10, 31, later).perStretch, 700);
    });

    test('a past month of 30 days', () {
      // 3,000 × 7 / 30 = 700 (five "weeks" said 600).
      expect(month(2026, 9, 30, later).perStretch, 700);
    });

    test('a February of 28 days', () {
      // 2,800 × 7 / 28 = 700.
      expect(month(2026, 2, 28, later).perStretch, 700);
    });

    test('this month, over the days up to today', () {
      // 25 days of 100 by 11/25: 2,500 × 7 / 25 = 700.
      expect(month(2026, 11, 25, later).perStretch, 700);
    });

    test('a month not begun', () {
      expect(month(2026, 12, 0, later).perStretch, 0);
    });
  });

  test('a category nothing was spent under has nothing', () {
    final (under, total) = Report.spentUnder(
      '沒有這類',
      ledger.entries,
      period,
      ledger.today,
      ledger.categories,
    );
    expect(under, isEmpty);
    expect(total, 0);
  });

  group('under a category, its subcategories included (D54)', () {
    Ledger family() => ledgerOf(
      today: DateTime.utc(2026, 9, 30),
      accounts: const [Account('bank', '銀行', AccountKind.bank, 100000)],
      categories: [
        Category('飲食', 'food', 0xFF111111),
        Category('早餐', 'food', 0xFF111111, parent: '飲食'),
        Category('交通', 'car', 0xFF222222),
        Category('其他', 'other', 0xFF333333),
      ],
      entries: [
        entryOf(
          'a',
          DateTime.utc(2026, 9, 1),
          EntryType.expense,
          100,
          'bank',
          category: '飲食',
        ),
        entryOf(
          'b',
          DateTime.utc(2026, 9, 2),
          EntryType.expense,
          50,
          'bank',
          category: '早餐',
        ),
        entryOf(
          'c',
          DateTime.utc(2026, 9, 3),
          EntryType.expense,
          80,
          'bank',
          category: '交通',
          parts: const [('交通', 60), ('早餐', 20)],
        ),
        entryOf(
          'd',
          DateTime.utc(2026, 9, 4),
          EntryType.expense,
          30,
          'bank',
          category: '其他',
        ),
      ],
    );
    final september = ReportPeriod.range(
      DateTime.utc(2026, 9, 1),
      DateTime.utc(2026, 9, 30),
    );

    test('the report counts a category with its subcategories', () {
      final l = family();
      final r = Report.of(
        september,
        entries: l.entries,
        reports: l.reportService,
        balances: l.balanceService,
        categories: l.categories,
        today: l.today,
      );
      // 飲食 100 + 早餐 50 + 20 = 170; 交通 60; 其他 30.
      expect(r.spending, {'飲食': 170, '交通': 60, '其他': 30});
      expect(r.names, ['飲食', '交通', '其他']);
      final (under, total) = Report.spentUnder(
        '飲食',
        l.entries,
        september,
        l.today,
        l.categories,
      );
      expect([for (final e in under) e.id], ['c', 'b', 'a']);
      expect(total, 170);
    });

    test('the smallest together are a block of their own, never the '
        'category called 其他 (D53)', () {
      final l = family();
      final r = Report.of(
        september,
        entries: l.entries,
        reports: l.reportService,
        balances: l.balanceService,
        categories: l.categories,
        today: l.today,
      );
      final blocks = r.blocks(1);
      expect(blocks.first, isA<CategoryShare>());
      final rest = blocks.last as RestShare;
      // 交通 60 + 其他 30 = 90, 其他 one of them, not the block.
      expect(rest.amount, 90);
      expect(rest.names, ['交通', '其他']);
      expect(r.blocks(3).whereType<RestShare>(), isEmpty);
    });
  });

  group('a refund of an earlier purchase (review 48 #1)', () {
    // 飲食 5,000 on 10/20, 1,000 of it refunded on 11/3; 交通 3,000 on
    // 11/4 and 購物 1,000 on 11/5. November: 交通 3,000, 購物 1,000,
    // 飲食 −1,000; spent 3,000 net.
    final book = ledgerOf(
      today: DateTime.utc(2026, 11, 25),
      entries: [
        entryOf(
          'o',
          DateTime.utc(2026, 10, 20),
          EntryType.expense,
          5000,
          'bank',
          category: '飲食',
        ),
        entryOf(
          'r',
          DateTime.utc(2026, 11, 3),
          EntryType.income,
          1000,
          'bank',
          category: '飲食',
          refundOf: 'o',
        ),
        entryOf(
          't',
          DateTime.utc(2026, 11, 4),
          EntryType.expense,
          3000,
          'bank',
          category: '交通',
        ),
        entryOf(
          's',
          DateTime.utc(2026, 11, 5),
          EntryType.expense,
          1000,
          'bank',
          category: '購物',
        ),
      ],
    );
    final r = Report.of(
      ReportPeriod.of(ReportSpan.month, DateTime.utc(2026, 11, 25)),
      entries: book.entries,
      reports: book.reportService,
      balances: book.balanceService,
      categories: book.categories,
      today: book.today,
    );

    test('takes the category below nothing out of the blocks, and lists '
        'it apart', () {
      expect(r.expense, 3000);
      expect(r.names, ['交通', '購物']);
      expect(r.refunded, ['飲食']);
      // 3,000 + 1,000.
      expect(r.spentOnBlocks, 4000);
    });

    test('the blocks, however many, add up to what the blocks spent', () {
      for (final count in [1, 2, 3]) {
        final blocks = r.blocks(count);
        expect(blocks.fold(0, (sum, b) => sum + b.amount), 4000);
        expect(blocks.every((b) => b.amount > 0), isTrue);
      }
    });
  });
}
