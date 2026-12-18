import 'dart:async';

import 'package:core/foundation_values.dart'
    show BusinessDate, NameId, NameSalt;

import 'package:design/display/amount.dart';
import 'package:ledger_budgets/ledger_budgets.dart';

import '../../../core/ledger/ledger.dart';
import '../../../core/messages/amount_messages.dart' show usedShare;
import '../../../core/messages/reminder_messages.dart';
import 'coalesced_run.dart';
import 'reminder_rules.dart';
import 'reminders.dart';
import 'reminder_settings.dart';
import '../../../core/platform/quick_action.dart';
import '../../../core/diagnostics/error_log.dart';
import '../../../core/diagnostics/error_steps.dart';
import '../../../core/time/app_clock.dart';

import 'package:design/words/status_words.dart';

/// One notification to show at [at], on the wall clock.
final class Alert {
  const Alert(
    this.at,
    this.title,
    this.text, {
    required this.kind,
    this.quick,
    this.tag = '',
    this.confirms,
  });

  final DateTime at;
  final String title;
  final String text;

  /// Its kind: its channel, and how late it may still be posted.
  final ReminderKind kind;

  /// What tapping it opens: the composer, or the app when null.
  final QuickAction? quick;

  /// What it is about (`nudge`, `due:<key>`), so one showing can be taken
  /// away once it no longer applies.
  final String tag;

  /// The recurring item and day 「確認入帳」 on it books, through the
  /// book's inbox; null when it offers none.
  final (String, DateTime)? confirms;

  /// The same from one plan to the next, so the phone posts it once:
  /// its kind, what it is about and its day.
  String get id => '${kind.name}|$tag|${BusinessDate.of(at)}';

  /// Whether [other] says the same, at the same time.
  bool sameAs(Alert other) =>
      at == other.at &&
      title == other.title &&
      text == other.text &&
      kind == other.kind &&
      quick == other.quick &&
      tag == other.tag &&
      confirms == other.confirms;
}

/// What the phone is given to keep: every notification to come within
/// the horizon, and those just past still within their grace (posted at
/// once); whether they ring on the minute; and the tags of those that
/// still apply, so others showing are taken away.
final class ReminderPlan {
  const ReminderPlan(this.alerts, {required this.exact, required this.wanted});

  final List<Alert> alerts;
  final bool exact;
  final Set<String> wanted;

  /// Whether [other] asks the phone for the same, so it need not be told
  /// again.
  bool sameAs(ReminderPlan? other) {
    if (other == null ||
        exact != other.exact ||
        alerts.length != other.alerts.length ||
        wanted.length != other.wanted.length ||
        !wanted.containsAll(other.wanted)) {
      return false;
    }
    for (var i = 0; i < alerts.length; i++) {
      if (!alerts[i].sameAs(other.alerts[i])) return false;
    }
    return true;
  }
}

/// What the phone allows of reminders: posting them, alarms on the
/// minute, and running while the battery is saved.
typedef ReminderStatus = ({bool notifications, bool exact, bool battery});

/// The phone's notifications.
abstract interface class NotifyPort {
  /// Asks once to post notifications; whether it may.
  Future<bool> access();

  /// Hands the phone [plan] in place of the one before: it keeps it and
  /// posts each notification at its time, also after a restart, without
  /// the app.
  Future<void> schedule(ReminderPlan plan);

  /// A test notification in a minute, on the minute when [exact].
  Future<void> test({required bool exact});

  /// Posts [alert] now, as notification [id].
  Future<void> post(Alert alert, int id);

  Future<ReminderStatus> status();

  /// The system settings for alarms on the minute, and the app's own
  /// page of the system settings, where its battery use is chosen.
  Future<void> openExactSettings();
  Future<void> openBatterySettings();
}

/// The tag of the daily nudge.
const nudgeTag = 'nudge';

/// The tags of notifications that still apply: what is still due, and the
/// nudge while nothing was recorded today. Others showing are taken away,
/// so recording something clears today's nudge and booking or paying an
/// item clears its notice.
Set<String> wantedTags(ReminderBook book, ReminderSettings preferences) => {
  if (preferences.dueAlerts)
    for (final r in book.dueReminders()) 'due:${r.key}',
  // Exception to as-of-today: an entry dated today is never 預定; anything
  // written for today will do.
  if (preferences.dailyNudge && book.entries.onDay(book.today).isEmpty)
    nudgeTag,
  // A budget's notice stays while the budget is still past its mark.
  for (final c in budgetCrossings(book, preferences)) c.tag,
};

/// The tag of the notice of the budget on [category] (a category's name,
/// a `#` and a tag, or all spending): an id that does not say it, made
/// under this install's [salt] so it cannot be matched by guessing.
String budgetTag(String category, NameSalt salt) =>
    'budget:${NameId.of(category, salt)}';

