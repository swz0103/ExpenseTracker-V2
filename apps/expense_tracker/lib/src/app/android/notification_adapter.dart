import 'package:core/foundation_values.dart' show BusinessDate;

import '../../core/diagnostics/error_log.dart';
import '../../core/diagnostics/error_steps.dart';
import '../../core/messages/reminder_messages.dart';
import '../../features/reminders/model/reminder_alerts.dart';
import '../../features/reminders/model/reminder_rules.dart';
import 'platform_channel.dart';
import '../../core/messages/native_messages.dart';
import '../../core/diagnostics/app_fault.dart';

/// Notifications through `Reminders.kt`, which only keeps and posts what
/// it is given: each alert of the plan goes with its time on the wall
/// clock (so the phone can work its alarm out again when the time zone or
/// the clock changes), its grace window, its channel and its words; the
/// channels go with their names. What is due, how late it may come and
/// what it says are all decided here, in Dart.
final class AndroidNotifications implements NotifyPort {
  const AndroidNotifications();

  /// The channels, as the phone keeps them; those of earlier versions
  /// ([ReminderChannel.retired]) are taken away with each plan.
  static List<Map<String, String>> get channels => [
    for (final c in ReminderChannel.values)
      {'id': c.name, 'name': c.title, 'about': c.about},
  ];

  /// [alert] as the phone keeps it.
  static Map<String, Object?> alertFields(Alert alert) {
    final local = alert.at.toLocal();
    return {
      'id': alert.id,
      'at': alert.at.millisecondsSinceEpoch,
      'y': local.year,
      'm': local.month,
      'd': local.day,
      'hour': local.hour,
      'minute': local.minute,
      'grace': alert.kind.grace.inMilliseconds,
      'channel': alert.kind.channel.name,
      'title': alert.title,
      'text': alert.text,
      'quick': alert.quick?.name ?? '',
      'tag': alert.tag,
      'quiet': alert.kind.keepsQuiet,
      'actions': [for (final action in alert.actions) actionFields(action)],
    };
  }

  /// [action] as the phone keeps it: `do` says what its button does
  /// (`Reminders.kt`). Items to book are listed as their ids and their
  /// days, a comma between.
  static Map<String, String> actionFields(AlertAction action) => {
    'label': action.label,
    ...switch (action) {
      BookItems(:final items) => {
        'do': 'book',
        'recurring': [for (final (id, _) in items) id].join(','),
        'day': [for (final (_, day) in items) BusinessDate.of(day)].join(','),
      },
      OpenApp(:final quick) => {'do': 'open', 'quick': quick?.name ?? ''},
      RecordAgain(
        :final entry,
        :final day,
        :final done,
        :final doneText,
        :final undo,
      ) =>
        {
          'do': 'record',
          'entry': entry,
          'day': '${BusinessDate.of(day)}',
          'done': done,
          'doneText': doneText,
          'undo': undo,
        },
    },
  };

  @override
  Future<bool> access() async =>
      await platformChannel.invokeMethod<bool>('notificationAccess') ?? false;

  /// What [plan] is handed over as: with it, the most alerts the phone is
  /// asked to arm ([ReminderTiming.most]), which it keeps to within
  /// Android's own limit.
  static Map<String, Object?> planFields(ReminderPlan plan) => {
    'most': ReminderTiming.most,
    'exact': plan.exact,
    'wanted': plan.wanted.toList(),
    'channels': channels,
    'retired': ReminderChannel.retired,
    'words': NativeWords.reminders,
    'quietFrom': ReminderTiming.quietFrom,
    'quietUntil': ReminderTiming.quietUntil,
    'alerts': [for (final a in plan.alerts) alertFields(a)],
  };

  /// Hands [plan] over; alerts the phone left out, past what it was asked
  /// for or Android's limit, are recorded for 診斷, not passed over.
  @override
  Future<void> schedule(ReminderPlan plan) async {
    final left = await platformChannel.invokeMethod<int>(
      'scheduleNotifications',
      planFields(plan),
    );
    if (left != null && left > 0) {
      ErrorLog.instance.record(ErrorSteps.notifications, AlertsLeftOut(left));
    }
  }

  @override
  Future<void> test({required bool exact}) =>
      platformChannel.invokeMethod<void>('testNotification', {
        'exact': exact,
        'words': NativeWords.reminders,
        'channels': channels,
        'channel': ReminderKind.test.channel.name,
        'title': ReminderMessages.testTitle,
        'text': ReminderMessages.testText,
      });

  @override
  Future<ReminderStatus> status() async {
    final found =
        await platformChannel.invokeMapMethod<String, Object?>(
          'reminderStatus',
        ) ??
        const {};
    return (
      notifications: found['notifications'] == true,
      exact: found['exact'] == true,
      battery: found['battery'] == true,
    );
  }

  @override
  Future<void> openExactSettings() =>
      platformChannel.invokeMethod<void>('openExactSettings');

  @override
  Future<void> openBatterySettings() =>
      platformChannel.invokeMethod<void>('openBatterySettings');
}

/// The phone armed fewer alerts than it was handed: [count] were left
/// out, past what it was asked for or Android's limit on alarms.
final class AlertsLeftOut implements AppFault {
  const AlertsLeftOut(this.count);

  final int count;

  @override
  String toString() => '$count alerts not armed';
}
