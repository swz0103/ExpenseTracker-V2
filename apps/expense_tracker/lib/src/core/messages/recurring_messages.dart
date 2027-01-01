import '../ledger/ledger.dart';

import 'package:design/display/amount.dart';
import 'package:design/display/date.dart';
import 'package:design/words/status_words.dart' show StatusWords;

import 'amount_messages.dart' show boardTooOldWords;
import 'validation_messages.dart';

/// The unit as it follows a count: 「天」「週」「個月」「年」.
String repeatUnitLabel(RepeatUnit unit) => switch (unit) {
  RepeatUnit.day => '天',
  RepeatUnit.week => '週',
  RepeatUnit.month => '個月',
  RepeatUnit.year => '年',
};

/// A confirmation from a notification that the ledger refused to book:
/// 「房租」10/5 沒有入帳：還沒有匯率，請輸入折合台幣的金額.
String inboxRefused(String name, String day, RecordIssue issue) =>
    '「$name」$day 沒有入帳：${validationMessage(issue)}';

/// An entry asked for again on a notification or the widget that was not
/// recorded: 「早餐店」10/5 沒有記下, and why when the ledger says.
String inboxNotRecorded(String name, String day, [RecordIssue? issue]) =>
    '「$name」$day 沒有記下：'
    '${issue == null ? '原本的帳戶已封存' : validationMessage(issue)}';

/// One item an automatic booking left: 「Netflix」4 期
/// （4/15–7/15）, or why it was not booked by itself. Told on [today], a
/// day of another year is written with its year: 「房租」12 期
/// （2025/12/15–11/15）.
String heldLine(HeldBooking held, {DateTime? today}) {
  final name = held.item.name;
  String on(DateTime d) =>
      today == null ? formatMd(d) : formatDay(d, today: today);
  final first = on(held.days.first);
  if (held.closed) return '「$name」的帳戶已封存，$first 起沒有自動入帳';
  if (held.refusal case final refusal?) {
    final why = validationMessage(refusal);
    return held.boardTooOld
        ? '「$name」$first 沒有自動入帳：$why（$boardTooOldWords）'
        : '「$name」$first 沒有自動入帳：$why';
  }
  final count = held.days.length;
  return count == 1
      ? '「$name」$first'
      : '「$name」$count 期（$first–${on(held.days.last)}）';
}

/// The question asked before booking what was left to confirm: one day
/// alone is asked about too, when it is one from before its item's
/// schedule changed.
String heldTitle(List<HeldBooking> held) =>
    held.any((h) => h.days.length > 1) ? '有定期交易多期尚未入帳' : '有定期交易尚未入帳';

/// What [heldTitle] asks about, one line an item; at most
/// [RecurringCommands.bookedAtOnce] days of an item are booked at once,
/// which it says when an item has more.
String heldBody(List<HeldBooking> held, {DateTime? today}) => [
  for (final h in held) heldLine(h, today: today),
  '各期記在自己的日期，也可以到「定期交易」逐期入帳',
  if (held.any((h) => h.days.length > RecurringCommands.bookedAtOnce))
    heldCapWords,
].join('\n');

/// Under [heldBody] when an item has more days than are booked at once.
const heldCapWords = '每項一次最多記 ${RecurringCommands.bookedAtOnce} 期，其餘的下次開啟時再問';

/// The yes of [heldTitle].
const heldConfirm = '全部入帳';

/// The other answer of [heldTitle]: let every day it asks about go,
/// each one brought back on 定期交易 if wanted.
const heldSkipAll = '全部略過';

/// What 全部略過 did: 已略過 488 期，可在「定期交易」恢復.
String heldSkipped(int count) => '${StatusWords.skipped} $count 期，可在「定期交易」恢復';

/// What was booked by itself as the ledger opened or came back.
String autoBooked(int count) =>
    '已自動記下 ${countOf(count, CountUnit.entries)}定期交易';

/// What was booked once the person confirmed: 已記下 3 筆定期交易, or
/// that none was; the days among them that could not be booked (no rate
/// for the day), and how many days are left for the next time
/// when not all were.
String heldBooked(int count, {int left = 0, int refused = 0}) => [
  count == 0 ? '沒有記下定期交易' : '已記下 ${countOf(count, CountUnit.entries)}定期交易',
  if (refused > 0) '$refused 期無法記下',
  if (left > 0) '還有 $left 期下次開啟時再問',
].join('，');

/// What could not be booked by itself, told once.
const heldRefusedTitle = '定期交易未自動入帳';
