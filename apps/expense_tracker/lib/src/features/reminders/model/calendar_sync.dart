import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'coalesced_run.dart';
import 'reminder_rules.dart';
import 'reminders.dart';
import '../../../core/diagnostics/error_log.dart';
import '../../../core/diagnostics/error_steps.dart';
import '../../../core/messages/reminder_messages.dart';
import '../../../core/platform/one_at_a_time.dart';

/// A calendar on the phone, such as one synced with Google Calendar.
final class CalendarChoice {
  const CalendarChoice(this.id, this.name, this.account);

  final int id;
  final String name;

  /// The account it syncs with, such as a Gmail address.
  final String account;
}

/// An event the app keeps in a calendar: what falls due on a day, at
/// [start], reminding [remind] minutes before (0 for at its time).
final class CalendarEvent {
  const CalendarEvent({
    required this.key,
    required this.title,
    required this.note,
    required this.start,
    required this.remind,
    this.id,
  });

  /// [reminder] as its event, with its amount when [amounts]: at
  /// [ReminderTiming.calendarHour] on its day, reminding then and its days
  /// ahead before.
  factory CalendarEvent.of(Reminder reminder, {required bool amounts}) {
    final r = amounts ? reminder : reminder.withoutAmount;
    return CalendarEvent(
      key: r.key,
      title: r.title,
      note: r.note,
      start: DateTime(
        r.day.year,
        r.day.month,
        r.day.day,
        ReminderTiming.calendarHour,
      ),
      remind: [
        0,
        if (r.daysAhead > 0) Duration(days: r.daysAhead).inMinutes,
      ],
    );
  }

  /// The calendar's own id of an event read back from it; null for one
  /// still to write.
  final int? id;

  /// The reminder it is of ([Reminder.key]): the same from one sync to the
  /// next, so an event is changed in place rather than written again.
  final String key;
  final String title;
  final String note;
  final DateTime start;
  final List<int> remind;

  /// Whether [other] says the same, at the same time, reminding the same.
  bool sameAs(CalendarEvent other) =>
      key == other.key &&
      title == other.title &&
      note == other.note &&
      start == other.start &&
      remind.length == other.remind.length &&
      remind.toSet().containsAll(other.remind);

  /// This event in place of the calendar's event [id].
  CalendarEvent replacing(int id) => CalendarEvent(
    key: key,
    title: title,
    note: note,
    start: start,
    remind: remind,
    id: id,
  );
}

/// What a sync changes in a calendar: events to write, events to change
/// in place (by their [CalendarEvent.id]) and the ids of events to take
/// away.
final class CalendarChanges {
  const CalendarChanges({
    this.insert = const [],
    this.update = const [],
    this.delete = const [],
  });

  final List<CalendarEvent> insert;
  final List<CalendarEvent> update;
  final List<int> delete;

  /// How many changes there are.
  int get count => delete.length + update.length + insert.length;

  bool get isEmpty => count == 0;

  /// What is left once the first [made] are: those to take away come
  /// first, then those to change, then those to write.
  CalendarChanges after(int made) {
    final updated = max(0, made - delete.length);
    return CalendarChanges(
      delete: [...delete.skip(made)],
      update: [...update.skip(updated)],
      insert: [...insert.skip(max(0, updated - update.length))],
    );
  }
}

/// What turns the app's events [held] in a calendar into [wanted], by
/// key: one the same is left alone, one changed is changed in place,
/// one no longer wanted (or held twice) is taken away, one new is
/// written. New ones keep the order of [wanted] (soonest first), so when
/// the calendar takes only so many at once the nearest go first.
CalendarChanges calendarChanges(
  List<CalendarEvent> held,
  List<CalendarEvent> wanted,
) {
  final byKey = <String, List<CalendarEvent>>{};
  for (final e in held) {
    (byKey[e.key] ??= []).add(e);
  }
  final insert = <CalendarEvent>[];
  final update = <CalendarEvent>[];
  final delete = <int>[];
  for (final w in wanted) {
    final same = byKey.remove(w.key);
    if (same == null || same.isEmpty) {
      insert.add(w);
      continue;
    }
    final keep = same.first;
    if (!keep.sameAs(w)) update.add(w.replacing(keep.id!));
    for (final extra in same.skip(1)) {
      delete.add(extra.id!);
    }
  }
  for (final gone in byKey.values) {
    for (final e in gone) {
      delete.add(e.id!);
    }
  }
  return CalendarChanges(insert: insert, update: update, delete: delete);
}