/// A budget past its warning share, or used up, this month. `key` names
/// the month, the budget by what it is kept under ([budgetIdOf]) and the
/// level; `named` is the key as it was written before review 41, by the
/// budget's name, still read so a notice posted then is not posted again.
typedef BudgetCrossing = ({
  String key,
  String named,
  String tag,
  String title,
  String text,
});

/// What [b] is known by for good: its category's id, which a rename keeps
/// (review 41 #5); all spending and a `#` tag budget by their names, as
/// the book keeps them.
String budgetIdOf(ReminderBook book, Budget b) {
  if (b.category == allSpending || b.tag != null) return b.category;
  final id = book.categories.byName(b.category).id;
  return id.isEmpty ? b.category : id;
}

/// The budgets past their warning share (or used up) this month, each as
/// the notification to post once: its key names the month, budget and
/// level, so the warning and the used up notice come once
/// each. None when budget notifications are off. What each budget allows
/// and has spent is worked out once per change and day ([_budgetsUsed]),
/// shared by [wantedTags] and [Notifier.postBudgets].
List<BudgetCrossing> budgetCrossings(
  ReminderBook book,
  ReminderSettings preferences,
) {
  if (!preferences.budgetAlerts) return const [];
  final today = book.today;
  final month = '${today.year}-${today.month}';
  final found = <BudgetCrossing>[];
  for (final (:budget, :allowed, :spent, :id) in _budgetsUsed(book)) {
    final share = percent(spent, allowed);
    final name = budget.category == allSpending
        ? '本月總預算'
        : '「${budget.category}」預算';
    // The tag Android keeps names the budget by an id, never its name.
    final tag = budgetTag(budget.category, preferences.noticeSalt);
    // Over or near as every screen says it (budgetStatus), not a second
    // copy of its lines (review 159, R159-8).
    switch (budgetStatus(
      spent: spent,
      limit: allowed,
      warningPercent: budget.warning,
    )) {
      case BudgetOver(:final by):
        found.add((
          key: '$month|$id|over',
          named: '$month|${budget.category}|over',
          tag: tag,
          title: '$name已${StatusWords.over}',
          text: book.amountsHidden
              ? ''
              : '已用 ${groupDigits(spent)}，超出 ${groupDigits(by)}',
        ));
      case BudgetNear(:final left):
        found.add((
          key: '$month|$id|${budget.warning}',
          named: '$month|${budget.category}|${budget.warning}',
          tag: tag,
          title: '$name${usedShare(share)}',
          text: book.amountsHidden ? '' : '還剩 ${groupDigits(left)}',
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
/// ([ReminderBook.keptPerChange]), as it is asked twice per change
/// (review 113, R113-4).
List<({Budget budget, int allowed, int spent, String id})> _budgetsUsed(
  ReminderBook book,
) => book.keptPerChange(#budgetsUsed, () {
  final today = book.today;
  // The budgets that allow something this month, as 預算管理 reads them
  // (review 158, R158-7).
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

/// Whether [alert] goes to the phone when the plan is written at [now]:
/// still to come, or (for a kind told late) past by no more than its
/// grace, to be posted at once.
bool _stillToTell(Alert alert, DateTime now) =>
    alert.at.isAfter(now) ||
    (alert.kind.lateWhenPlanned &&
        !now.difference(alert.at).isNegative &&
        now.difference(alert.at) <= alert.kind.grace);

/// What the book has to say ahead, up to [ReminderTiming.horizonDays]: on
/// each day a recurring item or a card payment falls due (card payments
/// some days early as well), at [ReminderTiming.dueHour]; and, when asked,
/// a nudge at the chosen time on days nothing was recorded. Times after
/// [now], and due dates passed within their grace (today's 9:00 gone by,
/// a payment overdue), which the phone posts at once; soonest first.
List<Alert> alertsFor(
  ReminderBook book,
  ReminderSettings preferences,
  DateTime now,
) {
  final alerts = <Alert>[];
  if (preferences.dueAlerts) {
    for (final due in book.dueReminders()) {
      // With amounts hidden, none on the phone's shade either.
      final r = book.amountsHidden ? due.withoutAmount : due;
      DateTime at(int daysBefore) => DateTime(
        r.day.year,
        r.day.month,
        r.day.day - daysBefore,
        ReminderTiming.dueHour,
      );
      final tag = 'due:${r.key}';
      alerts.add(
        Alert(
          at(0),
          r.title,
          r.note,
          kind: ReminderKind.due,
          tag: tag,
          confirms: switch (r.recurring) {
            final id? => (id, r.day),
            null => null,
          },
        ),
      );
      if (r.daysAhead > 0) {
        alerts.add(
          Alert(
            at(r.daysAhead),
            '${countOf(r.daysAhead, CountUnit.days)}後 ${r.title}',
            r.note,
            kind: ReminderKind.dueAhead,
            tag: tag,
          ),
        );
      }
    }
  }
  if (preferences.dailyNudge) {
    final today = book.today;
    // Exception to as-of-today: an entry dated today is never 預定; anything
    // written for today will do.
    final recorded = book.entries.onDay(today).isNotEmpty;
    for (var d = 0; d < ReminderTiming.horizonDays; d++) {
      if (d == 0 && recorded) continue;
      final at = DateTime(
        today.year,
        today.month,
        today.day + d,
        preferences.nudgeHour,
        preferences.nudgeMinute,
      );
      alerts.add(
        Alert(
          at,
          ReminderMessages.nudgeTitle,
          ReminderMessages.nudgeText,
          kind: ReminderKind.nudge,
          quick: QuickAction.expense,
          tag: nudgeTag,
        ),
      );
    }
  }
  final told = [
    for (final a in alerts)
      if (_stillToTell(a, now)) a,
  ]..sort((a, b) => a.at.compareTo(b.at));
  return told.take(ReminderTiming.most).toList();
}

/// The whole plan for the phone at [now]: [alertsFor], on the minute when
/// asked, with [wantedTags].
ReminderPlan planFor(
  ReminderBook book,
  ReminderSettings preferences,
  DateTime now,
) => ReminderPlan(
  alertsFor(book, preferences, now),
  exact: preferences.exactReminders,
  wanted: wantedTags(book, preferences),
);

/// Keeps the phone's notifications matching the book and the person's
/// choices: planned again as soon as what they rest on changes (not a new
/// closing price), and handed to the phone only when the plan differs
/// from the one it holds.
final class Notifier {
  Notifier(this.port, this.preferences);

  final NotifyPort port;
  final ReminderSettings preferences;

  /// The reminders chosen, the one part of the settings the plan reads: a
  /// backup noted in the background, or a theme chosen, plans nothing.
  late final _chosen = preferences.watch(const {ReminderTopic.reminders});

  ReminderBook? _following;
  CoalescedRun? _run;

  /// The plan the phone was last given while following this book.
  ReminderPlan? _given;

  void follow(ReminderBook book) {
    stop();
    _following = book;
    _given = null;
    final run = _run = CoalescedRun(sync);
    book.addListener(run.ask);
    _chosen.addListener(run.ask);
    unawaited(sync());
  }

  void stop() {
    final run = _run;
    if (run != null) {
      run.stop();
      _following?.removeListener(run.ask);
      _chosen.removeListener(run.ask);
    }
    _run = null;
    _following = null;
  }

  /// Done once the plans asked for so far are handed over.
  Future<void> get idle => _run?.idle ?? Future<void>.value();

  /// Hands the phone what [planFor] gives now, when it differs from what
  /// it holds; and posts each budget notice not posted yet this month.
  Future<void> sync() async {
    final book = _following;
    if (book == null) return;
    try {
      final plan = planFor(book, preferences, AppClock.now());
      if (!plan.sameAs(_given)) {
        await port.schedule(plan);
        _given = plan;
      }
      await postBudgets(book);
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.notifications, error, stack);
    }
  }

  /// Posts the budget notices of [budgetCrossings] not posted before, and
  /// forgets those of earlier months. Each is written down as soon as it
  /// is posted, so a post that fails part way never posts an earlier one
  /// again (review 41 #5).
  Future<void> postBudgets(ReminderBook book) async {
    final today = book.today;
    final month = '${today.year}-${today.month}|';
    final posted = {
      for (final key in preferences.budgetAlerted)
        if (key.startsWith(month)) key,
    };
    final fresh = [
      for (final c in budgetCrossings(book, preferences))
        if (!posted.contains(c.key) && !posted.contains(c.named)) c,
    ];
    if (fresh.isEmpty && posted.length == preferences.budgetAlerted.length) {
      return;
    }
    for (final c in fresh) {
      // Ids 700 to 763, apart from the alerts' and the test's (990). Two
      // budgets that share one still show apart: the phone keys a
      // notification by its tag and id, and each budget's tag is its own.
      await port.post(
        Alert(
          AppClock.now(),
          c.title,
          c.text,
          kind: ReminderKind.budget,
          tag: c.tag,
        ),
        700 + (c.tag.hashCode & 0x3f),
      );
      preferences.budgetAlertedSet(posted..add(c.key));
    }
    if (fresh.isEmpty) preferences.budgetAlertedSet(posted);
  }
}
