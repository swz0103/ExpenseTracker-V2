import 'package:core/app_core.dart' show FixedClock;
import 'package:core/foundation_values.dart' show UtcInstant;
import 'package:expense_tracker/src/core/ledger/persistence/ledger_data_source.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/platform/quick_action.dart';
import 'package:expense_tracker/src/core/time/app_clock.dart';
import 'package:expense_tracker/src/features/reminders/model/budget_notices.dart';
import 'package:expense_tracker/src/features/reminders/model/reminder_settings.dart';
import 'package:expense_tracker/src/features/reminders/model/reminder_alerts.dart';
import 'package:expense_tracker/src/features/reminders/model/reminder_rules.dart';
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

/// The phone, posting each notification of a plan once, by its id
/// (`Reminders.kt`), those of budgets only.
final class _Port implements NotifyPort {
  final posted = <Alert>[];

  /// The tags the last plan still wants.
  var wanted = <String>{};

  /// Whether it refuses the plans it is handed.
  var refuses = false;

  @override
  Future<bool> access() async => true;

  @override
  Future<void> schedule(ReminderPlan plan) async {
    if (refuses) throw StateError('the phone refused');
    wanted = plan.wanted;
    final ids = {for (final a in posted) a.id};
    posted.addAll([
      for (final a in plan.alerts)
        if (a.kind == ReminderKind.budget && ids.add(a.id)) a,
    ]);
  }

  @override
  Future<void> test({required bool exact}) async {}

  @override
  Future<ReminderStatus> status() async =>
      (notifications: true, exact: true, battery: true);

  @override
  Future<void> openExactSettings() async {}

  @override
  Future<void> openBatterySettings() async {}
}

