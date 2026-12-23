import 'package:core/foundation_values.dart' show BusinessDate;

import '../../../core/messages/reminder_messages.dart';
import 'alert.dart';
import 'reminder_rules.dart';
import 'reminders.dart';

/// Something else a morning tells beside what falls due, on its `day`,
/// such as a draw of the invoice lottery.
typedef MorningNote = ({DateTime day, String line});

/// The tag of the notice of the morning of [day].
String morningTag(DateTime day) => 'due:${BusinessDate.of(day)}';

/// The mornings' notices, one a day at [ReminderTiming.morningHour] on
/// each day with something to tell, from today to the horizon: what falls
/// due that day, a card payment some days ahead of it, and [notes]. What
/// fell due on days gone by and is still open is in one notice, of the
/// latest of those days, so a phone that was off tells it once.
///
/// With 隱藏金額 on, no line names an amount.
List<Alert> morningNotices(
  ReminderBook book, {
  List<MorningNote> notes = const [],
}) {
  final today = book.today;
  final late = _Morning();
  final mornings = <DateTime, _Morning>{};
  _Morning of(DateTime day) => mornings[day] ??= _Morning();
  DateTime? latest;
  for (final due in book.dueReminders()) {
    final r = book.amountsHidden ? due.withoutAmount : due;
    final books = switch (r.recurring) {
      final id? => (id, r.day),
      null => null,
    };
    if (r.day.isBefore(today)) {
      late.add(ReminderMessages.dueOn(r.title, r.day), books);
      latest = r.day;
      continue;
    }
    of(r.day).add(r.title, books);
    final ahead = r.day.subtract(Duration(days: r.daysAhead));
    if (r.daysAhead > 0 && !ahead.isBefore(today)) {
      of(ahead).add(ReminderMessages.dueIn(r.title, r.daysAhead));
    }
  }
  for (final (:day, :line) in notes) {
    if (!day.isBefore(today)) of(day).add(line);
  }
  return [
    if (latest != null)
      late.notice(latest, ReminderMessages.stillOpen(late.lines.length)),
    for (final MapEntry(key: day, value: morning) in mornings.entries)
      morning.notice(day, ReminderMessages.thingsToday(morning.lines.length)),
  ];
}

/// What one morning tells: a line for each thing, and the recurring items
/// among them it can book.
final class _Morning {
  final lines = <String>[];
  final _books = <(String, DateTime)>[];

  void add(String line, [(String, DateTime)? books]) {
    lines.add(line);
    if (books != null) _books.add(books);
  }

  Alert notice(DateTime day, String title) {
    const most = ReminderTiming.mostLines;
    final more = lines.length - most;
    return Alert(
      DateTime(day.year, day.month, day.day, ReminderTiming.morningHour),
      title,
      [
        ...lines.take(most),
        if (more > 0) ReminderMessages.andMore(more),
      ].join('\n'),
      kind: ReminderKind.due,
      tag: morningTag(day),
      actions: [
        if (_books.isNotEmpty)
          BookItems(ReminderMessages.bookAll(_books.length), [..._books]),
        const OpenApp(ReminderMessages.look),
      ],
    );
  }
}
