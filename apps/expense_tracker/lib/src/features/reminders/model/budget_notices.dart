import 'package:core/foundation_values.dart' show Currency, NameId, NameSalt;
import 'package:core/time/month_arithmetic.dart' show daysInMonth;
import 'package:design/display/amount.dart';
import 'package:flutter/foundation.dart' show mapEquals, setEquals;
import 'package:ledger_budgets/ledger_budgets.dart';

import '../../../core/ledger/ledger.dart';
import '../../../core/messages/amount_messages.dart' show usedShare;
import '../../../core/messages/reminder_messages.dart';
import '../../../core/platform/quick_action.dart';
import 'alert.dart';
import 'reminder_rules.dart';
import 'reminder_settings.dart';
import 'reminders.dart';

/// The tag of the notice of the budget on [category] (a category's name,
/// a `#` and a tag, or all spending): an id that does not say it, made
/// under this install's [salt] so it cannot be matched by guessing.
String budgetTag(String category, NameSalt salt) =>
    'budget:${NameId.of(category, salt)}';

/// A budget past its warning share, or used up, this month. `key` names
/// the month, the budget by what it is kept under ([budgetIdOf]) and the
/// level; `named` is the key as it was written by older versions, by the
/// budget's name, still read so a notice posted then is not posted again.
/// `level` tells the notice of a budget near its end from the one of it
/// used up, on the same day.
typedef BudgetCrossing = ({
  String key,
  String named,
  String tag,
  String level,
  String title,
  String text,
});

/// What [b] is known by for good: its category's id, which a rename keeps;
/// all spending, buying shares and a `#` tag budget by their names, as the
/// book keeps them.
String budgetIdOf(ReminderBook book, Budget b) {
  if (b.category == allSpending ||
      b.category == allInvesting ||
      b.tag != null) {
    return b.category;
  }
  final id = book.categories.byName(b.category).id;
  return id.isEmpty ? b.category : id;
}

/// The month [day] is in, as the keys of [BudgetCrossing] begin.
String _monthKey(DateTime day) => '${day.year}-${day.month}|';

/// The budgets past their warning share (or used up) this month, each as
/// the notification to post once: its key names the month, budget and
/// level, so the warning and the used up notice come once
/// each. None when budget notifications are off. What each budget allows
/// and has spent is worked out once per change and day ([_budgetsUsed]),
/// shared by the plan's notices and its wanted tags.
List<BudgetCrossing> budgetCrossings(
  ReminderBook book,
  ReminderSettings preferences,
) {
  if (!preferences.budgetAlerts) return const [];
  final today = book.today;
  final month = _monthKey(today);
  final left = ReminderMessages.daysLeft(
    // Today among them, as 預算管理 counts.
    daysInMonth(today.year, today.month) - today.day + 1,
  );
  final found = <BudgetCrossing>[];
  for (final (:budget, :allowed, :spent, :id) in _budgetsUsed(book)) {
    final share = percent(spent, allowed);
    final name = ReminderMessages.budgetOf(
      budget.category == allSpending
          ? null
          : BudgetWords.nameOf(budget.category),
    );
    // The tag Android keeps names the budget by an id, never its name.
    final tag = budgetTag(budget.category, preferences.noticeSalt);
    // Over or near as every screen says it (budgetStatus), not a second
    // copy of its lines.
    switch (budgetStatus(
      spent: spent,
      limit: allowed,
      warningPercent: budget.warning,
    )) {
      case BudgetOver(:final by):
        found.add((
          key: '$month$id|over',
          named: '$month${budget.category}|over',
          tag: tag,
          level: 'over',
          title: ReminderMessages.usedUp(name),
          text: ReminderMessages.budgetOver(
            book.amountsHidden ? null : amountIn(by, Currency.ntd),
            left,
          ),
        ));
      case BudgetNear(left: final rest):
        found.add((
          key: '$month$id|${budget.warning}',
          named: '$month${budget.category}|${budget.warning}',
          tag: tag,
          level: '${budget.warning}',
          title: '$name${usedShare(share)}',
          text: ReminderMessages.budgetNear(
            book.amountsHidden ? null : amountIn(rest, Currency.ntd),
            left,
          ),
        ));
      case BudgetWithin():
        break;
    }
  }
  return found;
}

/// Each budget that allows something this month, with what it allows,
/// what was spent against it and the id it is known by ([budgetIdOf]):
/// what [budgetCrossings] reads, worked out once per change and day
/// ([ReminderBook.keptPerChange]), as it is asked twice per change.
List<({Budget budget, int allowed, int spent, String id})> _budgetsUsed(
  ReminderBook book,
) => book.keptPerChange(#budgetsUsed, () {
  final today = book.today;
  // The budgets that allow something this month, as 預算管理 reads them.
  return List.unmodifiable([
    for (final line in book.budgetService.lines(today.year, today.month))
      (
        budget: line.budget,
        allowed: line.allowance,
        spent: line.spent,
        id: budgetIdOf(book, line.budget),
      ),
  ]);
});

/// The notices of the budgets past their mark, each at the time it was
/// first seen there ([ReminderSettings.budgetTold]): in the plan, so in
/// the quiet hours the phone keeps it for the morning, and only until its
/// grace is over. One told before is not told again.
List<Alert> budgetNotices(ReminderBook book, ReminderSettings preferences) => [
  for (final c in budgetCrossings(book, preferences))
    if (preferences.budgetTold[c.key] case final at?)
      Alert(
        at,
        c.title,
        c.text,
        kind: ReminderKind.budget,
        quick: QuickAction.budgets,
        tag: c.tag,
        level: c.level,
        actions: const [
          OpenApp(ReminderMessages.seeBudgets, QuickAction.budgets),
        ],
      ),
];

/// Writes down each budget seen past a mark for the first time this month
/// as told at [now], so its notice comes once, and lets go of those of
/// earlier months and of times past their grace.
void noteBudgets(
  ReminderBook book,
  ReminderSettings preferences,
  DateTime now,
) {
  final month = _monthKey(book.today);
  final known = {
    for (final key in preferences.budgetAlerted)
      if (key.startsWith(month)) key,
  };
  final told = {
    for (final MapEntry(:key, value: at) in preferences.budgetTold.entries)
      if (key.startsWith(month) &&
          now.difference(at) <= ReminderKind.budget.grace)
        key: at,
  };
  for (final c in budgetCrossings(book, preferences)) {
    if (known.contains(c.key) || known.contains(c.named)) continue;
    known.add(c.key);
    told[c.key] = now;
  }
  if (setEquals(known, preferences.budgetAlerted) &&
      mapEquals(told, preferences.budgetTold)) {
    return;
  }
  preferences.budgetsTold(known, told);
}
