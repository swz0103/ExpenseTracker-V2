import 'dart:async';

import 'package:expense_tracker/src/app/mail_book.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/captures/model/mail_box.dart';
import 'package:expense_tracker/src/features/captures/model/mail_feed.dart';
import 'package:expense_tracker/src/features/captures/model/mail_settings.dart';
import 'package:expense_tracker/src/features/captures/model/self_booked.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../baseline/baseline_ledger.dart';
import '../../../support/captures.dart';
import '../../../support/gmail.dart';

/// The bank's mails, read from the person's Gmail into 通知匣.
void main() {
  final today = day(2026, 12, 21);
  late FakeGmail gmail;
  late MailSettings settings;
  late Ledger? ledger;
  late DateTime now;
  late bool shared;
  late String? token;
  late List<String> revoked;
  late SelfBooked? Function(Ledger ledger, List<Capture> heard) take;
  late List<SelfBooked> told;

  setUp(() {
    gmail = FakeGmail();
    settings = MailSettings();
    ledger = ledgerOf(today: today, entries: const []);
    now = DateTime.utc(2026, 12, 21, 9);
    shared = false;
    token = 'token';
    revoked = [];
    take = (ledger, heard) {
      ledger.captureCommands.hear(heard);
      return null;
    };
    told = [];
  });

  MailFeed feedOf({bool disposed = false}) {
    final feed = MailFeed(
      settings,
      MailBox(
        gmail,
        token: ({required interactive}) async => token,
        forget: (_) async {},
        revoke: (t) async => revoked.add(t),
      ),
      book: () => mailBookOf(ledger, take),
      told: told.add,
      leaveShared: () => shared,
      clock: () => now,
    );
    if (!disposed) addTearDown(feed.dispose);
    return feed;
  }

  List<int> waiting() => [for (final c in ledger!.captures.waiting) c.amount];

  /// The day the last search went back to.
  DateTime searchedFrom() => DateTime.fromMillisecondsSinceEpoch(
    int.parse(gmail.searches.last.split('after:').last) * 1000,
    isUtc: true,
  );

  test('off, Gmail is asked nothing', () async {
    final feed = feedOf();
    await feed.refresh(force: true);
    expect((feed.offered, feed.on, feed.stuck), (true, false, false));
    expect(gmail.searches, isEmpty);
  });

  test('connected, it is on, and the last seven days are read', () async {
    gmail.mails = {
      'm2': cathayMail([('16:19', 160), ('16:19', 160)]),
      'm1': cathayMail([('9:05', 60)]),
    };
    final feed = feedOf();
    final told = <bool>[];
    feed.addListener(() => told.add(feed.busy));
    await feed.connect();
    expect((feed.on, feed.problem, feed.stuck), (true, null, false));
    expect(told, [true, false]);
    expect(searchedFrom(), day(2026, 12, 14));
    // The earliest first, and two alike in one mail are two.
    expect(gmail.opened, ['m1', 'm2']);
    expect(waiting(), unorderedEquals([60, 160, 160]));
    expect(settings.readOn, today);
  });

  test('a mail read before is not opened again, booked or not', () async {
    gmail.mails = {
      'm1': cathayMail([('9:05', 60), ('12:00', 90)]),
    };
    final feed = feedOf();
    await feed.connect();
    ledger!.captureCommands.ignore([
      for (final c in ledger!.captures.waiting) c.id,
    ]);
    gmail.mails = {
      'm2': cathayMail([('16:19', 160)]),
      ...gmail.mails,
    };
    await feed.refresh(force: true);
    expect(gmail.opened, ['m1', 'm2']);
    expect(waiting(), [160]);
  });

  test('a purchase its notice told of is the same one', () async {
    ledger!.captureCommands.hear([
      captureOf('n', amount: 60, merchant: ''),
      captureOf('o', amount: 60, at: DateTime.utc(2026, 12, 20, 16, 54)),
    ]);
    gmail.mails = {
      'm': cathayMail([('16:53', 60), ('16:53', 60)]),
    };
    await feedOf().connect();
    final all = ledger!.captures.waiting;
    expect(all, hasLength(2));
    expect([for (final c in all) c.kind], ['餐飲', '餐飲']);
    expect([for (final c in all) c.sources.length], [2, 2]);
    // Both places of the mail are known: it is not opened again.
    await feedOf().refresh();
    expect(gmail.opened, ['m']);
  });

  test('it is asked once an hour, and from the day before it last was, or '
      'thirty days back', () async {
    settings.turnOn(day(2026, 9, 1));
    final feed = feedOf();
    await feed.refresh();
    expect(searchedFrom(), day(2026, 9, 1), reason: 'never read yet');
    now = now.add(const Duration(minutes: 59));
    await feed.refresh();
    expect(gmail.searches, hasLength(1));
    now = now.add(const Duration(minutes: 1));
    await feed.refresh();
    // What a book restored from a backup lacks is read again.
    expect(searchedFrom(), day(2026, 11, 21));
    settings.readUpTo(day(2026, 10, 10));
    await feed.refresh(force: true);
    expect(searchedFrom(), day(2026, 10, 9), reason: 'away for long');
  });

  test('the month\'s e-invoices are read from the file sent along, the last '
      'mail looked for from longer ago', () async {
    gmail.invoices = {
      'i': invoiceMail([('AB00000001', 65), ('AB00000002', 120)]),
    };
    final feed = feedOf();
    await feed.connect();
    expect(waiting(), [65, 120]);
    expect(
      [for (final c in ledger!.captures.waiting) c.invoice],
      ['拿鐵 發票 AB00000001', '拿鐵 發票 AB00000002'],
    );
    final from = gmail.invoiceSearches.single.split('after:').last;
    expect(
      DateTime.fromMillisecondsSinceEpoch(int.parse(from) * 1000, isUtc: true),
      day(2026, 11, 20),
    );
    await feed.refresh(force: true);
    expect(gmail.opened, ['i']);
  });

  test(
    'one whose e-invoices the book has already is not opened again',
    () async {
      // Nothing of it is kept, as when all were scanned.
      take = (_, _) => null;
      gmail.invoices = {
        'i': invoiceMail([('AB00000001', 65)]),
      };
      final feed = feedOf();
      await feed.connect();
      await feed.refresh(force: true);
      expect(gmail.opened, ['i']);
    },
  );

  test('a mail that is none after all is left, and not opened twice', () async {
    gmail.mails = {
      'a': cathayMail([('9:05', 60)], from: 'a@example.com'),
      'b': cathayMail([('9:05', 60)], subject: '電子帳單'),
    };
    final feed = feedOf();
    await feed.connect();
    await feed.refresh(force: true);
    expect(waiting(), isEmpty);
    expect(gmail.opened, ['b', 'a']);
    expect(feed.problem, isNull);
  });

  test('one that cannot be read is told once, and holds up no other', () async {
    gmail.mails = {
      'm2': cathayMail([('9:05', 60)]),
      'm1': {'internalDate': '5'},
    };
    final feed = feedOf();
    await feed.connect();
    await feed.refresh(force: true);
    expect(gmail.opened, ['m1', 'm2']);
    expect(waiting(), unorderedEquals([0, 60]));
    expect(ledger!.captures.byId('m1.0')?.text, '消費彙整通知');
    expect(feed.problem, isNull);
  });

  test('not allowed, it is not turned on, and says so', () async {
    token = null;
    final feed = feedOf();
    await feed.connect();
    expect((feed.on, feed.stuck, feed.problem), (false, true, '要重新允許讀信'));
    expect(gmail.searches, isEmpty);
    token = 'token';
    await feed.connect();
    expect((feed.on, feed.stuck, feed.problem), (true, false, null));
  });

  test('what Gmail says no to is told apart from being offline', () async {
    settings.turnOn(day(2026, 12, 14));
    final feed = feedOf();
    gmail.down = FakeGmail.offline;
    await feed.refresh();
    expect((feed.stuck, feed.problem), (false, '沒有連上，稍後再試'));
    expect(settings.readOn, isNull);
    gmail.down = null;
    gmail.mails = {'m': 500};
    await feed.refresh(force: true);
    expect((feed.stuck, feed.problem), (true, 'Gmail 沒有給信，稍後再試'));
    // The same mail is asked for again the next time.
    gmail.mails = {
      'm': cathayMail([('9:05', 60)]),
    };
    await feed.refresh(force: true);
    expect((feed.stuck, feed.problem), (false, null));
    expect(waiting(), [60]);
    token = null;
    // The access held is dropped by a refusal, and not given again.
    gmail.mails = {'n': 401};
    await feed.refresh(force: true);
    expect((feed.on, feed.stuck, feed.problem), (true, true, '要重新允許讀信'));
  });

  test('stopped, nothing more is read and the leave is given back', () async {
    final feed = feedOf();
    await feed.connect();
    gmail.searches.clear();
    var told = 0;
    feed.addListener(() => told++);
    await feed.disconnect();
    expect((feed.on, told, settings.since), (false, 1, null));
    expect(revoked, ['token']);
    await feed.refresh(force: true);
    expect(gmail.searches, isEmpty);
  });

  test('stopped while Drive uses the leave, it stays with Google', () async {
    shared = true;
    final feed = feedOf();
    await feed.connect();
    await feed.disconnect();
    expect(feed.on, isFalse);
    expect(revoked, isEmpty);
  });

  test('before the ledger is open, or once it is locked, nothing is '
      'read', () async {
    settings.turnOn(day(2026, 12, 14));
    final open = ledger!;
    ledger = null;
    await feedOf().refresh();
    expect(gmail.searches, isEmpty);
    ledger = open;
    gmail
      ..mails = {
        'm': cathayMail([('9:05', 60)]),
      }
      ..held = Completer();
    for (final searches in [1, 2]) {
      final feed = feedOf(disposed: true);
      final reading = feed.refresh();
      await pumpEventQueue();
      expect(gmail.searches, hasLength(searches));
      if (searches == 2) {
        // Let go as the mail is on its way, rather than the search.
        final search = gmail.held!;
        gmail.held = Completer();
        search.complete();
        await pumpEventQueue();
        expect(gmail.opened, ['m']);
      }
      feed.dispose();
      gmail.held!.complete();
      await reading;
      gmail.held = Completer();
    }
    expect(open.captures.all, isEmpty);
    expect(settings.readOn, isNull);
  });

  test('stopped as it reads, it stays off', () async {
    gmail
      ..mails = {
        'm': cathayMail([('9:05', 60)]),
      }
      ..held = Completer();
    settings.turnOn(day(2026, 12, 14));
    final feed = feedOf();
    final reading = feed.refresh();
    await pumpEventQueue();
    await feed.disconnect();
    gmail.held!.complete();
    await reading;
    expect(waiting(), isEmpty);
    expect((feed.on, settings.readOn), (false, null));
  });

  group('what is booked by itself', () {
    late List<int> undone;
    setUp(() {
      undone = [];
      take = (ledger, heard) {
        ledger.captureCommands.hear(heard);
        final sum = heard.first.amount;
        return (count: heard.length, undo: () => undone.add(sum));
      };
      gmail.mails = {
        'm2': cathayMail([('16:19', 160)]),
        'm1': cathayMail([('9:05', 60), ('12:00', 90)]),
      };
    });

    test('of all the mails read is told once, as one', () async {
      await feedOf().connect();
      expect(told.single.count, 3);
      told.single.undo();
      expect(undone, [160, 60]);
    });

    test('is told also when a later mail stops the run', () async {
      gmail.mails['m2'] = FakeGmail.offline;
      final feed = feedOf();
      await feed.connect();
      expect(told.single.count, 2);
      expect(feed.problem, isNotNull);
    });

    test('is not told once the ledger is closed', () async {
      gmail.held = Completer();
      settings.turnOn(day(2026, 12, 14));
      final feed = feedOf(disposed: true);
      final reading = feed.refresh();
      await pumpEventQueue();
      feed.dispose();
      gmail.held!.complete();
      await reading;
      expect(told, isEmpty);
    });
  });
}
