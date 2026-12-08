import 'package:expense_tracker/src/core/ledger/persistence/ledger_data_source.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/reminders/model/reminder_settings.dart';
import 'package:expense_tracker/src/features/reminders/model/reminder_alerts.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:expense_tracker/src/features/reminders/ui/reminders_section.dart'
    show reminderBookOf;

/// Keeps nothing.
final class _Nowhere implements LedgerDataSource {
  @override
  Future<void> keep(WriteBatch batch) async {}

  @override
  Future<Ledger> load() => throw UnimplementedError();
}

/// Notifications in memory.
final class _Port implements NotifyPort {
  final posted = <Alert>[];

  /// Throws on every post after this many, while set.
  int? failAfter;

  @override
  Future<bool> access() async => true;

  @override
  Future<void> schedule(ReminderPlan plan) async {}

  @override
  Future<void> test({required bool exact}) async {}

  @override
  Future<void> post(Alert alert, int id) async {
    if (failAfter case final n? when posted.length >= n) {
      throw StateError('the phone refused');
    }
    posted.add(alert);
  }

  @override
  Future<ReminderStatus> status() async =>
      (notifications: true, exact: true, battery: true);

  @override
  Future<void> openExactSettings() async {}

  @override
  Future<void> openBatterySettings() async {}
}

void main() {
  final day = DateTime.utc(2026, 10, 20);

  Ledger book() => Ledger(
    today: day,
    accounts: const [Account('cash', '現金', AccountKind.cash, 50000)],
    categories: [Category('飲食', 'food', 0xFF5C9A83)],
    entries: const [],
    holdings: const [],
    budgets: const [Budget('飲食', 1000)],
    recurring: const [],
    dataSource: _Nowhere(),
  );

  Entry spend(String id, int amount) => Entry(
    id: id,
    date: day,
    type: EntryType.expense,
    amount: amount,
    account: 'cash',
    category: '飲食',
  );

  test('a budget warns once at its share and once when used up', () async {
    final ledger = book();
    final preferences = ReminderSettings()..update(budgetAlerts: true);
    final port = _Port();
    final notifier = Notifier(port, preferences);

    ledger.entryCommands.add(spend('a', 700));
    await notifier.postBudgets(reminderBookOf(ledger));
    expect(port.posted, isEmpty);

    ledger.entryCommands.add(spend('b', 150));
    await notifier.postBudgets(reminderBookOf(ledger));
    expect([for (final a in port.posted) a.title], ['「飲食」預算已用 85%']);
    expect(port.posted.single.text, '還剩 150');
    // The budget by an id, never its name (review 34), under this
    // install's salt (R37): another install's tag for 飲食 is another.
    final tag = port.posted.single.tag;
    expect(tag, matches(RegExp(r'^budget:[0-9a-f-]{36}$')));
    final elsewhere = ReminderSettings()..update(budgetAlerts: true);
    expect(
      budgetCrossings(reminderBookOf(ledger), elsewhere).single.tag,
      isNot(tag),
    );
    // Not again while it stays there.
    ledger.entryCommands.add(spend('c', 50));
    await notifier.postBudgets(reminderBookOf(ledger));
    expect(port.posted, hasLength(1));
    expect(wantedTags(reminderBookOf(ledger), preferences), contains(tag));

    ledger.entryCommands.add(spend('d', 200));
    await notifier.postBudgets(reminderBookOf(ledger));
    expect(port.posted.last.title, '「飲食」預算已超支');
    expect(port.posted.last.text, '已用 1,100，超出 100');
    await notifier.postBudgets(reminderBookOf(ledger));
    expect(port.posted, hasLength(2));
  });

  test('none when budget notifications are off', () {
    final ledger = book()..entryCommands.add(spend('a', 2000));
    final preferences = ReminderSettings()..update(budgetAlerts: false);
    expect(budgetCrossings(reminderBookOf(ledger), preferences), isEmpty);
  });

  test('a budget whose category is renamed is the same budget: its notice '
      'is not posted again (review 41 #5)', () async {
    final ledger = book();
    final preferences = ReminderSettings()..update(budgetAlerts: true);
    final port = _Port();
    final notifier = Notifier(port, preferences);
    // 900 of 1,000: 90%, past the warning at 80%.
    ledger.entryCommands.add(spend('a', 900));
    await notifier.postBudgets(reminderBookOf(ledger));
    expect(port.posted, hasLength(1));

    ledger.categoryCommands.updateCategory(
      '飲食',
      ledger.category('飲食').copyWith(name: '餐飲'),
    );
    expect(ledger.budgets.all.single.category, '餐飲');
    await notifier.postBudgets(reminderBookOf(ledger));
    expect(port.posted, hasLength(1));
  });

  test('a notice written down by the budget\'s name, as before review 41, '
      'is not posted again', () async {
    final ledger = book()..entryCommands.add(spend('a', 900));
    final preferences = ReminderSettings()
      ..update(budgetAlerts: true)
      ..budgetAlertedSet({'2026-10|飲食|80'});
    final port = _Port();
    await Notifier(port, preferences).postBudgets(reminderBookOf(ledger));
    expect(port.posted, isEmpty);
  });

  test('a post that fails part way does not post the earlier ones again '
      '(review 41 #5)', () async {
    final ledger = Ledger(
      today: day,
      accounts: const [Account('cash', '現金', AccountKind.cash, 50000)],
      categories: [
        Category('飲食', 'food', 0xFF5C9A83),
        Category('交通', 'travel', 0xFF5B8DB0),
      ],
      entries: [
        spend('a', 900),
        Entry(
          id: 'b',
          date: day,
          type: EntryType.expense,
          amount: 900,
          account: 'cash',
          category: '交通',
        ),
      ],
      holdings: const [],
      // Both 90% used: two notices to post.
      budgets: const [Budget('飲食', 1000), Budget('交通', 1000)],
      recurring: const [],
      dataSource: _Nowhere(),
    );
    final preferences = ReminderSettings()..update(budgetAlerts: true);
    final port = _Port()..failAfter = 1;
    final notifier = Notifier(port, preferences);
    await expectLater(
      notifier.postBudgets(reminderBookOf(ledger)),
      throwsA(isA<StateError>()),
    );
    expect(port.posted, hasLength(1));
    final first = port.posted.single.title;

    port.failAfter = null;
    await notifier.postBudgets(reminderBookOf(ledger));
    expect(port.posted, hasLength(2));
    expect(port.posted.last.title, isNot(first));
  });
}
