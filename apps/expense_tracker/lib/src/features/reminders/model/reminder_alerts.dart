import 'dart:async';

import 'package:flutter/foundation.dart' show Listenable;

import '../../../core/diagnostics/error_log.dart';
import '../../../core/diagnostics/error_steps.dart';
import '../../../core/time/app_clock.dart';
import 'alert.dart';
import 'budget_notices.dart';
import 'coalesced_run.dart';
import 'evening_nudges.dart';
import 'morning_notices.dart';
import 'reminder_rules.dart';
import 'reminder_settings.dart';
import 'reminders.dart';

export 'alert.dart';

/// Whether [alert] goes to the phone when the plan is written at [now]:
/// still to come, or (for a kind told late) past by no more than its
/// grace, to be posted at once.
bool _stillToTell(Alert alert, DateTime now) =>
    alert.at.isAfter(now) ||
    (alert.kind.lateWhenPlanned &&
        now.difference(alert.at) <= alert.kind.grace);

/// What the book has to say, up to [ReminderTiming.horizonDays] ahead: the
/// mornings' notices ([morningNotices], [notes] among them), the budgets
/// past their mark ([budgetNotices]) and the evening nudges
/// ([eveningNudges]), as each is turned on. Times after [now], and those
/// passed within their grace, which the phone posts at once; soonest
/// first.
List<Alert> alertsFor(
  ReminderBook book,
  ReminderSettings preferences,
  DateTime now, {
  List<MorningNote> notes = const [],
}) {
  final told = [
    for (final alert in [
      if (preferences.dueAlerts) ...morningNotices(book, notes: notes),
      ...budgetNotices(book, preferences),
      if (preferences.dailyNudge) ...eveningNudges(book, preferences),
    ])
      if (_stillToTell(alert, now)) alert,
  ]..sort((a, b) => a.at.compareTo(b.at));
  return told.take(ReminderTiming.most).toList();
}

/// The whole plan for the phone at [now]: [alertsFor], on the minute when
/// asked, with the tags of the notifications that still apply. Others
/// showing are taken away: recording something clears today's nudge,
/// booking or paying the last of a morning's things clears its notice, and
/// a budget's stays while it is still past its mark.
ReminderPlan planFor(
  ReminderBook book,
  ReminderSettings preferences,
  DateTime now, {
  List<MorningNote> notes = const [],
}) => ReminderPlan(
  alertsFor(book, preferences, now, notes: notes),
  exact: preferences.exactReminders,
  wanted: {
    if (preferences.dueAlerts)
      for (final morning in morningNotices(book, notes: notes)) morning.tag,
    if (preferences.dailyNudge && !recordedToday(book)) nudgeTag,
    for (final c in budgetCrossings(book, preferences)) c.tag,
  },
);

/// What else the mornings tell of a book, and when that changes: the
/// invoice lottery's draws, given by the app.
typedef MorningNotes = ({
  List<MorningNote> Function(ReminderBook book) of,
  Listenable changes,
});

/// Keeps the phone's notifications matching the book and the person's
/// choices: planned again as soon as what they rest on changes (not a new
/// closing price), and handed to the phone only when the plan differs
/// from the one it holds.
final class Notifier {
  Notifier(this.port, this.preferences, {this.notes});

  final NotifyPort port;
  final ReminderSettings preferences;

  /// What else the mornings tell; nothing when null.
  final MorningNotes? notes;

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
    notes?.changes.addListener(run.ask);
    unawaited(sync());
  }

  void stop() {
    final run = _run;
    if (run != null) {
      run.stop();
      _following?.removeListener(run.ask);
      _chosen.removeListener(run.ask);
      notes?.changes.removeListener(run.ask);
    }
    _run = null;
    _following = null;
  }

  /// Done once the plans asked for so far are handed over.
  Future<void> get idle => _run?.idle ?? Future<void>.value();

  /// Hands the phone what [planFor] gives now, when it differs from what
  /// it holds. A budget past a mark is written down first
  /// ([noteBudgets]), so its notice is in this plan and comes once; a plan
  /// the phone did not take is handed over again at the next change.
  Future<void> sync() async {
    final book = _following;
    if (book == null) return;
    try {
      final now = AppClock.now();
      noteBudgets(book, preferences, now);
      final plan = planFor(
        book,
        preferences,
        now,
        notes: notes?.of(book) ?? const [],
      );
      if (!plan.sameAs(_given)) {
        await port.schedule(plan);
        _given = plan;
      }
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.notifications, error, stack);
    }
  }
}
