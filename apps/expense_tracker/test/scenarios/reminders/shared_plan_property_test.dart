import 'dart:math';

import 'package:ledger_budgets/ledger_budgets.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/reminders/model/reminder_settings.dart';
import 'package:expense_tracker/src/features/reminders/model/calendar_sync.dart';
import 'package:expense_tracker/src/features/reminders/model/budget_notices.dart';
import 'package:expense_tracker/src/features/reminders/model/reminder_alerts.dart';
import 'package:expense_tracker/src/features/reminders/model/reminders.dart';
import 'package:expense_tracker/src/features/reminders/ui/reminders_section.dart'
    show reminderBookOf;
import 'package:flutter_test/flutter_test.dart';

import '../../support/fuzz.dart';

/// What falls due is worked out once per change and day and shared by
/// the notifications' plan, their budget notices and the calendar
/// (review 113, R113-4). Over random books, saves and day turns (month
/// ends among them), what each is given is exactly what working it all
/// out afresh on every call gives: the plan, the tags still wanted, the
/// budget notices and the calendar's events.
///
/// Afresh is a book of the same ledger made new for each call, over a
/// budget service of its own made new with it (review 115, R115-2), so it
/// keeps nothing from one call to the next, whatever it is keyed on: as
/// before WP-u, when `dueReminders()` and `budgetCrossings` were worked
/// out on every call. Among the steps are those that change what the
/// budgets are kept by: undo, a category renamed or merged (and the merge
/// undone), a tag renamed back and forth, and the book reloaded.
void main() {
  const bank = Account('bank', '銀行', AccountKind.bank, 50000);
  const card = Account(
    'card',
    '信用卡',
    AccountKind.card,
    0,
    closingDay: 25,
    dueDay: 10,
  );
  final items = [
    Recurring(
      id: 'rent',
      name: '房租',
      amount: 12000,
      day: 31,
      account: 'bank',
      category: '居家',
      start: DateTime.utc(2025, 10, 31),
    ),
    Recurring(
      id: 'gym',
      name: '健身房',
      amount: 900,
      day: 1,
      account: 'card',
      category: '運動',
      unit: RepeatUnit.week,
      start: DateTime.utc(2025, 12, 1),
    ),
    Recurring(
      id: 'pay',
      name: '薪水',
      amount: 50000,
      day: 5,
      account: 'bank',
      category: '薪資',
      income: true,
      start: DateTime.utc(2025, 9, 5),
      auto: true,
    ),
    Recurring(
      id: 'ins',
      name: '保險',
      amount: 3000,
      day: 29,
      account: 'bank',
      category: '保險',
      every: 3,
      start: DateTime.utc(2025, 11, 29),
    ),
  ];
  const budgets = [
    Budget('飲食', 3000),
    Budget(allSpending, 20000, warning: 70),
    Budget('居家', 10000, carry: true),
    Budget('#旅行', 1000),
    Budget('交通', 500, warning: 90),
  ];
  const spending = ['飲食', '交通', '居家', '運動'];
  final categories = [
    for (final (i, name) in [...spending, '保險'].indexed)
      Category(name, 'other', 0xFF000000 + i, id: 'c$i'),
    Category('薪資', 'salary', 0xFF00FF00, id: 'c-pay', income: true),
  ];

  for (var seed = 0; seed < fuzzSeeds; seed++) {
    test('the shared plan is the plan worked out afresh ($seed)', () {
      final r = Random(seed);
      // Some days before a month's end, any month: February's and
      // December's among them.
      var day = DateTime.utc(2026, 1 + r.nextInt(12), 20 + r.nextInt(8));
      Ledger make([Ledger? kept]) => Ledger(
        today: day,
        clock: () => day,
        accounts: const [bank, card],
        categories: kept?.categories.all ?? categories,
        entries: kept?.entries.all ?? const [],
        holdings: const [],
        budgets: kept?.budgets.all ?? budgets,
        recurring: kept?.recurring.all ?? items,
      );
      final ledger = make();
      ReminderBook afresh() => ReminderBook(
        changes: ledger.watch(reminderTopics),
        clock: () => ledger.today,
        revision: () => 0,
        recurring: ledger.recurring,
        recurringService: ledger.recurringService,
        accounts: ledger.accounts,
        statementService: ledger.statementService,
        entries: ledger.entries,
        // Its own, not the ledger's kept one: nothing remembered.
        budgetService: BudgetService(ledger.budgetSpending),
        categories: ledger.categories,
        amountsHidden: () => ledger.amounts.hidden,
        usual: () => ledger.entryQueryService.usual().take(3).toList(),
      );
      final preferences = ReminderSettings()
        ..update(dueAlerts: true, dailyNudge: true, budgetAlerts: true);
      var n = 0;

      void same(String reason) {
        final shared = reminderBookOf(ledger);
        expect(identical(shared, reminderBookOf(ledger)), isTrue);
        final now = DateTime(day.year, day.month, day.day, r.nextInt(24));
        // In the order the notifier and the calendar ask, then again.
        noteBudgets(shared, preferences, now);
        for (var round = 0; round < 2; round++) {
          final plan = planFor(shared, preferences, now);
          final crossings = budgetCrossings(shared, preferences);
          final due = shared.dueReminders();
          final before = planFor(afresh(), preferences, now);
          expect(plan.sameAs(before), isTrue, reason: reason);
          expect(plan.wanted, before.wanted, reason: reason);
          expect(
            crossings,
            budgetCrossings(afresh(), preferences),
            reason: reason,
          );
          final amounts = r.nextBool();
          final events = [
            for (final d in due) CalendarEvent.of(d, amounts: amounts),
          ];
          final wanted = [
            for (final d in afresh().dueReminders())
              CalendarEvent.of(d, amounts: amounts),
          ];
          expect(events.length, wanted.length, reason: reason);
          for (var i = 0; i < events.length; i++) {
            expect(events[i].sameAs(wanted[i]), isTrue, reason: reason);
            expect(due[i].recurring, afresh().dueReminders()[i].recurring);
          }
        }
      }

      // The spending categories as they now are: renamed or merged away.
      List<String> named() => [
        for (final c in ledger.categories.forEntries(income: false)) c.name,
      ];
      Entry spend(DateTime on) {
        final names = named();
        return Entry(
          id: 'x${n++}',
          date: on,
          type: EntryType.expense,
          amount: 50 + r.nextInt(2500),
          account: r.nextBool() ? 'bank' : 'card',
          category: names[r.nextInt(names.length)],
          tags: [if (r.nextInt(4) == 0) r.nextBool() ? '旅行' : '旅遊'],
        );
      }

      // A change that can be taken back, checked as it left the book now
      // and then, and taken back half the time, as 復原 right after.
      void maybeUndo(Undo undo, String reason) {
        if (r.nextBool()) same('$reason, before its undo');
        if (r.nextBool()) undo();
      }

      for (var step = 0; step < 60; step++) {
        final reason = 'seed $seed step $step, $day';
        final ids = [for (final e in ledger.entries.all) e.id];
        final item = items[r.nextInt(items.length)];
        try {
          switch (r.nextInt(18)) {
            case 0 || 1 || 2:
              ledger.entryCommands.add(
                spend(day.subtract(Duration(days: r.nextInt(40)))),
              );
            case 3 when ids.isNotEmpty:
              ledger.entryCommands.remove(ids[r.nextInt(ids.length)]);
            case 4:
              ledger.entryCommands.add(
                Entry(
                  id: 'x${n++}',
                  date: day,
                  type: EntryType.transfer,
                  amount: 500 + r.nextInt(5000),
                  account: 'bank',
                  to: 'card',
                ),
              );
            case 5:
              ledger.recurringCommands.confirm(item);
            case 6:
              ledger.recurringCommands.bookDue();
            case 7:
              final open = ledger.recurringService.unpostedDates(
                item,
                from: day.subtract(const Duration(days: 30)),
                to: day.add(const Duration(days: 30)),
              );
              if (open.isNotEmpty) {
                ledger.recurringCommands.skip(
                  item,
                  open[r.nextInt(open.length)],
                );
              }
            case 8:
              final b = budgets[r.nextInt(budgets.length)];
              ledger.budgetCommands.setBudget(
                b.category,
                200 + r.nextInt(20000),
              );
            case 9:
              // The day turns, now and then over a month's end, and the
              // ledger is told of it or not yet.
              day = day.add(
                Duration(days: 1 + r.nextInt(r.nextBool() ? 3 : 12)),
              );
              if (r.nextBool()) ledger.checkDay();
            case 10:
              ledger.amounts.toggle();
            case 11 when r.nextInt(3) == 0:
              preferences.update(
                dueAlerts: r.nextInt(4) > 0,
                dailyNudge: r.nextBool(),
                budgetAlerts: r.nextInt(4) > 0,
              );
            case 12:
              // Spent today, as most saves are.
              ledger.entryCommands.add(spend(day));
            case 13:
              // An import: several at once, taken back or not.
              maybeUndo(
                ledger.entryCommands.addAll([
                  for (var i = 1 + r.nextInt(4); i > 0; i--)
                    spend(day.subtract(Duration(days: r.nextInt(20)))),
                ]),
                reason,
              );
            case 14:
              // A tag renamed, its budget with it, and back again.
              final (from, to) = r.nextBool() ? ('旅行', '旅遊') : ('旅遊', '旅行');
              maybeUndo(ledger.entryCommands.renameTag(from, to), reason);
            case 15:
              // A category renamed: its budget, entries and items follow.
              final names = named();
              final name = names[r.nextInt(names.length)];
              final c = ledger.category(name);
              final next = name.endsWith('2')
                  ? name.substring(0, name.length - 1)
                  : '${name}2';
              ledger.categoryCommands.updateCategory(
                name,
                c.copyWith(name: next),
              );
            case 16:
              // Two categories merged, budgets summed; the merge undone.
              final names = named();
              if (names.length < 2) break;
              final from = names.removeAt(r.nextInt(names.length));
              final into = names[r.nextInt(names.length)];
              if (ledger.categoryCommands.mergeCategory(from, into) case Merged(
                :final undo,
              )) {
                maybeUndo(undo, reason);
              }
            case 17 when r.nextInt(3) == 0:
              // Reloaded: the book's contents taken afresh, the same ledger
              // (and its shared book) kept.
              ledger.resetTo(make(ledger));
          }
        } on RecordRefused {
          // Refused, as the app would say.
        }
        // Not after every step: what was kept must not outlive a change
        // the book was not asked about.
        if (r.nextInt(3) > 0) same(reason);
      }
      same('seed $seed at the end');
    });
  }

  test('one book per ledger, its answers kept until the book or the day '
      'moves on', () {
    var day = DateTime.utc(2026, 3, 30);
    final ledger = Ledger(
      today: day,
      clock: () => day,
      accounts: const [bank, card],
      categories: const [],
      entries: const [],
      holdings: const [],
      budgets: budgets,
      recurring: items,
    );
    final book = reminderBookOf(ledger);
    final preferences = ReminderSettings()..update(budgetAlerts: true);
    final due = book.dueReminders();
    expect(identical(book.dueReminders(), due), isTrue);
    expect(() => due.add(due.first), throwsUnsupportedError);
    expect(identical(reminderBookOf(ledger).dueReminders(), due), isTrue);
    final crossings = budgetCrossings(book, preferences);
    expect(budgetCrossings(book, preferences), crossings);

    ledger.entryCommands.add(
      Entry(
        id: 'lunch',
        date: day,
        type: EntryType.expense,
        amount: 2800,
        account: 'bank',
        category: '飲食',
      ),
    );
    final saved = book.dueReminders();
    expect(identical(saved, due), isFalse);
    expect(budgetCrossings(book, preferences), isNot(crossings));

    day = DateTime.utc(2026, 4, 1);
    final turned = book.dueReminders();
    expect(identical(turned, saved), isFalse);
    // A new month: the lunch is last month's.
    expect(budgetCrossings(book, preferences), isEmpty);
    // Another ledger, another book.
    final other = Ledger(
      today: day,
      accounts: const [bank],
      categories: const [],
      entries: const [],
      holdings: const [],
      budgets: const [],
      recurring: const [],
    );
    expect(identical(reminderBookOf(other), book), isFalse);
    expect(reminderBookOf(other).dueReminders(), isEmpty);
  });
}
