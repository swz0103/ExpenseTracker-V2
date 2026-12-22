import 'package:core/time/utc_days.dart' show monthEnd;
import 'package:expense_tracker/src/core/ledger/services/worth_trend.dart';
import 'package:expense_tracker/src/features/accounts/model/milestones.dart';
import 'package:flutter_test/flutter_test.dart';

/// The net worth at the end of each month of 2026 from January on, the
/// last [values] on 20 October or its month's end before.
List<WorthPoint> history(List<int> values) => [
  for (final (i, value) in values.indexed)
    (day: monthEnd(2026, i + 1), value: value),
];

void main() {
  Milestones of(List<int> values, {int step = 100000, WorthPace? pace}) =>
      Milestones.of(step: step, history: history(values), pace: pace);

  /// Each mark passed: its level, and the month's number or null.
  List<(int, int?)> passed(Milestones m) => [
    for (final r in m.reached) (r.level, r.month?.month),
  ];

  test('the last two passed with the month each was first reached in, the '
      'next and the one after', () {
    final m = of([150000, 210000, 190000, 320000, 460000]);
    expect(passed(m), [(300000, 4), (400000, 5)]);
    expect((m.next, m.later, m.gap), (500000, 600000, 40000));
    // Reached in February, lost in March: February still.
    expect(passed(of([150000, 210000, 190000, 260000])), [
      (100000, null),
      (200000, 2),
    ]);
  });

  test('a net worth on a whole step has reached it', () {
    final m = of([90000, 200000]);
    expect(passed(m), [(100000, 2), (200000, 2)]);
    expect((m.next, m.gap), (300000, 100000));
  });

  test('one the book started above has no month, and none before it', () {
    expect(passed(of([450000, 460000])), [(400000, null)]);
    expect(passed(of([450000, 510000])), [(400000, null), (500000, 2)]);
  });

  test('nothing passed yet: only what is ahead', () {
    final m = of([0, 20000]);
    expect(m.reached, isEmpty);
    expect((m.next, m.gap), (100000, 80000));
  });

  test('a book that owes more than it holds has a next one as well', () {
    final m = of([-300001, -250000]);
    expect(passed(m), [(-300000, 2)]);
    expect((m.next, m.gap), (-200000, 50000));
    // Out of debt is a mark once it was in it.
    expect(passed(of([-150000, 30000])), [(-100000, 2), (0, 2)]);
  });

  test('about how long: in months, too far, no growth, or too young to '
      'say', () {
    Milestones at(WorthPace? pace) => of([150000, 170000], pace: pace);
    final soon = at(const WorthPace(months: 12, change: 120000));
    expect(soon.outlook, MilestoneOutlook.months);
    expect((soon.months, soon.estimate), (3, DateTime.utc(2026, 5)));
    final far = at(const WorthPace(months: 12, change: 1200));
    expect(
      (far.outlook, far.months, far.estimate),
      (MilestoneOutlook.far, 300, null),
    );
    for (final change in [0, -5000, 3]) {
      final still = at(WorthPace(months: 12, change: change));
      expect((still.outlook, still.months), (MilestoneOutlook.still, null));
    }
    expect(at(null).outlook, MilestoneOutlook.young);
  });

  test('a step typed by hand is held to whole 萬, at least one', () {
    expect(Milestones.stepOf(800000), 800000);
    expect(Milestones.stepOf(123456), 120000);
    expect(Milestones.stepOf(125000), 130000);
    expect(Milestones.stepOf(0), 10000);
    for (final step in Milestones.steps) {
      expect(Milestones.stepOf(step), step);
    }
  });
}
