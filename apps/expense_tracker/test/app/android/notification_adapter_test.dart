import 'package:expense_tracker/src/app/android/notification_adapter.dart';
import 'package:expense_tracker/src/core/diagnostics/error_log.dart';
import 'package:expense_tracker/src/core/platform/quick_action.dart';
import 'package:expense_tracker/src/features/reminders/model/evening_nudges.dart'
    show nudgeTag;
import 'package:expense_tracker/src/features/reminders/model/reminder_alerts.dart';
import 'package:expense_tracker/src/features/reminders/model/reminder_rules.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// What the phone is handed: everything it posts, decided here.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('expense_tracker/platform');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final plan = ReminderPlan(const [], exact: false, wanted: const {});

  test('the plan goes with the most alerts the phone is to arm', () {
    // ReminderTiming.most: 160.
    expect(AndroidNotifications.planFields(plan)['most'], 160);
  });

  test('the plan goes with the quiet hours', () {
    final fields = AndroidNotifications.planFields(plan);
    expect((fields['quietFrom'], fields['quietUntil']), (22, 8));
  });

  test('alerts the phone left out are recorded, not passed over', () async {
    Object? sent;
    messenger.setMockMethodCallHandler(channel, (call) async {
      sent = call.arguments;
      // The phone armed all but 3.
      return 3;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final before = ErrorLog.instance.count;
    await const AndroidNotifications().schedule(plan);
    expect((sent! as Map)['most'], 160);
    expect(ErrorLog.instance.count - before, 1);
    // The log keeps no figures: the count reads #.
    expect(
      ErrorLog.instance.entries.first.$2,
      '通知：AlertsLeftOut: # alerts not armed',
    );
  });

  test('nothing is recorded when every alert was armed', () async {
    messenger.setMockMethodCallHandler(channel, (call) async => 0);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    final before = ErrorLog.instance.count;
    await const AndroidNotifications().schedule(plan);
    expect(ErrorLog.instance.count, before);
  });

  test('an alert goes with its wall-clock time, grace, channel and words', () {
    final alert = Alert(
      DateTime(2026, 11, 20, 8),
      '今天 2 件事',
      '扣款：健身房 1,200\n扣款：房租 12,000',
      kind: ReminderKind.due,
      tag: 'due:2026-11-20',
      actions: [
        BookItems('全部入帳', [
          ('gym', DateTime.utc(2026, 11, 20)),
          ('rent', DateTime.utc(2026, 11, 20)),
        ]),
        const OpenApp('看一下'),
      ],
    );
    final fields = AndroidNotifications.alertFields(alert)..remove('at');
    expect(fields, {
      'id': 'due|due:2026-11-20|2026-11-20',
      'y': 2026,
      'm': 11,
      'd': 20,
      'hour': 8,
      'minute': 0,
      // 7 days: 7 × 24 × 60 × 60 × 1000 milliseconds.
      'grace': 604800000,
      'channel': 'due',
      'title': '今天 2 件事',
      'text': '扣款：健身房 1,200\n扣款：房租 12,000',
      'quick': '',
      'tag': 'due:2026-11-20',
      'quiet': true,
      'actions': [
        {
          'label': '全部入帳',
          'do': 'book',
          'recurring': 'gym,rent',
          'day': '2026-11-20,2026-11-20',
        },
        {'label': '看一下', 'do': 'open', 'quick': ''},
      ],
    });
  });

  test('the nudge opens the composer, records again and rings in the '
      'quiet hours too', () {
    final fields = AndroidNotifications.alertFields(
      Alert(
        DateTime(2026, 11, 23, 21, 30),
        '今天記帳了嗎？',
        '點一下記一筆',
        kind: ReminderKind.nudge,
        quick: QuickAction.expense,
        tag: nudgeTag,
        actions: [
          RecordAgain(
            '記 早餐店 65',
            entry: 'e1',
            day: DateTime.utc(2026, 11, 23),
            done: '記好了：早餐店 65',
            doneText: '下次打開 App 就會寫進帳本',
            undo: '復原',
          ),
          const OpenApp('記一筆', QuickAction.expense),
        ],
      ),
    );
    expect(
      (fields['channel'], fields['quick'], fields['grace'], fields['minute']),
      // 3 hours: 3 × 60 × 60 × 1000 milliseconds.
      ('nudge', 'expense', 10800000, 30),
    );
    expect(fields['quiet'], isFalse);
    expect(fields['actions'], [
      {
        'label': '記 早餐店 65',
        'do': 'record',
        'entry': 'e1',
        'day': '2026-11-23',
        'done': '記好了：早餐店 65',
        'doneText': '下次打開 App 就會寫進帳本',
        'undo': '復原',
      },
      {'label': '記一筆', 'do': 'open', 'quick': 'expense'},
    ]);
  });

  test('AND-11: the channels go with their names', () {
    expect(AndroidNotifications.channels, [
      {'id': 'due', 'name': '到期提醒', 'about': '每天早上一則：扣款、卡費、發票開獎'},
      {'id': 'nudge', 'name': '每日記帳提醒', 'about': '當天還沒記帳時提醒'},
      {'id': 'budget', 'name': '預算提醒', 'about': '預算用到警示比例或超支時'},
    ]);
  });
}
