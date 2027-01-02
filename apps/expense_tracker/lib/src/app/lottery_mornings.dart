import 'package:core/foundation_values.dart' show Currency;
import 'package:design/display/amount.dart' show amountIn;
import 'package:ledger_lottery/ledger_lottery.dart';

import '../core/ledger/app_holidays.dart';
import '../core/messages/reminder_messages.dart';
import '../features/lottery/model/lottery_feed.dart';
import '../features/lottery/model/lottery_numbers.dart';
import '../features/reminders/model/morning_notices.dart';
import '../features/reminders/model/reminder_alerts.dart' show MorningNotes;
import '../features/reminders/model/reminder_rules.dart';
import '../features/reminders/model/reminders.dart';

/// What the mornings tell of the invoice lottery, by the invoices in the
/// book and the [numbers] kept.
MorningNotes lotteryMornings(LotteryNumbers numbers) => (
  of: (book) => drawMornings(book, numbers),
  changes: numbers.watch(const {LotteryTopic.numbers}),
);

/// The morning after each draw that [book] has invoices of, and one a
/// week before the last day to claim: once the numbers are here, only when
/// something was won; before, that there are invoices to check. Nothing
/// is looked up for this: the numbers come when the app is next opened.
List<MorningNote> drawMornings(ReminderBook book, LotteryNumbers numbers) {
  final today = book.today;
  final end = today.add(const Duration(days: ReminderTiming.horizonDays));
  final notes = <MorningNote>[];
  // Claimed for three months, the latest three drawn may still be open.
  final latest = DrawPeriod.latestDrawn(today);
  for (
    var period = latest.previous.previous;
    !period.drawnOn.isAfter(end);
    period = period.next
  ) {
    final after = period.drawnOn.add(const Duration(days: 1));
    final until = period.claimUntil(AppHolidays.office);
    final last = until.subtract(const Duration(days: 7));
    if (last.isBefore(today)) continue;
    final invoices = lotteryInvoices(book.entries, period, today);
    if (invoices.isEmpty) continue;
    final drawn = numbers[period];
    if (drawn == null) {
      notes.add((
        day: after,
        line: ReminderMessages.drawn(
          LotteryWords.months(period),
          invoices.length,
        ),
      ));
      continue;
    }
    final won = PeriodCheck(period, invoices, drawn).won;
    if (won == 0) continue;
    final amount = book.amountsHidden ? null : amountIn(won, Currency.ntd);
    notes
      ..add((day: after, line: ReminderMessages.won(amount, until)))
      ..add((day: last, line: ReminderMessages.claimSoon(amount, until)));
  }
  return notes;
}
