import 'dart:async';
import 'dart:io';

import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/reminders/model/calendar_sync.dart';
import 'package:expense_tracker/src/features/reminders/model/reminders.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:expense_tracker/src/features/reminders/ui/reminders_section.dart'
    show reminderBookOf;

import '../../../support/fake_calendar.dart';

void main() {
  late Directory directory;
  setUp(() => directory = Directory.systemTemp.createTempSync('calendar-'));
  tearDown(() => directory.deleteSync(recursive: true));

  CalendarEvent event(
    String key, {
    int? id,
    String title = '扣款：Netflix',
    int day = 5,
  }) => CalendarEvent(
    id: id,
    key: key,
    title: title,
    note: '定期交易',
    start: DateTime(2026, 12, day, 9),
    remind: const [0],
  );

  group('calendarChanges', () {
    test('leaves the same alone, changes in place, takes away and writes '
        'by key', () {
      final changes = calendarChanges(
        [
          event('same', id: 1),
          event('changed', id: 2, title: '扣款：舊名'),
          event('gone', id: 3),
          event('twice', id: 4),
          event('twice', id: 5),
        ],
        [event('same'), event('changed'), event('twice'), event('new')],
      );
      expect([for (final e in changes.insert) e.key], ['new']);
      expect(
        [for (final e in changes.update) (e.id, e.key, e.title)],
        [(2, 'changed', '扣款：Netflix')],
      );
      // 5 is the second event of one key; 3 is no longer wanted.
      expect(changes.delete, [5, 3]);
    });

    test('nothing to change when the calendar holds what is wanted', () {
      expect(
        calendarChanges([event('a', id: 1)], [event('a')]).isEmpty,
        isTrue,
      );
      expect(calendarChanges(const [], const []).isEmpty, isTrue);
    });

    test('a reminder moved to another day is changed, not written again', () {
      final changes = calendarChanges(
        [event('a', id: 7, day: 5)],
        [event('a', day: 6)],
      );
      expect(changes.insert, isEmpty);
      expect(changes.delete, isEmpty);
      expect(changes.update.single.id, 7);
      expect(changes.update.single.start, DateTime(2026, 12, 6, 9));
    });
  });

  test('an event is at 9:00 on its day, reminding then and its days '
      'ahead before, with no amount unless asked', () {
    final reminder = Reminder(
      key: 'c:card:2026-11-25',
      day: DateTime.utc(2026, 12, 10),
      title: '繳卡費：玉山卡 12,345',
      bare: '繳卡費：玉山卡',
      note: '11/25 結帳的帳單',
      daysAhead: 2,
    );
    final plain = CalendarEvent.of(reminder, amounts: false);
    expect(plain.title, '繳卡費：玉山卡');
    expect(plain.start, DateTime(2026, 12, 10, 9));
    // 2 days before is 2 × 24 × 60 = 2,880 minutes.
    expect(plain.remind, [0, 2880]);
    expect(CalendarEvent.of(reminder, amounts: true).title, '繳卡費：玉山卡 12,345');
  });

  test('what falls due goes to the chosen calendar only', () async {
    final ledger = demoLedger();
    final port = FakeCalendars(
      choices: const [
        CalendarChoice(1, '個人', 'me@example.com'),
        CalendarChoice(2, '家庭', 'me@example.com'),
      ],
    );
    final sync = CalendarSync(port, directory);
    expect(await sync.sync(reminderBookOf(ledger)), isNull);

    await sync.choose(
      const CalendarChoice(1, '個人', 'me'),
      reminderBookOf(ledger),
    );
    expect(sync.chosen, (1, '個人'));
    final written = await sync.sync(reminderBookOf(ledger));
    expect(written, reminderBookOf(ledger).reminders().length);
    expect(written, greaterThan(0));

    // Moving to another calendar takes them off the first.
    await sync.choose(
      const CalendarChoice(2, '家庭', 'me'),
      reminderBookOf(ledger),
    );
    expect(port.written(1), isEmpty);
    await sync.sync(reminderBookOf(ledger));
    expect(port.written(2), isNotEmpty);

    // Chosen again after a restart of the app.
    expect(CalendarSync(port, directory).chosen, (2, '家庭'));

    expect(await sync.forget(reminderBookOf(ledger)), isTrue);
    expect(port.written(2), isEmpty);
    expect(sync.chosen, isNull);
  });

  test('a sync with nothing changed writes nothing; a change '
      'touches only its event, which keeps its id', () async {
    final ledger = demoLedger();
    final port = FakeCalendars();
    final sync = CalendarSync(port, directory);
    await sync.choose(
      const CalendarChoice(1, '工作', ''),
      reminderBookOf(ledger),
    );
    await sync.sync(reminderBookOf(ledger));
    expect(port.applied, hasLength(1));
    final before = {for (final e in port.written(1)) e.key: e.id};

    // A coffee recorded on cash changes no reminder.
    ledger.entryCommands.add(
      Entry(
        id: 'coffee',
        date: ledger.today,
        type: EntryType.expense,
        amount: 65,
        account: ledger.accounts.all
            .firstWhere((a) => a.kind == AccountKind.cash)
            .id,
        category: '飲食',
      ),
    );
    await sync.sync(reminderBookOf(ledger));
    expect(port.applied, hasLength(1), reason: 'nothing to change');

    // A recurring item renamed: only its own events change, in place.
    final due = reminderBookOf(ledger)
        .reminders()
        .firstWhere((r) => r.recurring != null);
    final item = ledger.recurring.all.firstWhere((r) => r.id == due.recurring);
    ledger.recurringCommands.saveRecurring(item.copyWith(name: '改名了'));
    await sync.sync(reminderBookOf(ledger));
    expect(port.applied, hasLength(2));
    final (_, changes) = port.applied.last;
    expect(changes.insert, isEmpty);
    expect(changes.delete, isEmpty);
    expect(changes.update, isNotEmpty);
    for (final e in changes.update) {
      expect(e.key, startsWith('r:${item.id}:'));
      expect(e.id, before[e.key]);
    }
  });

  test('a sync that would write what the calendar was last given does '
      'not ask the calendar', () async {
    final ledger = demoLedger();
    final port = FakeCalendars();
    final sync = CalendarSync(port, directory);
    await sync.choose(
      const CalendarChoice(1, '工作', ''),
      reminderBookOf(ledger),
    );
    final held = await sync.sync(reminderBookOf(ledger));
    expect(port.reads, 1);

    // A coffee changes no reminder: the calendar is not read again.
    ledger.entryCommands.add(
      Entry(
        id: 'coffee',
        date: ledger.today,
        type: EntryType.expense,
        amount: 65,
        account: ledger.accounts.all
            .firstWhere((a) => a.kind == AccountKind.cash)
            .id,
        category: '飲食',
      ),
    );
    expect(await sync.sync(reminderBookOf(ledger)), held);
    expect(port.reads, 1);

    // A reminder renamed is a change: read, then written.
    final due = reminderBookOf(ledger)
        .reminders()
        .firstWhere((r) => r.recurring != null);
    final item = ledger.recurring.all.firstWhere((r) => r.id == due.recurring);
    ledger.recurringCommands.saveRecurring(item.copyWith(name: '改名了'));
    await sync.sync(reminderBookOf(ledger));
    expect(port.reads, 2);
    expect(port.applied, hasLength(2));

    // Amounts turned on change every event; a book followed afresh reads
    // the calendar again, as the person may have changed it by hand.
    await sync.setAmounts(true, reminderBookOf(ledger));
    expect(port.reads, 3);
    sync.follow(reminderBookOf(ledger));
    await sync.idle;
    await pumpEventQueue();
    expect(port.reads, 4);
    sync.stop();
  });

  test('calendar access taken away still lets the link go', () async {
    final ledger = demoLedger();
    final port = FakeCalendars();
    final sync = CalendarSync(port, directory);
    await sync.choose(
      const CalendarChoice(1, '工作', ''),
      reminderBookOf(ledger),
    );
    await sync.sync(reminderBookOf(ledger));
    port.revoked = true;
    expect(await sync.forget(reminderBookOf(ledger)), isFalse);
    expect(sync.chosen, isNull);
    expect(CalendarSync(port, directory).chosen, isNull);
  });

  test('a calendar out of reach is noted, not thrown, and told', () async {
    final ledger = demoLedger();
    final port = FakeCalendars();
    var told = 0;
    final sync = CalendarSync(port, directory, failed: () => told++);
    await sync.choose(
      const CalendarChoice(1, '工作', ''),
      reminderBookOf(ledger),
    );
    expect(told, 0);
    port.reachable = false;
    expect(await sync.sync(reminderBookOf(ledger)), isNull);
    // The person hears of it (once a run: QuietFailures).
    expect(told, 1);
  });

  test('more changes than the calendar takes at once are made in turns, '
      'until it holds what is wanted', () async {
    final ledger = demoLedger();
    final book = reminderBookOf(ledger);
    final port = FakeCalendars()..takesAtMost = 2;
    final sync = CalendarSync(port, directory);
    await sync.choose(const CalendarChoice(1, '工作', ''), book);
    final wanted = book.reminders().length;
    expect(wanted, greaterThan(4));
    expect(await sync.sync(book), wanted);
    expect(port.written(1), hasLength(wanted));

    // Amounts on, then off again: none keeps its amount.
    await sync.setAmounts(true, book);
    await sync.setAmounts(false, book);
    expect([
      for (final e in port.written(1)) e.title,
    ], everyElement(isNot(contains(RegExp(r'\d')))));

    // Unlinked: all of them go.
    expect(await sync.forget(book), isTrue);
    expect(port.written(1), isEmpty);
  });

  test('a calendar that takes no more says how many it holds, and is asked '
      'again at the next sync', () async {
    final ledger = demoLedger();
    final book = reminderBookOf(ledger);
    final port = FakeCalendars()..takesAtMost = 0;
    final sync = CalendarSync(port, directory);
    await sync.choose(const CalendarChoice(1, '工作', ''), book);
    expect(await sync.sync(book), 0);
    port.takesAtMost = null;
    expect(await sync.sync(book), book.reminders().length);
    expect(port.written(1), hasLength(book.reminders().length));
  });

  group('while the calendar is being read', () {
    late Ledger ledger;
    late ReminderBook book;
    late FakeCalendars port;
    late CalendarSync sync;
    late Completer<void> read;

    setUp(() async {
      ledger = demoLedger();
      book = reminderBookOf(ledger);
      port = FakeCalendars();
      sync = CalendarSync(port, directory);
      await sync.choose(const CalendarChoice(1, '工作', ''), book);
      port.holds = read = Completer<void>();
      sync.follow(book);
      await pumpEventQueue();
      expect(port.reads, 1);
    });
    tearDown(() => sync.stop());

    test('a change kept does not write the events a second time', () async {
      ledger.entryCommands.add(
        Entry(
          id: 'coffee',
          date: ledger.today,
          type: EntryType.expense,
          amount: 65,
          account: ledger.accounts.all
              .firstWhere((a) => a.kind == AccountKind.cash)
              .id,
          category: '飲食',
        ),
      );
      await pumpEventQueue();
      read.complete();
      await sync.idle;
      await pumpEventQueue();
      expect(port.written(1), hasLength(book.dueReminders().length));
    });

    test('opened again meanwhile, the events are written once', () async {
      sync.stop();
      final next = CalendarSync(port, directory)..follow(book);
      addTearDown(next.stop);
      await pumpEventQueue();
      read.complete();
      await next.idle;
      await pumpEventQueue();
      expect(port.written(1), hasLength(book.dueReminders().length));
    });

    test('unlinking takes away what is then written too', () async {
      final gone = sync.forget(book);
      await pumpEventQueue();
      read.complete();
      expect(await gone, isTrue);
      await sync.idle;
      expect(port.written(1), isEmpty);
      expect(sync.chosen, isNull);
    });

    test('another calendar chosen, the one before keeps none', () async {
      final chosen = sync.choose(const CalendarChoice(2, '家庭', ''), book);
      await pumpEventQueue();
      read.complete();
      await chosen;
      await sync.sync(book);
      expect(port.written(1), isEmpty);
      expect(port.written(2), hasLength(book.dueReminders().length));
    });
  });

  test('events leave the amounts out unless turned on, and keep that '
      'choice', () async {
    final ledger = demoLedger();
    final port = FakeCalendars();
    final sync = CalendarSync(port, directory);
    await sync.choose(
      const CalendarChoice(1, '工作', ''),
      reminderBookOf(ledger),
    );
    expect(sync.amounts, isFalse);
    await sync.sync(reminderBookOf(ledger));
    final bare = [for (final e in port.written(1)) e.title];
    for (final title in bare) {
      expect(title, isNot(contains(RegExp(r'\d'))));
    }

    await sync.setAmounts(true, reminderBookOf(ledger));
    expect(CalendarSync(port, directory).amounts, isTrue);
    final withAmounts = [for (final e in port.written(1)) e.title];
    expect(withAmounts, hasLength(bare.length));
    expect(withAmounts.any((t) => RegExp(r'\d').hasMatch(t)), isTrue);
    // The choice stays when the calendar changes.
    await sync.choose(
      const CalendarChoice(2, '家庭', 'me'),
      reminderBookOf(ledger),
    );
    expect(sync.amounts, isTrue);
  });

  test('a file of an earlier version, which wrote amounts unless told '
      'not to, now writes none', () {
    File('${directory.path}/calendar').writeAsStringSync('3\n個人');
    final sync = CalendarSync(FakeCalendars(), directory);
    expect(sync.chosen, (3, '個人'));
    expect(sync.amounts, isFalse);
  });

  test('the file is read once, and again only after a write of its '
      'own', () async {
    final file = File('${directory.path}/calendar')..writeAsStringSync('3\n個人');
    final ledger = demoLedger();
    final sync = CalendarSync(FakeCalendars(), directory);
    expect(sync.chosen, (3, '個人'));
    // Changed behind its back: the answers stay as first read, so the
    // getters a build asks for read no file.
    file.writeAsStringSync('4\n工作\namounts');
    expect(sync.chosen, (3, '個人'));
    expect(sync.amounts, isFalse);
    // Its own write is read back.
    await sync.choose(
      const CalendarChoice(2, '家庭', 'me'),
      reminderBookOf(ledger),
    );
    expect(sync.chosen, (2, '家庭'));
    expect(sync.amounts, isFalse);
    await sync.setAmounts(true, reminderBookOf(ledger));
    expect(sync.amounts, isTrue);
    // And its own delete.
    expect(await sync.forget(reminderBookOf(ledger)), isTrue);
    expect(sync.chosen, isNull);
    expect(sync.amounts, isFalse);
  });
}