/// Where reminders are written: the phone's calendars, on Android.
abstract interface class CalendarPort {
  /// Asks for the calendar once; whether it may be used.
  Future<bool> access();

  Future<List<CalendarChoice>> calendars();

  /// The app's events in [calendar] from the start of [from] on.
  Future<List<CalendarEvent>> events(int calendar, DateTime from);

  /// Makes [changes] in [calendar] and asks the calendar to sync them
  /// soon; how many of them were made, all at once or none. More than fit
  /// at once are made from the first on, in the order
  /// [CalendarChanges.after] leaves out.
  Future<int> apply(int calendar, CalendarChanges changes);
}

/// Keeps the chosen calendar holding what the book has falling due, so
/// the calendar's own reminders say when to pay. The choice belongs to
/// this phone and is kept beside the book, with whether the events show
/// amounts: they do not unless the person turns that on, as a calendar
/// is often shared or shown on the lock screen.
final class CalendarSync {
  CalendarSync(this.port, this.directory, {this.failed});

  /// Told when a sync fails, so the person hears of it.
  final void Function()? failed;

  final CalendarPort port;
  final Directory directory;

  /// What reads the calendar and then writes to it takes turns, shared by
  /// every [CalendarSync] of this run (one the ledger was locked with may
  /// still be at it once it is open again): two at once would both find
  /// an event missing and both write it, and one unlinked meanwhile would
  /// still be written to.
  static final _inTurn = TakeTurns();

  File get _file => File('${directory.path}/calendar');

  /// The third line of the file when the events show amounts.
  static const _amountsOn = 'amounts';

  /// What starts the last line of the description of each of the app's
  /// events, before its key: how the phone's side (`CalendarBridge.kt`)
  /// tells them from the person's own. Events already in calendars carry
  /// it, so it never changes.
  static const mark = ReminderMessages.calendarMark;

  /// How long each event lasts in the calendar.
  static const eventLength = Duration(minutes: 30);

  /// The chosen calendar's id and name; null until one is chosen.
  (int, String)? get chosen => _read().chosen;

  /// Whether the events show amounts (「繳卡費：玉山卡 12,345」); off,
  /// as it is unless turned on, writes them without (「繳卡費：玉山卡」).
  /// Kept as a third line of the file.
  bool get amounts => _read().amounts;

  /// The file, read once, on the first ask: the calendar chosen and
  /// whether amounts show. Every write and delete of the file goes
  /// through this class and drops what was read, for the next ask to read
  /// it again; a build of 設定 or 通知與提醒 reads no file.
  ({(int, String)? chosen, bool amounts}) _read() => _kept ??= _readFile();

  ({(int, String)? chosen, bool amounts})? _kept;

  ({(int, String)? chosen, bool amounts}) _readFile() {
    if (!_file.existsSync()) return (chosen: null, amounts: false);
    final lines = _file.readAsLinesSync();
    final id = lines.isEmpty ? null : int.tryParse(lines.first);
    return (
      chosen: id == null ? null : (id, lines.length > 1 ? lines[1] : ''),
      amounts: lines.length > 2 && lines[2] == _amountsOn,
    );
  }

  /// What the last sync left the calendar holding: its id, the window's
  /// first day and the events. A sync that would write the same again
  /// does not ask the calendar, as `Notifier` does not
  /// hand the phone the same plan twice.
  ({int calendar, DateTime from, List<CalendarEvent> events})? _written;

  bool _sameAsWritten(int calendar, DateTime from, List<CalendarEvent> want) {
    final written = _written;
    if (written == null ||
        written.calendar != calendar ||
        written.from != from ||
        written.events.length != want.length) {
      return false;
    }
    for (final (i, e) in want.indexed) {
      if (!e.sameAs(written.events[i])) return false;
    }
    return true;
  }

