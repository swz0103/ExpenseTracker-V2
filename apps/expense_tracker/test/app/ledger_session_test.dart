import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:expense_tracker/src/app/ledger_session.dart';
import 'package:expense_tracker/src/core/diagnostics/error_log.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/ledger_data_source.dart';
import 'package:expense_tracker/src/core/ledger/persistence/quarantine.dart';
import 'package:expense_tracker/src/core/messages/problem_messages.dart';
import 'package:expense_tracker/src/core/ledger/persistence/upgrade_backup.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault/backup_security.dart';

/// Opening a ledger: load it, apply the inbox, check it, book what is
/// due, each step on its own so one failing leaves the others running.
void main() {
  final today = DateTime.utc(2026, 10, 12);

  Recurring item(String id, int day, {bool auto = false}) => Recurring(
    id: id,
    name: id,
    amount: 500,
    day: day,
    account: 'bank',
    category: '居家',
    auto: auto,
    start: DateTime.utc(2026, 10, day),
  );

  Ledger book({List<Recurring>? recurring, List<Entry> entries = const []}) =>
      Ledger(
        today: today,
        accounts: const [Account('bank', '銀行', AccountKind.bank, 50000)],
        categories: [Category('居家', 'home', 0xFF5B8DB0)],
        entries: entries,
        holdings: const [],
        budgets: const [],
        recurring: recurring ?? [item('rent', 5)],
      );

  InboxItem confirm(String id, String day) => (
    name: '$id-$day.json',
    plain: Uint8List.fromList(
      utf8.encode('{"kind":"confirm","recurring":"$id","day":"$day"}'),
    ),
  );

  /// An inbox holding [items], which notes what was taken out.
  (Future<InboxSource> Function(), List<String>) inbox(List<InboxItem> items) {
    final removed = <String>[];
    return (
      () async => (
        read: () async => items,
        remove: (String name) async => removed.add(name),
      ),
      removed,
    );
  }

  List<String> logged(void Function() run) {
    final before = ErrorLog.instance.entries.length;
    run();
    final all = ErrorLog.instance.entries;
    return [for (final (_, text) in all.take(all.length - before)) text];
  }

  group('bringing the book up first', () {
    final full = UpgradeBackupFailed.of(
      const FileSystemException('', '', OSError('No space left', 28)),
    );

    test('nothing to bring up: nothing held', () async {
      final session = LedgerSession(load: () async => book());
      expect(await session.prepare(), isNull);
    });

    test('held while the copy is not kept; on without it when asked', () async {
      final asked = <bool>[];
      final session = LedgerSession(
        load: () async => book(),
        bringUp: ({required withoutBackup}) async {
          asked.add(withoutBackup);
          return withoutBackup ? null : full;
        },
      );
      expect(await session.prepare(), same(full));
      expect(await session.prepare(), same(full));
      expect(await session.prepare(withoutBackup: true), isNull);
      expect(asked, [false, false, true]);
    });
  });

  test('without an inbox the book opens with nothing to tell', () async {
    final ledger = book();
    final start = await LedgerSession(load: () async => ledger).open();
    expect(start.ledger, same(ledger));
    expect(start.inbox, isNull);
    expect(start.booked, 0);
  });

  test('the rows set aside as the book loaded are told', () async {
    final ledger = book();
    const aside = [
      QuarantinedRow('entry', 'e9', QuarantineReason.newer, version: 3),
    ];
    final start = await LedgerSession(
      load: () async => ledger,
      quarantined: () => aside,
    ).open();
    expect(start.ledger, same(ledger));
    expect(start.quarantined, aside);
  });

  test('a category found renamed comes with what opening found', () async {
    const found = [(id: 'c1', name: '其他支出', into: '雜項', records: 3)];
    final start = await LedgerSession(
      load: () async => book(),
      reconnected: () => found,
    ).open();
    expect(start.reconnected, found);
    final plain = await LedgerSession(load: () async => book()).open();
    expect(plain.reconnected, isEmpty);
  });

  test('the inbox books its confirmations and is emptied', () async {
    final ledger = book();
    final (open, removed) = inbox([confirm('rent', '2026-10-05')]);
    final start = await LedgerSession(
      load: () async => ledger,
      inbox: open,
    ).open();
    expect(start.inbox?.booked, 1);
    expect(ledger.entries.all.single.recurring, 'rent');
    expect(removed, ['rent-2026-10-05.json']);
  });

  test('an empty inbox tells nothing', () async {
    final (open, removed) = inbox(const []);
    final start = await LedgerSession(
      load: () async => book(),
      inbox: open,
    ).open();
    expect(start.inbox, isNull);
    expect(removed, isEmpty);
  });

  test('an inbox that cannot be opened is logged, and the book still opens '
      'and books what is due', () async {
    final ledger = book(recurring: [item('rent', 5, auto: true)]);
    final before = ErrorLog.instance.entries.length;
    final told = <QuietStep>[];
    final start = await LedgerSession(
      load: () async => ledger,
      inbox: () async => throw StateError('sealed for another ledger'),
      failed: told.add,
    ).open();
    expect(start.inbox, isNull);
    expect(told, [QuietStep.autoBooking], reason: 'told, not quiet');
    expect(start.booked, 1);
    expect(ErrorLog.instance.entries.length, before + 1);
    expect(ErrorLog.instance.entries.first.$2, contains('收件匣'));
  });

  test('items marked to book themselves are booked once their day came', () {
    final ledger = book(
      recurring: [item('rent', 5, auto: true), item('gym', 20, auto: true)],
    );
    final session = LedgerSession(load: () async => ledger);
    expect(session.bookDue(ledger).booked, 1);
    // Booked once: coming back the same day books nothing more.
    expect(session.bookDue(ledger).booked, 0);
  });

  test('a record naming an account the book lacks is logged once a kind', () {
    final orphan = Entry(
      id: 'e1',
      date: today,
      type: EntryType.expense,
      amount: 100,
      account: 'gone',
      category: '居家',
    );
    final ledger = book(entries: [orphan, orphan.withId('e2')]);
    final told = <QuietStep>[];
    final session = LedgerSession(load: () async => ledger, failed: told.add);
    final notes = logged(() => session.checkIntegrity(ledger));
    expect(notes.where((n) => n.contains('帳本健檢')), hasLength(1));
    // And the person hears of it.
    expect(told, [QuietStep.integrityCheck]);
    told.clear();
    session.checkIntegrity(book());
    expect(told, isEmpty, reason: 'a whole book is not told of');
  });

  test('the shares of 過往投資 go through a split come since, as the book '
      'opens and as the app comes back', () async {
    Entry bought(String id, String code) => Entry(
      id: id,
      date: DateTime.utc(2024, 1, 5),
      type: EntryType.buy,
      amount: 14000,
      account: pastInvestmentsId,
      category: investmentCategory,
      holding: code,
      shares: 100,
    );
    // 0050 was split one to four in June 2025.
    final ledger = book(entries: [bought('a', '0050')]);
    final session = LedgerSession(load: () async => ledger);
    expect(ledger.holding('0050')!.shares, 100);
    await session.open();
    expect(ledger.holding('0050')!.shares, 400);

    ledger.entryCommands.add(bought('b', '0050'));
    await session.resume(ledger);
    expect(ledger.holding('0050')!.shares, 800);
  });

  test('a split that cannot be put through leaves the book as it was, and '
      'is noted', () {
    Entry trade(String id, EntryType type, String account, DateTime day) =>
        Entry(
          id: id,
          date: day,
          type: type,
          amount: 14000,
          account: account,
          category: investmentCategory,
          holding: '00676R',
          shares: 600,
        );
    // Six shares of it became one in February 2025: with the split, the
    // later sale would take more shares than are left.
    final ledger = book(
      entries: [
        trade('a', EntryType.buy, pastInvestmentsId, DateTime.utc(2024, 1, 5)),
        trade('s', EntryType.sell, 'bank', DateTime.utc(2026, 10, 1)),
      ],
    );
    final notes = logged(
      () => LedgerSession(load: () async => ledger).splitPast(ledger),
    );
    expect(notes.where((n) => n.contains('過往投資的分割')), hasLength(1));
    expect([for (final e in ledger.entries.all) e.id], ['a', 's']);
  });

  group('the inbox while the ledger stays open', () {
    /// What happened, in order: each change kept, each item taken out.
    late List<String> steps;
    late _Disk disk;

    Ledger kept() => Ledger(
      today: today,
      accounts: const [Account('bank', '銀行', AccountKind.bank, 50000)],
      categories: [Category('居家', 'home', 0xFF5B8DB0)],
      entries: const [],
      holdings: const [],
      budgets: const [],
      recurring: [item('rent', 5)],
      dataSource: disk,
    );

    (Future<InboxSource> Function(), List<String>) logged(
      List<InboxItem> items, {
      bool removeFails = false,
    }) {
      final removed = <String>[];
      return (
        () async => (
          read: () async => [
            for (final i in items)
              if (!removed.contains(i.name)) i,
          ],
          remove: (String name) async {
            if (removeFails) throw const FileSystemLike('app stopped');
            steps.add('removed $name');
            removed.add(name);
          },
        ),
        removed,
      );
    }

    setUp(() {
      steps = [];
      disk = _Disk(steps, () => kept());
    });

    test('a bank\'s notice waits in 通知匣, kept before it is taken out; '
        'the rest is told of as before', () async {
      final ledger = kept();
      final (open, removed) = logged([
        (
          name: 'notice-n1.json',
          plain: utf8.encode(
            jsonEncode({
              'kind': 'notice',
              'id': 'n1',
              'from': 'com.cathaybk.mymobibank.android',
              'at': '2026-10-05T10:25',
              'text':
                  r'【刷卡通知】金額NT$75元 卡號末四碼1234於 2026/10/05 10:24'
                  '在早餐店刷卡，點擊查看消費明細',
            }),
          ),
        ),
        confirm('rent', '2026-10-05'),
      ]);
      final session = LedgerSession(load: () async => ledger, inbox: open);
      final outcome = await session.readInbox(ledger);
      expect(outcome?.booked, 1);
      expect(outcome?.review, isEmpty);
      expect(ledger.captures.waiting.single.merchant, '早餐店');
      expect(removed, hasLength(2));
      expect(steps.first, isNot(startsWith('removed')));
    });

    test('purchases booked by themselves are told once, when the book kept '
        'them', () async {
      final ledger = kept();
      final (open, removed) = logged([
        (
          name: 'notice-n1.json',
          plain: utf8.encode(
            jsonEncode({
              'kind': 'notice',
              'id': 'n1',
              'from': 'com.cathaybk.mymobibank.android',
              'at': '2026-10-05T10:25',
              'text':
                  r'【刷卡通知】金額NT$75元 卡號末四碼1234於 2026/10/05 10:24'
                  '在早餐店刷卡，點擊查看消費明細',
            }),
          ),
        ),
      ]);
      final session = LedgerSession(
        load: () async => ledger,
        inbox: open,
        take: (ledger, heard) {
          ledger.captureCommands.hear(heard);
          return (count: heard.length, undo: () {});
        },
      );
      disk.failNext = 1;
      expect((await session.resume(ledger)).selfBooked, isNull);
      expect(removed, isEmpty);
      expect((await session.resume(ledger)).selfBooked?.count, 1);
      expect(removed, ['notice-n1.json']);
    });

    test('coming back books what was confirmed on a notification '
        'meanwhile', () async {
      final ledger = kept();
      final (open, removed) = logged([confirm('rent', '2026-10-05')]);
      final back = await LedgerSession(
        load: () async => ledger,
        inbox: open,
      ).resume(ledger);
      expect(back.inbox?.booked, 1);
      expect(ledger.entries.all.single.recurring, 'rent');
      expect(removed, ['rent-2026-10-05.json']);
    });

    test('an item is taken out only once its booking is kept', () async {
      final ledger = kept();
      final (open, _) = logged([confirm('rent', '2026-10-05')]);
      await LedgerSession(load: () async => ledger, inbox: open).resume(ledger);
      expect(steps, ['kept rent', 'removed rent-2026-10-05.json']);
    });

    test('a booking the book refuses leaves the item, booked once '
        'when next read', () async {
      final ledger = kept();
      final (open, removed) = logged([confirm('rent', '2026-10-05')]);
      final session = LedgerSession(load: () async => ledger, inbox: open);
      disk.failNext = 1;
      final refused = await session.resume(ledger);
      expect(refused.inbox, isNull);
      expect(removed, isEmpty);
      // The book was read back without the booking.
      expect(ledger.entries.all, isEmpty);

      final again = await session.resume(ledger);
      expect(again.inbox?.booked, 1);
      expect(removed, ['rent-2026-10-05.json']);
      expect([for (final e in ledger.entries.all) e.recurring], ['rent']);
    });

    test('stopped after the booking was kept and before the item '
        'was taken out, the next read books nothing twice', () async {
      final ledger = kept();
      final items = [confirm('rent', '2026-10-05')];
      final (stopped, _) = logged(items, removeFails: true);
      await LedgerSession(load: () async => ledger, inbox: stopped).open();
      expect(ledger.entries.all, hasLength(1));

      final (open, removed) = logged(items);
      final start = await LedgerSession(
        load: () async => ledger,
        inbox: open,
      ).open();
      expect(start.inbox?.booked, 0);
      expect(removed, ['rent-2026-10-05.json']);
      expect(ledger.entries.all, hasLength(1));
    });

    test('two reads at once take each item once', () async {
      final ledger = kept();
      final (open, removed) = logged([confirm('rent', '2026-10-05')]);
      final session = LedgerSession(load: () async => ledger, inbox: open);
      final both = await Future.wait([
        session.readInbox(ledger),
        session.readInbox(ledger),
      ]);
      expect([for (final o in both) o?.booked], [1, null]);
      expect(removed, ['rent-2026-10-05.json']);
      expect(ledger.entries.all, hasLength(1));
    });
  });
}

/// A failure of the phone's files, as when the app is stopped.
final class FileSystemLike implements Exception {
  const FileSystemLike(this.message);
  final String message;
}

/// Where the ledger keeps its changes: notes each in [steps], refuses the
/// next [failNext], and reads back a book as [load] makes it.
final class _Disk implements LedgerDataSource {
  _Disk(this.steps, this._fresh);

  final List<String> steps;
  final Ledger Function() _fresh;
  var failNext = 0;

  @override
  Future<void> keep(WriteBatch batch) async {
    await Future<void>.delayed(Duration.zero);
    if (failNext > 0) {
      failNext--;
      throw const DataSourceException('disk full');
    }
    steps.add('kept ${[for (final e in batch.entries) e.recurring].join(',')}');
  }

  @override
  Future<Ledger> load() async => _fresh();
}
