import 'package:expense_tracker/src/core/platform/quick_action.dart';
import 'package:expense_tracker/src/features/reminders/model/alert.dart';
import 'package:expense_tracker/src/features/reminders/model/reminder_rules.dart';
import 'package:flutter_test/flutter_test.dart';

/// When two notices are the same, so the phone is not told again.
void main() {
  final day = DateTime.utc(2026, 11, 20);
  Alert alert({
    String title = '今天 1 件事',
    String level = '',
    List<AlertAction> actions = const [],
  }) => Alert(
    DateTime(2026, 11, 20, 8),
    title,
    '扣款：房租 12,000',
    kind: ReminderKind.due,
    tag: 'due:2026-11-20',
    level: level,
    actions: actions,
  );
  RecordAgain record({String entry = 'e1', String done = '好了'}) => RecordAgain(
    '記',
    entry: entry,
    day: day,
    done: done,
    doneText: '',
    undo: '復原',
  );

  test('its id is its kind, what it is about and its day, and its level', () {
    expect(alert().id, 'due|due:2026-11-20|2026-11-20');
    expect(alert(level: 'over').id, 'due|due:2026-11-20|2026-11-20|over');
    // Worded another way it is the same notice.
    expect(alert(title: '今天 2 件事').id, alert().id);
  });

  test('two that say and do the same are the same', () {
    List<AlertAction> actions() => [
      BookItems('全部入帳', [('rent', day)]),
      const OpenApp('看一下', QuickAction.budgets),
      record(),
    ];
    expect(alert(actions: actions()).sameAs(alert(actions: actions())), isTrue);
  });

  test('one word, one item or one place else and they are not', () {
    final all = [
      alert(),
      alert(title: '今天 2 件事'),
      alert(level: 'over'),
      alert(
        actions: [
          BookItems('全部入帳', [('rent', day)]),
        ],
      ),
      alert(
        actions: [
          BookItems('全部入帳', [('gym', day)]),
        ],
      ),
      alert(
        actions: [
          BookItems('全部入帳', [('rent', day.add(const Duration(days: 1)))]),
        ],
      ),
      alert(actions: const [OpenApp('看一下')]),
      alert(actions: const [OpenApp('看一下', QuickAction.budgets)]),
      alert(actions: [record()]),
      alert(actions: [record(entry: 'e2')]),
      alert(actions: [record(done: '記好了')]),
    ];
    for (final (i, a) in all.indexed) {
      for (final (j, b) in all.indexed) {
        expect(a.sameAs(b), i == j, reason: '$i and $j');
      }
    }
  });
}
