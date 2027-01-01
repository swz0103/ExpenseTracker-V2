import 'package:core/app_core.dart';
import 'package:core/foundation_values.dart' show UtcInstant;
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/reminders/model/reminder_settings.dart';
import 'package:expense_tracker/src/core/time/app_clock.dart';
import 'package:expense_tracker/src/features/reminders/model/budget_notices.dart';
import 'package:expense_tracker/src/features/reminders/model/reminder_alerts.dart';
import 'package:expense_tracker/src/features/reminders/model/reminder_rules.dart';
import 'package:expense_tracker/src/features/reminders/ui/reminders_section.dart'
    show reminderBookOf;
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_budgets/ledger_budgets.dart';

/// The plan the phone is handed: what is due, from as far back as a due
/// date is still told to the horizon, and when it is handed again.
void main() {
  // Monday 2026-11-23.
  final today = DateTime.utc(2026, 11, 23);
  const bank = Account('bank', '銀行', AccountKind.bank, 50000);
  const card = Account(
    'card',
    '玉山卡',
    AccountKind.card,
    0,
    closingDay: 5,
    dueDay: 20,
  );

  Recurring monthly(String id, int day) => Recurring(
    id: id,
    name: id,
    amount: 300,
    day: day,
    account: 'bank',
    category: '其他',
    start: DateTime.utc(2026, 1, day),
  );

  Ledger book({
    List<Recurring> recurring = const [],
    List<Entry> entries = const [],
  }) => Ledger(
    today: today,
    accounts: const [bank, card],
    categories: [],
    entries: entries,
    holdings: const [],
    budgets: const [],
    recurring: recurring,
  );

  final due = ReminderSettings()..update(dueAlerts: true);

  group('what is due today or overdue is told when the plan is written', () {
    test('a day 3 days overdue is handed over (posted at once), with '
        'what fell due before it', () {
      final ledger = book(recurring: [monthly('gym', 20), monthly('rent', 17)]);
      final alerts = alertsFor(
        reminderBookOf(ledger),
        due,
        DateTime(2026, 11, 23, 10),
      );
      expect(
        [for (final a in alerts) (a.at, a.title, a.text)],
        [
          // Nov 20 8:00 is 3 days 2 hours ago: within 7 days. The rent
          // of Nov 17, still open, is told with it, once.
          (
            DateTime(2026, 11, 20, 8),
            '還有 2 件沒處理',
            '扣款：rent 300（11/17）\n扣款：gym 300（11/20）',
          ),
          (DateTime(2026, 12, 17, 8), '今天 1 件事', '扣款：rent 300'),
          (DateTime(2026, 12, 20, 8), '今天 1 件事', '扣款：gym 300'),
          // Nov 23 + 62 days is Jan 24: Jan 17 and 20 are within it.
          (DateTime(2027, 1, 17, 8), '今天 1 件事', '扣款：rent 300'),
          (DateTime(2027, 1, 20, 8), '今天 1 件事', '扣款：gym 300'),
        ],
      );
      expect(alerts.first.kind, ReminderKind.due);
    });

    test('overdue for 8 days and nothing since, it is past its 7 days of '
        'grace', () {
      // Nov 15 8:00 was 8 days 2 hours ago.
      final alerts = alertsFor(
        reminderBookOf(book(recurring: [monthly('rent', 15)])),
        due,
        DateTime(2026, 11, 23, 10),
      );
      expect(alerts.first.at, DateTime(2026, 12, 15, 8));
    });

    test('a card payment overdue and unpaid is told, its early warning '
        'is not', () {
      final ledger = book(
        entries: [
          Entry(
            id: 'shoes',
            date: DateTime.utc(2026, 10, 20),
            type: EntryType.expense,
            amount: 1000,
            account: 'card',
            category: '購物',
          ),
        ],
      );
      final alerts = alertsFor(
        reminderBookOf(ledger),
        due,
        DateTime(2026, 11, 23, 10),
      );
      // The statement closed on Nov 5 and was due on Nov 20 (a Friday);
      // its early warning, of Nov 18, is not told any more.
      expect(
        [for (final a in alerts) (a.at, a.kind, a.text)],
        [(DateTime(2026, 11, 20, 8), ReminderKind.due, '繳卡費：玉山卡 1,000（11/20）')],
      );
    });

    test('the nudge passed today is not told late', () {
      final nudge = ReminderSettings()..update(dailyNudge: true, nudgeHour: 9);
      final alerts = alertsFor(
        reminderBookOf(book()),
        nudge,
        DateTime(2026, 11, 23, 10),
      );
      expect(alerts.first.at, DateTime(2026, 11, 24, 9));
      expect(alerts.first.kind, ReminderKind.nudge);
    });
  });

  test('each alert has an id that stays from one plan to the next', () {
    final ledger = book(recurring: [monthly('gym', 20)]);
    List<String> ids(DateTime now) => [
      for (final a in alertsFor(reminderBookOf(ledger), due, now)) a.id,
    ];
    expect(
      ids(DateTime(2026, 11, 23, 10)).first,
      'due|due:2026-11-20|2026-11-20',
    );
    expect(ids(DateTime(2026, 11, 23, 10)), ids(DateTime(2026, 11, 23, 11)));
  });

  test('the plan holds one notice a morning, soonest first', () {
    final nudge = ReminderSettings()..update(dailyNudge: true, dueAlerts: true);
    final ledger = book(
      recurring: [
        for (var d = 1; d <= 28; d++) ...[monthly('a$d', d), monthly('b$d', d)],
      ],
    );
    final alerts = alertsFor(
      reminderBookOf(ledger),
      nudge,
      DateTime(2026, 11, 23, 7),
    );
    // One notice a morning whatever falls due, so the plan stays well
    // under its limit: one of the days gone by (Nov 22), the mornings of
    // Nov 23-28, Dec 1-28 and Jan 1-24 (Nov 23 + 62 days): 59; and 62
    // nudges.
    expect(alerts, hasLength(121));
    expect(alerts.length, lessThan(ReminderTiming.most));
    expect(alerts.first.at, DateTime(2026, 11, 22, 8));
    expect(
      [for (var i = 1; i < alerts.length; i++) alerts[i].at].indexed
          .every((a) => !a.$2.isBefore(alerts[a.$1].at)),
      isTrue,
    );
  });

  test('a plan is the same as another saying the same', () {
    final ledger = book(recurring: [monthly('gym', 20)]);
    final now = DateTime(2026, 11, 23, 10);
    final a = planFor(reminderBookOf(ledger), due, now);
    final b = planFor(reminderBookOf(ledger), due, now);
    expect(a.sameAs(b), isTrue);
    expect(a.sameAs(null), isFalse);
    final exact = ReminderSettings()
      ..update(dueAlerts: true, exactReminders: true);
    expect(a.sameAs(planFor(reminderBookOf(ledger), exact, now)), isFalse);
    expect(a.wanted, {'due:2026-11-20', 'due:2026-12-20', 'due:2027-01-20'});
  });

  group('Notifier', () {
    setUp(
      () => AppClock.use(FixedClock(UtcInstant(DateTime.utc(2026, 11, 23, 2)))),
    );
    tearDown(AppClock.reset);

    Ledger cardBook() => book(
      entries: [
        Entry(
          id: 'shoes',
          date: DateTime.utc(2026, 11, 10),
          type: EntryType.expense,
          amount: 1000,
          account: 'card',
          category: '購物',
        ),
      ],
    );

    test('paying a card plans again at once, without its notice', () async {
      // Spent Nov 10, after the Nov 5 closing: due on the statement that
      // closes Dec 5, so nothing is owed on the last one; one closed
      // statement, the one of Nov 5, owes nothing.
      final ledger = cardBook();
      final port = _Port();
      final notifier = Notifier(port, due)..follow(reminderBookOf(ledger));
      await notifier.idle;
      final before = port.plans.length;
      expect(before, 1);

      // A purchase of the last statement, due Nov 20, then paying it.
      ledger.entryCommands.add(
        Entry(
          id: 'old',
          date: DateTime.utc(2026, 11, 1),
          type: EntryType.expense,
          amount: 500,
          account: 'card',
          category: '購物',
        ),
      );
      await notifier.idle;
      expect(port.plans.length, before + 1);
      expect(port.plans.last.wanted, contains('due:2026-11-20'));

      ledger.entryCommands.add(
        Entry(
          id: 'pay',
          date: today,
          type: EntryType.transfer,
          amount: 500,
          account: 'bank',
          to: 'card',
          category: '',
        ),
      );
      await notifier.idle;
      expect(port.plans.length, before + 2);
      expect(port.plans.last.wanted, isNot(contains('due:2026-11-20')));
      notifier.stop();
    });

    test('a new closing price plans nothing again; a change '
        'that leaves the plan as it was is not handed over', () async {
      final ledger = cardBook();
      final port = _Port();
      final notifier = Notifier(port, due)..follow(reminderBookOf(ledger));
      await notifier.idle;
      expect(port.plans, hasLength(1));

      ledger.holdingCommands.setMarket(
        holdings: const [],
        moves: const {},
        rates: const {'USD': 32.0},
      );
      await notifier.idle;
      expect(port.plans, hasLength(1));

      // A coffee in cash: the book changed, what is due did not.
      ledger.entryCommands.add(
        Entry(
          id: 'coffee',
          date: today,
          type: EntryType.expense,
          amount: 65,
          account: 'bank',
          category: '飲食',
        ),
      );
      await notifier.idle;
      expect(port.plans, hasLength(1));
      notifier.stop();
    });
  });

  test('with 隱藏金額 on, what goes to the phone names no '
      'amount, and follows the switch', () {
    final ledger = Ledger(
      today: today,
      accounts: const [bank, card],
      categories: [],
      entries: [
        Entry(
          id: 'big',
          date: today,
          type: EntryType.expense,
          amount: 1200,
          account: 'bank',
          category: '其他',
        ),
      ],
      holdings: const [],
      budgets: const [Budget(allSpending, 1000)],
      recurring: [monthly('gym', 20)],
    );
    final reminders = reminderBookOf(ledger);
    var heard = 0;
    reminders.addListener(() => heard++);
    final prefs = ReminderSettings()
      ..update(dueAlerts: true, budgetAlerts: true);
    String first() =>
        alertsFor(reminders, prefs, DateTime(2026, 11, 23, 10)).first.text;
    expect(first(), '扣款：gym 300（11/20）');
    // November has 8 days left, the 23rd among them, as 預算管理 counts.
    expect(budgetCrossings(reminders, prefs).single.text, '超出 200，這個月還有 8 天');
    ledger.amounts.toggle();
    expect(heard, 1);
    expect(first(), '扣款：gym（11/20）');
    final over = budgetCrossings(reminders, prefs).single;
    expect(over.title, contains('本月總預算'));
    expect(over.text, '這個月還有 8 天');
  });

  test('投資買進 is told by the name 預算管理 gives it', () {
    final ledger = Ledger(
      today: today,
      accounts: const [bank, card],
      categories: [],
      entries: [
        Entry(
          id: 'buy',
          date: today,
          type: EntryType.buy,
          amount: 9000,
          fee: 12,
          account: 'bank',
          holding: '2330',
          shares: 10,
        ),
      ],
      holdings: const [],
      budgets: const [Budget(allInvesting, 9000)],
      recurring: const [],
    );
    final prefs = ReminderSettings()..update(budgetAlerts: true);
    final told = budgetCrossings(reminderBookOf(ledger), prefs).single;
    expect(told.title, '「投資買進」預算已超支');
    expect(told.text, startsWith('超出 12，'));
  });

  test('a budget notification says over or near exactly '
      'when budgetStatus does, on either side of each line', () {
    // 1,000 allowed, warning at 70, 80 and 100%: spent on each line and
    // one either side of it.
    for (final warning in [70, 80, 100]) {
      for (final spent in [0, 699, 700, 701, 799, 800, 801, 999, 1000, 1001]) {
        final ledger = Ledger(
          today: today,
          accounts: const [bank, card],
          categories: [],
          entries: [
            if (spent > 0)
              Entry(
                id: 'spent',
                date: today,
                type: EntryType.expense,
                amount: spent,
                account: 'bank',
                category: '其他',
              ),
          ],
          holdings: const [],
          budgets: [Budget(allSpending, 1000, warning: warning)],
          recurring: const [],
        );
        final prefs = ReminderSettings()..update(budgetAlerts: true);
        final told = budgetCrossings(reminderBookOf(ledger), prefs);
        final reason = '$spent of 1,000, warning at $warning%';
        switch (budgetStatus(
          spent: spent,
          limit: 1000,
          warningPercent: warning,
        )) {
          case BudgetOver():
            expect(told.single.key, endsWith('|over'), reason: reason);
          case BudgetNear():
            expect(told.single.key, endsWith('|$warning'), reason: reason);
          case BudgetWithin():
            expect(told, isEmpty, reason: reason);
        }
      }
    }
  });
}

/// The phone's notifications, keeping each plan handed over.
final class _Port implements NotifyPort {
  final plans = <ReminderPlan>[];

  @override
  Future<bool> access() async => true;

  @override
  Future<void> schedule(ReminderPlan plan) async => plans.add(plan);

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
