import '../../../core/messages/reminder_messages.dart';

/// The phone's notification channels: one for each kind the person may
/// want to silence on its own, such as the daily nudge while keeping the
/// due dates. [name] is the id the phone keeps; the words are what its
/// settings show.
enum ReminderChannel {
  due(ReminderMessages.dueChannel, ReminderMessages.dueChannelAbout),
  nudge(ReminderMessages.nudgeChannel, ReminderMessages.nudgeChannelAbout),
  budget(ReminderMessages.budgetChannel, ReminderMessages.budgetChannelAbout);

  const ReminderChannel(this.title, this.about);

  final String title;
  final String about;

  /// Channels of earlier versions, taken away from the phone's settings:
  /// the one channel every reminder shared.
  static const retired = ['reminders'];
}

/// The kinds of notification, each with its channel and its grace window:
/// how long after its time a notification the phone could not post then
/// (it was off, or the alarm was lost) is still worth posting. Past that
/// it is dropped. With [lateWhenPlanned], one whose time has passed when
/// the plan is written is posted at once as well (within its grace): a
/// payment due today, or already overdue, is told even though its morning
/// went by before it was known. With [keepsQuiet], one that would be
/// posted in the quiet hours ([ReminderTiming.quietFrom]) waits for the
/// morning.
enum ReminderKind {
  /// The one notice of a morning: what falls due that day, and the card
  /// payments some days ahead.
  due(
    ReminderChannel.due,
    grace: Duration(days: 7),
    lateWhenPlanned: true,
    keepsQuiet: true,
  ),

  /// On days nothing was recorded, at the time the person chose, whatever
  /// it is.
  nudge(ReminderChannel.nudge, grace: Duration(hours: 3)),

  /// A budget past its warning share, or used up: when it is seen. Its
  /// grace outlasts the quiet hours.
  budget(
    ReminderChannel.budget,
    grace: Duration(hours: 12),
    lateWhenPlanned: true,
    keepsQuiet: true,
  ),

  /// 試一則.
  test(ReminderChannel.due, grace: Duration.zero);

  const ReminderKind(
    this.channel, {
    required this.grace,
    this.lateWhenPlanned = false,
    this.keepsQuiet = false,
  });

  final ReminderChannel channel;
  final Duration grace;
  final bool lateWhenPlanned;
  final bool keepsQuiet;
}

/// The times of the reminders: how far ahead the phone is told, at what
/// hour the morning's notice comes, the hours nothing does, and what the
/// phone allows.
abstract final class ReminderTiming {
  /// How many days ahead the phone is given its notifications. The phone
  /// keeps them and posts them without the app, so a person who does not
  /// open the app for weeks is still reminded; the plan is written again
  /// each time the app is opened or what it rests on changes.
  static const horizonDays = 62;

  /// The most notifications the phone is asked to keep at once, soonest
  /// first; sent with each plan, so the phone arms exactly these. One on
  /// the minute takes two alarms (the exact one and its inexact twin):
  /// 320, well under the 500 alarms Android allows an app, which the
  /// phone guards on its own (ReminderAlarms.kt) and reports when passed.
  static const most = 160;

  /// The hour of the morning's one notice.
  static const morningHour = 8;

  /// The quiet hours, from this hour to [quietUntil] the next morning: a
  /// kind that keeps them ([ReminderKind.keepsQuiet]) waits until they
  /// are over.
  static const quietFrom = 22;
  static const quietUntil = morningHour;

  /// The hour of a due date's event in the calendar.
  static const calendarHour = 9;

  /// The most things a notice lists; the rest are counted.
  static const mostLines = 6;

  /// The most usual entries the evening nudge lists.
  static const mostUsual = 3;

  /// How many days before a card payment it is told as well.
  static const cardWarnDays = 2;

  /// How late Android may post a reminder when alarms on the minute are
  /// off or not allowed: its window for inexact alarms, as measured on a
  /// phone (an alarm set for 00:21 came at 00:26; the window is an hour).
  static const inexactLateness = Duration(hours: 1);
}
