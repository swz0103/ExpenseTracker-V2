import 'package:expense_tracker/src/features/reminders/model/reminder_rules.dart';
import 'package:flutter_test/flutter_test.dart';

/// The one table of the reminders' kinds, channels and times.
void main() {
  test('each kind has its channel and grace window', () {
    expect(
      [
        for (final k in ReminderKind.values)
          (k.name, k.channel.name, k.grace, k.lateWhenPlanned, k.keepsQuiet),
      ],
      [
        ('due', 'due', const Duration(days: 7), true, true),
        ('nudge', 'nudge', const Duration(hours: 3), false, false),
        ('budget', 'budget', const Duration(hours: 12), true, true),
        ('test', 'due', Duration.zero, false, false),
      ],
    );
  });

  test('AND-11: a channel for each kind the person may silence alone, by '
      'the names the phone\'s settings show', () {
    expect(
      [for (final c in ReminderChannel.values) (c.name, c.title, c.about)],
      [
        ('due', '到期提醒', '每天早上一則：扣款、卡費、發票開獎'),
        ('nudge', '每日記帳提醒', '當天還沒記帳時提醒'),
        ('budget', '預算提醒', '預算用到警示比例或超支時'),
      ],
    );
    expect(ReminderChannel.retired, ['reminders']);
  });

  test('a budget seen as the quiet hours begin is still told at their '
      'end', () {
    // 22:00 to 8:00 is 10 hours.
    const quiet = Duration(
      hours: 24 - ReminderTiming.quietFrom + ReminderTiming.quietUntil,
    );
    for (final kind in ReminderKind.values) {
      if (kind.keepsQuiet) expect(kind.grace, greaterThan(quiet));
    }
  });

  test('the times', () {
    expect(ReminderTiming.horizonDays, 62);
    expect(ReminderTiming.most, 160);
    expect(ReminderTiming.morningHour, 8);
    expect((ReminderTiming.quietFrom, ReminderTiming.quietUntil), (22, 8));
    expect(ReminderTiming.calendarHour, 9);
    expect(ReminderTiming.mostLines, 6);
    expect(ReminderTiming.mostUsual, 3);
    expect(ReminderTiming.cardWarnDays, 2);
    expect(ReminderTiming.inexactLateness, const Duration(hours: 1));
  });
}
