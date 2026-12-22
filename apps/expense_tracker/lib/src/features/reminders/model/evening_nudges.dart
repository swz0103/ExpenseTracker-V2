import '../../../core/messages/usual_name.dart';
import '../../../core/messages/reminder_messages.dart';
import '../../../core/platform/quick_action.dart';
import 'alert.dart';
import 'reminder_rules.dart';
import 'reminder_settings.dart';
import 'reminders.dart';

/// The tag of the daily nudge.
const nudgeTag = 'nudge';

/// The nudge of each day to the horizon, at the time chosen: it lists
/// what is recorded again and again lately ([ReminderBook.usual]), offers
/// to record the first of them, and to record anything else. None today
/// once something was recorded today.
///
/// With 隱藏金額 on, no amount is named.
List<Alert> eveningNudges(ReminderBook book, ReminderSettings preferences) {
  final today = book.today;
  final usual = book.usual();
  final names = [
    for (final entry in usual)
      usualName(
        entry,
        currency: book.account(entry.account).currency,
        hidden: book.amountsHidden,
      ),
  ];
  return [
    for (var d = 0; d < ReminderTiming.horizonDays; d++)
      if (d > 0 || !recordedToday(book))
        Alert(
          DateTime(
            today.year,
            today.month,
            today.day + d,
            preferences.nudgeHour,
            preferences.nudgeMinute,
          ),
          ReminderMessages.nudgeTitle,
          names.isEmpty
              ? ReminderMessages.nudgeText
              : ReminderMessages.nudgeUsual(names),
          kind: ReminderKind.nudge,
          quick: QuickAction.expense,
          tag: nudgeTag,
          actions: [
            if (usual.isNotEmpty)
              RecordAgain(
                ReminderMessages.recordThis(names.first),
                entry: usual.first.id,
                day: today.add(Duration(days: d)),
                done: ReminderMessages.recorded(names.first),
                doneText: ReminderMessages.recordedText,
                undo: ReminderMessages.takeBack,
              ),
            const OpenApp(ReminderMessages.recordNew, QuickAction.expense),
          ],
        ),
  ];
}

/// Whether anything was written for today.
bool recordedToday(ReminderBook book) =>
    // Exception to as-of-today: an entry dated today is never 預定; anything
    // written for today will do.
    book.entries.onDay(book.today).isNotEmpty;
