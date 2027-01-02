import 'dart:async';
import 'dart:io';

import 'package:domain/testing.dart' show writtenPdf;
import 'package:expense_tracker/src/app/ledger_captures.dart';
import 'package:expense_tracker/src/app/mail_book.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/platform/bounded_https.dart';
import 'package:expense_tracker/src/core/platform/unpacked.dart';
import 'package:expense_tracker/src/features/captures/model/mail_box.dart';
import 'package:expense_tracker/src/features/captures/model/mail_feed.dart';
import 'package:expense_tracker/src/features/captures/model/mail_settings.dart';
import 'package:expense_tracker/src/features/captures/model/self_booked.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_captures/ledger_captures.dart'
    show CapturesBook, MailLock, MailReader;

import '../../../baseline/baseline_ledger.dart';
import '../../../support/captures.dart';
import '../../../support/gmail.dart';
import '../../../support/statement_pdf.dart';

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

  MailFeed feedOf({bool disposed = false, CapturesBook? book}) {
    final feed = MailFeed(
      settings,
      MailBox(
        gmail,
        token: ({required interactive}) async => token,
        forget: (_) async {},
        revoke: (t) async => revoked.add(t),
      ),
      book: () => book == null
          ? mailBookOf(ledger, take)
          : (captures: book, take: (heard) => take(ledger!, heard)),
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
      captureOf('o', amount: 60, at: DateTime.utc(2026, 12, 20, 10, 25)),
    ]);
    gmail.mails = {
      'm': cathayMail([('10:24', 60), ('10:24', 60)]),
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

  test('one too large to come is told once, and the later ones come', () async {
    gmail.mails = {
      'm2': cathayMail([('9:05', 60)]),
      'm1': AnswerTooLarge(5, Uri.https('gmail.googleapis.com')),
    };
    final feed = feedOf();
    await feed.connect();
    await feed.refresh(force: true);
    expect(gmail.opened, ['m1', 'm2']);
    expect(waiting(), unorderedEquals([0, 60]));
    expect(ledger!.captures.byId('m1.0')?.text, '消費彙整通知');
    expect((feed.problem, settings.readOn), (null, today));
  });

  test('one its reading breaks on is told once, and the later ones '
      'come', () async {
    settings
      ..turnOn(day(2026, 12, 14))
      ..openBillsWith(billPassword);
    gmail
      ..mails = {
        'm': cathayMail([('9:05', 60)]),
      }
      ..bills = {'b2': billMail(const []), 'b1': billMail(billFile)};
    final feed = feedOf(book: _NoCards(LedgerCaptures(ledger!)));
    await feed.refresh();
    await feed.refresh(force: true);
    expect(gmail.opened, ['m', 'b1', 'b2']);
    expect(
      {for (final c in ledger!.captures.waiting) c.id: c.text},
      {
        'm.0': null,
        for (final id in ['b1.0', 'b2.0']) id: '國泰世華銀行信用卡2026年12月電子帳單',
      },
    );
    expect((feed.problem, settings.readOn), (null, today));
  });

  test('one Gmail fails to give holds up no other; it is asked for three '
      'times, then told as unread', () async {
    gmail.mails = {
      'm3': cathayMail([('9:05', 60)]),
      'm2': 500,
      'm1': cathayMail([('9:06', 70)]),
    };
    final feed = feedOf();
    await feed.connect();
    expect(waiting(), unorderedEquals([70, 60]));
    expect((feed.stuck, feed.problem), (true, 'Gmail 沒有給信，稍後再試'));
    expect(settings.readOn, isNull);
    await feed.refresh(force: true);
    expect(feed.problem, isNotNull);
    await feed.refresh(force: true);
    expect(waiting(), unorderedEquals([70, 60, 0]));
    expect(ledger!.captures.byId('m2.0')?.text, '消費彙整通知');
    expect((feed.stuck, feed.problem), (false, null));
    expect(settings.readOn, today);
    await feed.refresh(force: true);
    expect(gmail.opened, ['m1', 'm2', 'm3', 'm2', 'm2']);
  });

  test('when Gmail gives none of them, the run stops after three', () async {
    gmail
      ..mails = {for (var i = 9; i > 0; i--) 'm$i': 500}
      ..invoices = {'i': 500};
    final feed = feedOf();
    await feed.connect();
    expect(gmail.opened, ['m1', 'm2', 'm3']);
    expect(feed.problem, 'Gmail 沒有給信，稍後再試');
    expect(waiting(), isEmpty);
  });

  test('when Gmail is asked too often the run stops at once, and no mail is '
      'blamed for it', () async {
    gmail.mails = {
      'm2': cathayMail([('9:05', 60)]),
      'm1': 429,
    };
    final feed = feedOf();
    for (var i = 0; i < 4; i++) {
      await feed.connect();
    }
    expect(gmail.opened, ['m1', 'm1', 'm1', 'm1']);
    expect(waiting(), isEmpty);
    expect(feed.problem, 'Gmail 沒有給信，稍後再試');
  });

  test('one deleted since it was found is passed over', () async {
    gmail.mails = {
      'm2': cathayMail([('9:05', 60)]),
      'm1': 404,
    };
    final feed = feedOf();
    await feed.connect();
    expect(waiting(), [60]);
    expect(feed.problem, isNull);
  });

  test('one that ended the app three times as it was read is not read '
      'again', () async {
    gmail.mails = {
      'm2': cathayMail([('9:05', 60)]),
      'm1': cathayMail([('9:06', 70)]),
    };
    settings
      ..tryMail('m1')
      ..tryMail('m1');
    final feed = feedOf();
    await feed.connect();
    expect(waiting(), unorderedEquals([70, 60]), reason: 'twice is not it');
    expect(settings.triesOf('m1'), 0);
    gmail.mails = {
      'm3': cathayMail([('9:07', 80)]),
      ...gmail.mails,
    };
    for (var i = 0; i < 3; i++) {
      settings.tryMail('m3');
    }
    await feed.refresh(force: true);
    expect(ledger!.captures.byId('m3.0')?.text, '消費彙整通知');
    expect(settings.triesOf('m3'), 0);
    expect(gmail.opened, ['m1', 'm2']);
  });

  test('the screen goes on while a long mail is read', () async {
    gmail.mails = {
      'm': cathayMail([('9:05', 60)], shop: '<p>早餐店</p>' * 150000),
    };
    final feed = feedOf();
    var drawn = 0;
    final frames = Timer.periodic(
      const Duration(milliseconds: 1),
      (_) => drawn++,
    );
    addTearDown(frames.cancel);
    await feed.connect();
    expect(ledger!.captures.waiting, hasLength(1));
    // Read on the screen's thread, it is drawn between its steps alone.
    expect(drawn, greaterThan(30));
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

  group("the card's bill", () {
    List<(int, String)> asked() => [
      for (final c in ledger!.captures.waiting) (c.amount, c.merchant),
    ];
    setUp(() => gmail.bills = {'b': billMail(billFile)});

    test('is not looked for without its password', () async {
      final feed = feedOf();
      await feed.connect();
      expect(feed.bill, MailLock.shut);
      expect(gmail.billSearches, isEmpty);
    });

    test('opens with it, and what the book lacks is asked about', () async {
      ledger!.captureCommands.hear([
        captureOf('n', amount: 75, merchant: '', at: day(2026, 12, 5)),
      ]);
      final feed = feedOf();
      await feed.connect();
      await feed.openBills(' a123456789 ');
      expect((feed.bill, feed.problem), (MailLock.open, null));
      expect(settings.passwordOf(MailReader.cathayBill), billPassword);
      expect(
        asked(),
        unorderedEquals([
          (75, '早餐店'),
          (6, '國外交易手續費'),
          (390, 'STREAM*SHOW'),
          (380, '測試書店'),
        ]),
      );
      expect(ledger!.captures.byId('n')!.sources, hasLength(2));
      // The 75 had been heard of, the other three not.
      expect(feed.billFound, (fresh: 3, known: 1));
      // The last one may have come a month ago.
      final from = gmail.billSearches.last.split('after:').last;
      expect(
        DateTime.fromMillisecondsSinceEpoch(
          int.parse(from) * 1000,
          isUtc: true,
        ).isBefore(day(2026, 11, 22)),
        isTrue,
      );
      await feed.refresh(force: true);
      expect(gmail.opened, ['b']);
    });

    test('with a wrong one is let be, the password asked for again', () async {
      gmail.mails = {
        'm': cathayMail([('9:05', 60)]),
      };
      final feed = feedOf();
      await feed.connect();
      await feed.openBills('B123456789');
      expect((feed.bill, feed.problem), (MailLock.wrong, null));
      expect(
        (settings.passwordOf(MailReader.cathayBill), settings.billRead),
        (null, null),
      );
      expect(waiting(), [60]);
      gmail.billSearches.clear();
      await feed.refresh(force: true);
      expect(gmail.billSearches, isEmpty);
      await feed.openBills(billPassword);
      expect(feed.bill, MailLock.open);
      expect(waiting(), hasLength(5));
    });

    /// A bill's file that [password] opens, or none needs to.
    List<int> lockedWith(String? password) => writtenPdf(
      [
        [(40, 700, '綜合對帳單', 50)],
      ],
      pack: zlib.encode,
      password: password,
    );
    const subject = '國泰世華銀行信用卡2026年12月電子帳單';
    Map<String, (String?, bool)> unread() => {
      for (final c in ledger!.captures.waiting)
        if (c.amount == 0) c.id: (c.text, c.unverified),
    };

    test('locked with something else shuts out no other, whichever comes '
        'first', () async {
      for (final order in [
        ['b', 'x'],
        ['x', 'b'],
      ]) {
        ledger = ledgerOf(today: today);
        settings = MailSettings();
        gmail.bills = {
          for (final id in order)
            id: id == 'b'
                ? billMail(billFile)
                : billMail(lockedWith('B123456789'), over: []),
        };
        final feed = feedOf();
        await feed.connect();
        await feed.openBills(billPassword);
        expect(feed.bill, MailLock.open, reason: '$order');
        expect(settings.passwordOf(MailReader.cathayBill), billPassword);
        expect(ledger!.captures.waiting, hasLength(5));
        expect(unread(), {'x.0': (subject, true)});
        await feed.refresh(force: true);
        expect(ledger!.captures.waiting, hasLength(5));
      }
    });

    test('opened once, its password is kept when another does not '
        'open', () async {
      final feed = feedOf();
      await feed.connect();
      await feed.openBills(billPassword);
      gmail.bills = {'x': billMail(lockedWith('B123456789'))};
      // As at a later start.
      final later = feedOf();
      await later.refresh(force: true);
      expect((later.bill, later.problem), (MailLock.open, null));
      expect(settings.passwordOf(MailReader.cathayBill), billPassword);
      expect(unread(), {'x.0': (subject, false)});
      gmail.opened.clear();
      await later.refresh(force: true);
      expect(gmail.opened, isEmpty);
    });

    test('that needs no password shows none to be right', () async {
      gmail.bills = {
        'b': billMail(billFile),
        'x': billMail(lockedWith(null), over: []),
      };
      final feed = feedOf();
      await feed.connect();
      await feed.openBills('B123456789');
      expect(
        (feed.bill, settings.passwordOf(MailReader.cathayBill)),
        (MailLock.wrong, null),
      );
      expect(unread(), {'x.0': (subject, true)});
      await feed.openBills(billPassword);
      expect(feed.bill, MailLock.open);
      expect(ledger!.captures.waiting, hasLength(5));
    });

    test('that did not come is waited for before its password is called '
        'wrong', () async {
      gmail.bills = {'b': 500, 'x': billMail(lockedWith('B123456789'))};
      final feed = feedOf();
      await feed.connect();
      await feed.openBills(billPassword);
      expect(
        (feed.bill, settings.passwordOf(MailReader.cathayBill)),
        (MailLock.open, billPassword),
      );
      expect(ledger!.captures.waiting, isEmpty);
      gmail.bills['b'] = billMail(billFile);
      await feed.refresh(force: true);
      expect(feed.bill, MailLock.open);
      expect(unread(), {'x.0': (subject, false)});
      expect(ledger!.captures.waiting, hasLength(5));
    });

    test('that tells nothing new is not fetched again, at the next start '
        'either', () async {
      take = (_, heard) => null;
      ledger = ledgerOf(
        today: today,
        entries: [
          for (final (id, date, amount) in [
            ('a', 5, 75),
            ('b', 6, 6),
            ('c', 6, 390),
            ('d', 8, 380),
          ])
            Entry(
              id: id,
              date: day(2026, 12, date),
              type: EntryType.expense,
              amount: amount,
              account: 'cash',
              category: '餐飲',
              merchant: '',
              note: '',
            ),
        ],
      );
      settings
        ..turnOn(day(2026, 12, 14))
        ..openBillsWith(billPassword);
      await feedOf().refresh();
      expect(gmail.opened, ['b']);
      expect(settings.billRead, 'b');
      await feedOf().refresh();
      expect(gmail.opened, ['b']);
    });

    test('is not read any more once let go of, or with the reading', () async {
      final feed = feedOf();
      await feed.connect();
      await feed.openBills(billPassword);
      final searched = gmail.billSearches.length;
      await feed.openBills(null);
      expect(
        (feed.bill, settings.passwordOf(MailReader.cathayBill)),
        (MailLock.shut, null),
      );
      expect(gmail.billSearches, hasLength(searched));
      await feed.openBills('B123456789');
      await feed.disconnect();
      expect(
        (feed.bill, settings.passwordOf(MailReader.cathayBill)),
        (MailLock.shut, null),
      );
    });

    test(
      'made to fill the memory is refused, and told by its subject',
      () async {
        final feed = feedOf();
        await feed.connect();
        gmail.bills = {'b': billMail(_swollenPdf())};
        await feed.openBills(billPassword);
        expect(ledger!.captures.waiting.single.text, '國泰世華銀行信用卡2026年12月電子帳單');
      },
    );
  });

  group("the broker's statements", () {
    const bills = MailReader.cathayBill;
    const trades = MailReader.cathayTrades;
    const opens = 'C123456789';
    List<Object?> told() => [
      for (final c in ledger!.captures.waiting)
        switch (c.trade) {
          final trade? => (c.id, trade.name, trade.shares, trade.sell),
          null => (c.id, c.text),
        },
    ];
    DateTime from(List<String> searches) => DateTime.fromMillisecondsSinceEpoch(
      int.parse(searches.last.split('after:').last) * 1000,
      isUtc: true,
    );
    setUp(
      () => gmail.statements = {
        's': statementMail(statementPdf(const [boughtRow, soldRow])),
      },
    );

    test('are asked of Gmail only once the person has them read', () async {
      gmail.bills = {'b': billMail(billFile)};
      final feed = feedOf();
      await feed.connect();
      await feed.openBills(billPassword);
      expect((feed.tradesOn, feed.trades), (false, MailLock.shut));
      expect(feed.tradesFound, isNull);
      expect(gmail.statementSearches, isEmpty);
      expect(settings.plainFields.keys, isNot(contains('tradesSince')));
    });

    test('open with their password, and every trade waits to be '
        'confirmed', () async {
      final feed = feedOf();
      await feed.connect();
      await feed.openTrades(' c123456789 ');
      expect((feed.tradesOn, feed.trades), (true, MailLock.open));
      expect((feed.problem, feed.tradesFound), (null, 2));
      expect(settings.passwordOf(trades), opens);
      expect(
        told(),
        unorderedEquals([
          ('s.0', '範例電子', 1000, false),
          ('s.1', '測試金控', 300, true),
        ]),
      );
      final first = ledger!.captures.byId('s.0')!;
      expect(first.at, day(2026, 12, 18));
      expect(first.unverified, isFalse);
      expect(first.trade!.settles, day(2026, 12, 22));
      expect(ledger!.entries.all, isEmpty);
      await feed.refresh(force: true);
      expect(gmail.opened, ['s']);
    });

    test('are read a month back at most, and no longer ago than any '
        'mail', () async {
      final feed = feedOf();
      await feed.connect();
      await feed.openTrades(opens);
      // Gmail was turned on today, for the last seven days.
      expect(from(gmail.statementSearches), day(2026, 12, 14));
      settings = MailSettings()
        ..turnOn(day(2026, 6, 1))
        ..readUpTo(day(2026, 12, 20));
      final later = feedOf();
      await later.openTrades(opens);
      expect(from(gmail.statementSearches), day(2026, 11, 21));
      // The app was not opened for months: from there on, but not before.
      settings.readUpTo(day(2026, 8, 1));
      await later.refresh(force: true);
      expect(from(gmail.searches), day(2026, 7, 31));
      expect(from(gmail.statementSearches), day(2026, 11, 21));
    });

    test('with a wrong password are let be, and nothing else with '
        'them', () async {
      gmail.bills = {'b': billMail(billFile)};
      final feed = feedOf();
      await feed.connect();
      await feed.openBills(billPassword);
      await feed.openTrades('B123456789');
      expect((feed.trades, feed.bill), (MailLock.wrong, MailLock.open));
      expect((feed.tradesOn, feed.problem), (true, null));
      expect(
        (settings.passwordOf(trades), settings.passwordOf(bills)),
        (null, billPassword),
      );
      expect(settings.hasOpened(bills), isTrue);
      // The bill's own password was not tried in its place.
      expect(told().whereType<(String, String, int, bool)>(), isEmpty);
      final searched = gmail.statementSearches.length;
      await feed.refresh(force: true);
      expect(gmail.statementSearches, hasLength(searched));
      // As at the next start: it is still to be given.
      final later = feedOf();
      expect((later.tradesOn, later.trades), (true, MailLock.shut));
      await later.openTrades(opens);
      expect((later.trades, later.tradesFound), (MailLock.open, 2));
    });

    test("are left alone by a wrong password of the bill's", () async {
      gmail.bills = {'b': billMail(billFile)};
      final feed = feedOf();
      await feed.connect();
      await feed.openTrades(opens);
      await feed.openBills('B123456789');
      expect((feed.trades, feed.bill), (MailLock.open, MailLock.wrong));
      expect(settings.passwordOf(trades), opens);
      expect(settings.passwordOf(bills), isNull);
      await feed.openBills(null);
      expect(feed.trades, MailLock.open);
    });

    test("take the bill's password when told to, as a copy", () async {
      gmail.statements = {
        's': statementMail(
          statementPdf(const [boughtRow], password: billPassword),
        ),
      };
      final feed = feedOf();
      await feed.connect();
      // None is there yet.
      await feed.openTradesAsBills();
      expect(feed.tradesOn, isFalse);
      await feed.openBills(billPassword);
      await feed.openTradesAsBills();
      expect((feed.trades, feed.tradesFound), (MailLock.open, 1));
      await feed.openBills(null);
      expect(feed.trades, MailLock.open);
      expect(settings.passwordOf(trades), billPassword);
    });

    test('from who may not be the broker say so; from elsewhere they are '
        'not read', () async {
      gmail.statements = {
        'x': statementMail(statementPdf(const [boughtRow]), over: []),
        'y': statementMail(
          statementPdf(const [soldRow]),
          from: 'a@cathaysec.com.tw.example',
        ),
      };
      final feed = feedOf();
      await feed.connect();
      await feed.openTrades(opens);
      final only = ledger!.captures.waiting.single;
      expect((only.id, only.unverified), ('x.0', true));
    });

    test('that say nothing that can be read are told, without a word of '
        'theirs', () async {
      for (final (file, text) in [
        (statementPdf(const []), '對帳單裡沒有交易'),
        (statementPdf(const [], headed: false), '日對帳單讀不出來，請看原信'),
        (const <int>[], '日對帳單讀不出來，請看原信'),
        ('not a PDF'.codeUnits, '日對帳單讀不出來，請看原信'),
        (statementPdf(const [boughtRow]).sublist(0, 400), '日對帳單讀不出來，請看原信'),
        (_swollenPdf(), '日對帳單讀不出來，請看原信'),
      ]) {
        ledger = ledgerOf(today: today, entries: const []);
        settings = MailSettings()..turnOn(day(2026, 12, 14));
        // Beside one that shows the password to be right.
        gmail.statements = {
          'z': statementMail(file),
          's': statementMail(statementPdf(const [boughtRow])),
        };
        final feed = feedOf();
        await feed.openTrades(opens);
        expect(feed.trades, MailLock.open, reason: text);
        final other = ledger!.captures.waiting.singleWhere(
          (c) => c.trade == null,
        );
        expect(other.text, text);
      }
    });

    test('do not have the last bill fetched again', () async {
      take = (_, heard) => null;
      // Found by the search, but from elsewhere.
      gmail.statements = {
        'y': statementMail(
          statementPdf(const [soldRow]),
          from: 'a@cathaysec.com.tw.example',
        ),
      };
      settings
        ..turnOn(day(2026, 12, 14))
        ..openBillsWith(billPassword)
        ..readBill('b');
      await feedOf().openTrades(opens);
      expect(gmail.opened, ['y']);
      expect(settings.billRead, 'b');
    });

    test('are not read any more once turned off, or with the '
        'reading', () async {
      final feed = feedOf();
      await feed.connect();
      await feed.openTrades(opens);
      final searched = gmail.statementSearches.length;
      await feed.openTrades(null);
      expect((feed.tradesOn, feed.trades), (false, MailLock.shut));
      await feed.refresh(force: true);
      expect(gmail.statementSearches, hasLength(searched));
      await feed.openTrades('B123456789');
      await feed.disconnect();
      expect((feed.tradesOn, feed.trades), (false, MailLock.shut));
      expect(settings.passwordOf(trades), isNull);
    });

    test('before the ledger is open are not turned on', () async {
      settings.turnOn(day(2026, 12, 14));
      final open = ledger;
      ledger = null;
      final feed = feedOf();
      await feed.openTrades(opens);
      expect(feed.tradesOn, isFalse);
      ledger = open;
      await feed.openTrades(opens);
      expect(feed.tradesOn, isTrue);
    });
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

/// A book that breaks as a bill is held against it.
final class _NoCards implements CapturesBook {
  const _NoCards(this._book);

  final CapturesBook _book;

  @override
  List<Capture> get waiting => _book.waiting;

  @override
  List<Capture> get done => _book.done;

  @override
  DateTime get today => _book.today;

  @override
  Object? noSuchMethod(Invocation invocation) => throw StateError('broken');
}

/// A PDF of a page that unpacks to more than a mail's file may.
List<int> _swollenPdf() {
  final packed = zlib.encode(List.filled(mostUnpacked + 1, 0x20));
  final objects = [
    '<< /Type /Catalog /Pages 2 0 R >>'.codeUnits,
    '<< /Type /Pages /Kids [3 0 R] /Count 1 >>'.codeUnits,
    '<< /Type /Page /Parent 2 0 R /Contents 4 0 R >>'.codeUnits,
    [
      ...'<< /Filter /FlateDecode /Length ${packed.length} >> stream\n'
          .codeUnits,
      ...packed,
      ...'\nendstream'.codeUnits,
    ],
  ];
  final file = [...'%PDF-1.4\n'.codeUnits];
  final places = <int>[];
  for (final (i, object) in objects.indexed) {
    places.add(file.length);
    file.addAll([
      ...'${i + 1} 0 obj\n'.codeUnits,
      ...object,
      ...'\nendobj\n'.codeUnits,
    ]);
  }
  final table = file.length;
  return [
    ...file,
    ...[
      'xref',
      '0 5',
      '0000000000 65535 f ',
      for (final place in places) '${'$place'.padLeft(10, '0')} 00000 n ',
      'trailer << /Root 1 0 R /Size 5 >>',
      'startxref',
      '$table',
      '%%EOF',
    ].join('\n').codeUnits,
  ];
}
