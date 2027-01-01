import 'package:test/test.dart';
import 'package:ledger_entries/model/budget.dart';

void main() {
  final october = DateTime.utc(2026, 10);

  test('a budget counts from the month of its since on, every month when '
      'not known', () {
    final b = Budget('飲食', 1000, since: DateTime.utc(2026, 10, 1));
    expect(b.countsIn(2026, 9), isFalse);
    expect(b.countsIn(2026, 10), isTrue);
    expect(b.countsIn(2027, 1), isTrue);
    expect(const Budget('飲食', 1000).countsIn(1990, 1), isTrue);
  });

  test("each month's limit is the one it had then", () {
    final b = Budget(
      '飲食',
      3000,
      earlier: [
        BudgetStep(DateTime.utc(2026, 8), 1000),
        BudgetStep(october, 2000),
      ],
    );
    expect(
      [
        for (final m in [7, 8, 9, 10]) b.limitIn(2026, m),
      ],
      [1000, 2000, 2000, 3000],
    );
  });

  test('a budget is #tag, the total, or a category', () {
    expect(const Budget('#旅行', 1).tag, '旅行');
    expect(const Budget(allSpending, 1).tag, isNull);
    expect(const Budget(allInvesting, 1).tag, isNull);
    expect(const Budget('飲食', 1).tag, isNull);
  });

  test('the warning choices are one list; a stored share joins it in '
      'order', () {
    expect(Budget.warningChoices, [70, 80, 90, 100]);
    expect(const Budget('a', 1).warning, Budget.defaultWarning);
    expect(Budget.warningChoicesWith(80), same(Budget.warningChoices));
    expect(Budget.warningChoicesWith(75), [70, 75, 80, 90, 100]);
    expect(Budget.warningChoicesWith(5), [5, 70, 80, 90, 100]);
  });

  test('renamed keeps everything but the name', () {
    final b = Budget(
      '交通',
      1000,
      warning: 90,
      carry: true,
      since: october,
      earlier: [BudgetStep(october, 500)],
    );
    final r = b.renamed('飲食');
    expect(
      (r.category, r.limit, r.warning, r.carry, r.since),
      ('飲食', 1000, 90, true, october),
    );
    expect(r.earlier, [BudgetStep(october, 500)]);
  });

  group('two budgets merged', () {
    final kept = Budget(
      '飲食',
      2000,
      warning: 90,
      since: DateTime.utc(2026, 6),
      earlier: [BudgetStep(DateTime.utc(2026, 8), 1500)],
    );
    final from = Budget('交通', 1000, carry: true, since: october);

    test('each month allows the two limits of then', () {
      final m = kept.mergedWith(from, within: false);
      expect(
        (m.category, m.limit, m.warning, m.carry),
        ('飲食', 3000, 90, false),
      );
      expect(m.since, DateTime.utc(2026, 6));
      // June and July 1,500; August and September 2,000; October on both.
      expect(
        [
          for (final month in [6, 7, 8, 9, 10]) m.limitIn(2026, month),
        ],
        [1500, 1500, 2000, 2000, 3000],
      );
    });

    test('merged under it, the kept limits and start stand', () {
      final m = kept.mergedWith(from, within: true);
      expect(m.limit, 2000);
      expect(m.earlier, kept.earlier);
      expect(m.since, kept.since);
      // A child that began earlier does not move the parent's start back.
      final parent = Budget(
        '飲食',
        5000,
        carry: true,
        since: DateTime.utc(2026, 12),
      );
      final child = Budget('早餐', 1000, since: DateTime.utc(2026, 6));
      final merged = parent.mergedWith(child, within: true);
      expect((merged.since, merged.limit), (DateTime.utc(2026, 12), 5000));
      expect(merged.countsIn(2026, 8), isFalse);
    });

    test('a start not known counts from the first month', () {
      final m = const Budget('飲食', 100).mergedWith(from, within: false);
      expect(m.since, isNull);
      expect(m.limitIn(2026, 1), 100);
      expect(m.limitIn(2026, 10), 1100);
    });

    test('steps no different from the next are left out', () {
      final a = Budget('a', 100, since: DateTime.utc(2026, 1));
      final b = Budget(
        'b',
        100,
        since: DateTime.utc(2026, 1),
        earlier: [BudgetStep(DateTime.utc(2026, 3), 100)],
      );
      expect(a.mergedWith(b, within: false).earlier, isEmpty);
    });
  });

  test('a step is equal to one with the same month and limit', () {
    expect(BudgetStep(october, 1), BudgetStep(october, 1));
    expect(BudgetStep(october, 1), isNot(BudgetStep(october, 2)));
    expect(
      BudgetStep(october, 1).hashCode,
      BudgetStep(DateTime.utc(2026, 10), 1).hashCode,
    );
  });

  test('a carry holds for the months from its last turn on, the other way '
      'round before it', () {
    final b = Budget(
      '飲食',
      1000,
      carry: true,
      carryTurns: [
        for (final month in [3, 6, 9]) DateTime.utc(2026, month),
      ],
    );
    expect(
      [
        for (final month in [2, 3, 5, 6, 8, 9, 12]) b.carriesIn(2026, month),
      ],
      [false, true, true, false, false, true, true],
    );
    // Never turned: for every month.
    expect(const Budget('飲食', 1, carry: true).carriesIn(1990, 1), isTrue);
    const whole = Budget(allSpending, 1, investing: true);
    expect(whole.renamed('餐飲').investing, isTrue);
    expect(whole.mergedWith(b, within: false).investing, isTrue);
    expect(b.mergedWith(whole, within: false).investing, isFalse);
    expect(b.renamed('餐飲').carryTurns, b.carryTurns);
    expect(
      b.mergedWith(const Budget('零食', 1), within: false).carryTurns,
      b.carryTurns,
    );
  });
}
