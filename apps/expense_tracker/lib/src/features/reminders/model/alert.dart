import 'package:core/foundation_values.dart' show BusinessDate;

import '../../../core/platform/quick_action.dart';
import 'reminder_rules.dart';

/// A button on a notification: its [label], and what it does without the
/// ledger being opened, or where it opens the app.
sealed class AlertAction {
  const AlertAction(this.label);

  final String label;

  /// All it says and does, to tell it from another.
  String get says;
}

/// Books recurring items on their days, through the book's inbox.
final class BookItems extends AlertAction {
  const BookItems(super.label, this.items);

  /// Each item's id and the day of it that is booked.
  final List<(String, DateTime)> items;

  @override
  String get says =>
      '$label|${[for (final (id, day) in items) '$id@${BusinessDate.of(day)}'].join(',')}';
}

/// Opens the app, on what [quick] names when given.
final class OpenApp extends AlertAction {
  const OpenApp(super.label, [this.quick]);

  final QuickAction? quick;

  @override
  String get says => '$label|${quick?.name}';
}

/// Records [entry] again on [day], through the book's inbox. The notice
/// then says so ([done], [doneText]) and offers to take it back ([undo]).
final class RecordAgain extends AlertAction {
  const RecordAgain(
    super.label, {
    required this.entry,
    required this.day,
    required this.done,
    required this.doneText,
    required this.undo,
  });

  /// The id of the entry to record again.
  final String entry;
  final DateTime day;
  final String done;
  final String doneText;
  final String undo;

  @override
  String get says => '$label|$entry|${BusinessDate.of(day)}|$done';
}

/// One notification to show at [at], on the wall clock.
final class Alert {
  const Alert(
    this.at,
    this.title,
    this.text, {
    required this.kind,
    this.quick,
    this.tag = '',
    this.level = '',
    this.actions = const [],
  });

  final DateTime at;
  final String title;

  /// What it says, a line each.
  final String text;

  /// Its kind: its channel, how late it may still be posted, and whether
  /// it waits out the quiet hours.
  final ReminderKind kind;

  /// What tapping it opens: the app when null.
  final QuickAction? quick;

  /// What it is about (`nudge`, `due:<day>`), so one showing can be taken
  /// away once it no longer applies.
  final String tag;

  /// Which of several notices about the same thing on the same day it is:
  /// a budget near its end and one used up. Empty when there is one.
  final String level;

  /// Its buttons, the first first.
  final List<AlertAction> actions;

  /// The same from one plan to the next, so the phone posts it once:
  /// its kind, what it is about and its day.
  String get id =>
      '${kind.name}|$tag|${BusinessDate.of(at)}${level.isEmpty ? '' : '|$level'}';

  /// Whether [other] says the same, at the same time.
  bool sameAs(Alert other) =>
      at == other.at &&
      title == other.title &&
      text == other.text &&
      kind == other.kind &&
      quick == other.quick &&
      tag == other.tag &&
      level == other.level &&
      actions.length == other.actions.length &&
      [
        for (final (i, action) in actions.indexed)
          action.says == other.actions[i].says &&
              action.runtimeType == other.actions[i].runtimeType,
      ].every((same) => same);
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

  Future<ReminderStatus> status();

  /// The system settings for alarms on the minute, and the app's own
  /// page of the system settings, where its battery use is chosen.
  Future<void> openExactSettings();
  Future<void> openBatterySettings();
}