  /// Writes the events with or without amounts from now on, and changes
  /// those in [book]'s calendar now.
  Future<void> setAmounts(bool on, ReminderBook book) => _inTurn(() async {
    final calendar = chosen;
    if (calendar == null) return;
    await _write(calendar.$1, calendar.$2, amounts: on);
    await _sync(book);
  });

  Future<void> _write(int id, String name, {required bool amounts}) async {
    _written = null;
    try {
      await _file.writeAsString(
        '$id\n$name${amounts ? '\n$_amountsOn' : ''}',
        flush: true,
      );
    } finally {
      // Read again on the next ask, as written (or as left by a write
      // that failed half way).
      _kept = null;
    }
  }

  /// Takes the app's events from [from] on off [calendar].
  Future<void> _clear(int calendar, DateTime from) async {
    _written = null;
    final held = await port.events(calendar, from);
    await _make(calendar, calendarChanges(held, const []));
  }

  /// Makes [changes] in [calendar], as many at a time as it takes, and how
  /// many were: all of them, unless it takes none of those left.
  Future<int> _make(int calendar, CalendarChanges changes) async {
    var left = changes;
    while (!left.isEmpty) {
      final made = await port.apply(calendar, left);
      if (made <= 0) break;
      left = left.after(made);
    }
    return changes.count - left.count;
  }

  /// Syncs to [calendar] from now on; reminders still to come leave the
  /// calendar chosen before, so they are not shown twice.
  Future<void> choose(CalendarChoice calendar, ReminderBook book) =>
      _inTurn(() async {
        final before = chosen;
        if (before != null && before.$1 != calendar.id) {
          try {
            await _clear(before.$1, book.today);
          } on Object catch (error, stack) {
            ErrorLog.instance.record(ErrorSteps.calendarClear, error, stack);
          }
        }
        await _write(calendar.id, calendar.name, amounts: amounts);
      });

  /// Stops syncing and takes the reminders still to come off the
  /// calendar; whether they could be. The link is dropped either way, as
  /// when calendar access was turned off since.
  Future<bool> forget(ReminderBook book) => _inTurn(() async {
    final calendar = chosen;
    if (calendar == null) return true;
    try {
      await _clear(calendar.$1, book.today);
      return true;
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.calendarClear, error, stack);
      return false;
    } finally {
      try {
        if (_file.existsSync()) await _file.delete();
      } finally {
        _kept = null;
      }
    }
  });

  CoalescedRun? _run;
  ReminderBook? _following;

  /// Syncs [book] now, then as soon as what falls due may have changed.
  void follow(ReminderBook book) {
    stop();
    // A book opened afresh reads the calendar again: the person may have
    // changed it by hand meanwhile.
    _written = null;
    _following = book;
    final run = _run = CoalescedRun(() async => sync(book));
    book.addListener(run.ask);
    run.ask();
  }

  void stop() {
    final run = _run;
    if (run != null) {
      run.stop();
      _following?.removeListener(run.ask);
    }
    _run = null;
    _following = null;
  }

  /// Done once the syncs asked for so far are done.
  Future<void> get idle => _run?.idle ?? Future<void>.value();

  /// Brings the chosen calendar to what falls due, changing only the
  /// events that differ; how many events it holds of them. Null when none
  /// is chosen or the calendar cannot be reached.
  Future<int?> sync(ReminderBook book) => _inTurn(() => _sync(book));

  Future<int?> _sync(ReminderBook book) async {
    final (:chosen, :amounts) = _read();
    if (chosen == null) return null;
    final calendar = chosen.$1;
    try {
      final wanted = [
        for (final r in book.dueReminders())
          CalendarEvent.of(r, amounts: amounts),
      ];
      // The same window as the notifications: an overdue day still
      // unbooked stays on the calendar, and leaves it once booked.
      final from = book.windowStart;
      if (_sameAsWritten(calendar, from, wanted)) return wanted.length;
      _written = null;
      final held = await port.events(calendar, from);
      final changes = calendarChanges(held, wanted);
      final left = changes.after(await _make(calendar, changes));
      // Remembered only when the calendar took all of it.
      if (left.isEmpty) {
        _written = (calendar: calendar, from: from, events: wanted);
      }
      return wanted.length - left.insert.length;
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.calendarSync, error, stack);
      failed?.call();
      return null;
    }
  }
}
