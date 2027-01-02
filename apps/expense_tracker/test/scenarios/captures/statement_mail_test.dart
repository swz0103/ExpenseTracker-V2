import 'dart:convert';
import 'dart:io';

import 'package:core/app_core.dart';
import 'package:core/foundation_values.dart';
import 'package:expense_tracker/src/app/capture_intake.dart';
import 'package:expense_tracker/src/app/ledger_captures.dart';
import 'package:expense_tracker/src/app/mail_book.dart';
import 'package:expense_tracker/src/core/diagnostics/error_log.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/sql_ledger_data_source.dart';
import 'package:expense_tracker/src/features/captures/model/capture_settings.dart';
import 'package:expense_tracker/src/features/captures/model/mail_box.dart';
import 'package:expense_tracker/src/features/captures/model/mail_feed.dart';
import 'package:expense_tracker/src/features/captures/model/mail_settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_captures/ledger_captures.dart';
import 'package:storage/storage.dart';

import '../../support/gmail.dart';
import '../../support/saved_parts.dart';
import '../../support/statement_pdf.dart';

/// A broker's statement all the way from Gmail into the kept book: what
/// waits, what is booked, and what of it is kept nowhere.
void main() {
  const opens = 'C123456789';
  final clock = FixedClock(UtcInstant(DateTime.utc(2026, 12, 21, 4)));
  late Directory scratch;
  late EncryptedDatabase store;
  late Ledger ledger;
  late FakeGmail gmail;
  late MailSettings settings;
  late CaptureIntake intake;

  setUp(() async {
    scratch = Directory.systemTemp.createTempSync('statement-mail-');
    addTearDown(() => scratch.deleteSync(recursive: true));
    store = EncryptedDatabase.open(
      File('${scratch.path}/book.db'),
      StorageKey.random(),
    );
    addTearDown(store.close);
    ledger = await SqlLedgerDataSource(store, clock: clock).load();
    addTearDown(() => ledger.settled);
    ledger.entryCommands.addAll(
      const [],
      accounts: const [
        Account('bank', '交割帳戶', AccountKind.bank, 1000000),
        Account('card', '日常卡', AccountKind.card, 0, lastFour: '1234'),
      ],
    );
    gmail = FakeGmail();
    settings = await keptIn(MailSettings(), Directory('${scratch.path}/set'));
    settings.turnOn(DateTime.utc(2026, 12, 14));
    // 刷卡自動入帳, which is of purchases alone.
    intake = CaptureIntake(CaptureSettings())..turn(on: true);
    ErrorLog.instance.clear();
  });

  Future<MailFeed> read() async {
    final feed = MailFeed(
      settings,
      MailBox(
        gmail,
        token: ({required interactive}) async => 'token',
        forget: (_) async {},
        revoke: (_) async {},
      ),
      book: () => mailBookOf(ledger, intake.take),
      told: (_) {},
      leaveShared: () => false,
      clock: () => DateTime.utc(2026, 12, 21, 4),
    );
    addTearDown(feed.dispose);
    await feed.openTrades(opens);
    return feed;
  }

  List<TradeDraft> drafts() {
    final book = LedgerCaptures(ledger);
    return tradesIn(
      book,
      // As the person picked them.
      codeOf: (name) => {'範例電子': '9901', '測試金控': '9902'}[name],
      account: 'bank',
    );
  }

  List<(String, bool)> ticks() => [
    for (final d in drafts()) (d.capture.id, d.ticked),
  ];

  test('no trade is booked by itself, whatever 刷卡自動入帳 says; confirmed, it '
      'is as typed by hand, and taken back whole', () async {
    gmail
      ..mails = {
        'm': cathayMail([('9:05', 60)]),
      }
      ..statements = {
        's': statementMail(statementPdf(const [boughtRow, soldRow])),
      };
    await read();
    expect(intake.on, isTrue);
    expect(ledger.entries.all, isEmpty);
    // The sale is of a stock the book has none of: the buy goes without it.
    expect(ticks(), [('s.0', true), ('s.1', false)]);
    final undo = LedgerCaptures(ledger).book([
      for (final d in drafts())
        if (d.ticked) d.entry,
    ]);
    final booked = ledger.entries.all.single;
    expect(
      (booked.date, booked.type, booked.shares, booked.amount, booked.fee),
      (DateTime.utc(2026, 12, 18), EntryType.buy, 1000, 50050, 20),
    );
    // 1,000,000 − (50,050 + 20).
    expect(ledger.balanceService.balance('bank'), 949930);
    undo();
    expect(ledger.entries.all, isEmpty);
    expect(ledger.balanceService.balance('bank'), 1000000);
    expect(ticks(), [('s.0', true), ('s.1', false)]);
  });

  test('what the book has, and what another mail told of, is marked and not '
      'ticked; the mail read again asks nothing', () async {
    ledger.entryCommands.add(
      Entry(
        id: 'typed',
        date: DateTime.utc(2026, 12, 18),
        type: EntryType.buy,
        amount: 50050,
        account: 'bank',
        category: investmentCategory,
        holding: '9901',
        shares: 1000,
        fee: 20,
      ),
    );
    gmail.statements = {
      's': statementMail(statementPdf(const [boughtRow])),
    };
    final feed = await read();
    expect(ticks(), [('s.0', false)]);
    expect(drafts().single.known, isTrue);
    await feed.refresh(force: true);
    expect(gmail.opened, ['s']);

    gmail.statements = {
      't': statementMail(statementPdf(const [boughtRow])),
      ...gmail.statements,
    };
    await feed.refresh(force: true);
    expect(ticks(), [('s.0', false), ('t.0', false)]);
  });

  test('whose it is, their account, the branch, a trade\'s number and the '
      'password are kept nowhere', () async {
    gmail.statements = {
      's': statementMail(
        statementPdf([
          boughtRow,
          // One that is not read, its words with it.
          ['測試金控', '集買', notKept.first, '20.00', '20,000', '20', '0', '0'],
        ]),
      ),
      'broken': statementMail(statementPdf(const [boughtRow]).sublist(0, 400)),
      'other': statementMail(statementPdf(const [], headed: false)),
      'lost': const {'internalDate': 'x'},
    };
    await read();
    await ledger.settled;
    await settings.saved;
    expect(ledger.captures.waiting, hasLength(5));
    expect(ErrorLog.instance.entries, isNotEmpty);
    final kept = {
      // What a backup is made of too.
      'the book': [for (final row in store.rows()) row.body].join('\n'),
      'the settings': [
        for (final file in Directory(
          '${scratch.path}/set',
        ).listSync(recursive: true).whereType<File>())
          latin1.decode(file.readAsBytesSync()),
      ].join('\n'),
      'the log': ErrorLog.instance.text,
    };
    expect(kept['the book'], contains('範例電子'));
    for (final MapEntry(key: where, value: words) in kept.entries) {
      for (final secret in [...notKept, opens]) {
        expect(words, isNot(contains(secret)), reason: where);
        expect(
          words,
          isNot(contains(latin1.decode(utf8.encode(secret)))),
          reason: where,
        );
      }
    }
  });
}