/// Budgets past their warning share or used up: told once, in the plan.
void main() {
  final day = DateTime.utc(2026, 10, 20);

  /// The clock at [hour] o'clock UTC on the 20th, [days] later.
  void at(int hour, {int days = 0}) => AppClock.use(
    FixedClock(UtcInstant(DateTime.utc(2026, 10, 20 + days, hour))),
  );
  setUp(() => at(4));
  tearDown(AppClock.reset);

  Ledger book({
    List<Budget> budgets = const [Budget('飲食', 1000)],
    List<Entry> entries = const [],
  }) => Ledger(
    today: day,
    accounts: const [Account('cash', '現金', AccountKind.cash, 50000)],
    categories: [
      Category('飲食', 'food', 0xFF5C9A83),
      Category('交通', 'travel', 0xFF5B8DB0),
    ],
    entries: entries,
    holdings: const [],
    budgets: budgets,
    recurring: const [],
    dataSource: _Nowhere(),
  );

  Entry spend(String id, int amount, {String category = '飲食'}) => Entry(
    id: id,
    date: day,
    type: EntryType.expense,
    amount: amount,
    account: 'cash',
    category: category,
  );

  ReminderSettings chosen() => ReminderSettings()..update(budgetAlerts: true);

  /// A notifier following [ledger], and what the phone posted.
  Future<(Notifier, _Port)> following(
    Ledger ledger,
    ReminderSettings preferences,
  ) async {
    final port = _Port();
    final notifier = Notifier(port, preferences)
      ..follow(reminderBookOf(ledger));
    addTearDown(notifier.stop);
    await notifier.idle;
    return (notifier, port);
  }

  test('a budget warns once at its share and once when used up', () async {
    final ledger = book();
    final preferences = chosen();
    final (notifier, port) = await following(ledger, preferences);

    ledger.entryCommands.add(spend('a', 700));
    await notifier.idle;
    expect(port.posted, isEmpty);

    ledger.entryCommands.add(spend('b', 150));
    await notifier.idle;
    final near = port.posted.single;
    expect(near.title, '「飲食」預算已用 85%');
    // October has 12 days left, the 20th among them.
    expect(near.text, '還剩 150，這個月還有 12 天');
    expect(near.quick, QuickAction.budgets);
    expect([for (final a in near.actions) a.label], ['看預算']);
    // The budget by an id, never its name (review 34), under this
    // install's salt (R37): another install's tag for 飲食 is another.
    final tag = near.tag;
    expect(tag, matches(RegExp(r'^budget:[0-9a-f-]{36}$')));
    expect(
      budgetCrossings(reminderBookOf(ledger), chosen()).single.tag,
      isNot(tag),
    );
    // Not again while it stays there.
    ledger.entryCommands.add(spend('c', 50));
    await notifier.idle;
    expect(port.posted, hasLength(1));
    expect(port.wanted, contains(tag));

    ledger.entryCommands.add(spend('d', 200));
    await notifier.idle;
    // The same day and the same budget, another notice.
    expect(port.posted, hasLength(2));
    expect(port.posted.last.title, '「飲食」預算已超支');
    expect(port.posted.last.text, '超出 100，這個月還有 12 天');
    expect(port.posted.last.tag, tag);
    ledger.entryCommands.add(spend('e', 10));
    await notifier.idle;
    expect(port.posted, hasLength(2));
  });

  test('its notice is of when it was seen, and stays in the plan until its '
      'grace is over: one seen in the quiet hours waits there for the '
      'morning', () async {
    final ledger = book(entries: [spend('a', 900)]);
    final preferences = chosen();
    final reminders = reminderBookOf(ledger);
    final seen = DateTime(2026, 10, 20, 23);
    List<Alert> planned(DateTime now) {
      noteBudgets(reminders, preferences, now);
      return planFor(reminders, preferences, now).alerts;
    }

    expect(planned(seen).single.at, seen);
    // Opened again before the morning, and after it.
    expect(planned(seen.add(const Duration(hours: 9))).single.at, seen);
    expect(planned(seen.add(const Duration(hours: 13))), isEmpty);
    expect(preferences.budgetTold, isEmpty);
    expect(preferences.budgetAlerted, hasLength(1));
    // Its notice, still showing, still applies.
    expect(
      planFor(reminders, preferences, seen).wanted,
      contains(budgetCrossings(reminders, preferences).single.tag),
    );
  });

  test('none when budget notifications are off', () {
    final ledger = book()..entryCommands.add(spend('a', 2000));
    final preferences = ReminderSettings()..update(budgetAlerts: false);
    final reminders = reminderBookOf(ledger);
    expect(budgetCrossings(reminders, preferences), isEmpty);
    noteBudgets(reminders, preferences, AppClock.now());
    expect(budgetNotices(reminders, preferences), isEmpty);
  });

  test('a budget whose category is renamed is the same budget: its notice '
      'is not posted again (review 41 #5)', () async {
    final ledger = book();
    final (notifier, port) = await following(ledger, chosen());
    // 900 of 1,000: 90%, past the warning at 80%.
    ledger.entryCommands.add(spend('a', 900));
    await notifier.idle;
    expect(port.posted, hasLength(1));

    // The next day, the first notice's id is of another day.
    at(4, days: 1);
    ledger.categoryCommands.updateCategory(
      '飲食',
      ledger.category('飲食').copyWith(name: '餐飲'),
    );
    expect(ledger.budgets.all.single.category, '餐飲');
    await notifier.idle;
    expect(port.posted, hasLength(1));
  });

  test('a notice written down by the budget\'s name, as before review 41, '
      'is not posted again', () async {
    final ledger = book(entries: [spend('a', 900)]);
    final preferences = chosen()..budgetsTold({'2026-10|飲食|80'}, const {});
    final (_, port) = await following(ledger, preferences);
    expect(port.posted, isEmpty);
  });

  test('a plan the phone did not take is handed over again, each notice '
      'once', () async {
    final ledger = book(
      // Both 90% used: two notices to post.
      budgets: const [Budget('飲食', 1000), Budget('交通', 1000)],
      entries: [
        spend('a', 900),
        spend('b', 900, category: '交通'),
      ],
    );
    final preferences = chosen();
    final port = _Port()..refuses = true;
    final notifier = Notifier(port, preferences)
      ..follow(reminderBookOf(ledger));
    addTearDown(notifier.stop);
    await notifier.idle;
    expect(port.posted, isEmpty);

    port.refuses = false;
    ledger.entryCommands.add(spend('c', 1));
    await notifier.idle;
    expect([
      for (final a in port.posted) a.title,
    ], unorderedEquals(['「飲食」預算已用 90%', '「交通」預算已用 90%']));
  });

  test('a new month begins afresh', () {
    final preferences = chosen()
      ..budgetsTold(
        {'2026-9|飲食|80'},
        {'2026-9|飲食|80': DateTime(2026, 9, 30, 23)},
      );
    noteBudgets(
      reminderBookOf(book(entries: [spend('a', 900)])),
      preferences,
      DateTime(2026, 10, 1, 7),
    );
    expect(preferences.budgetAlerted.single, startsWith('2026-10|'));
    expect(preferences.budgetTold.keys.single, startsWith('2026-10|'));
  });
}
