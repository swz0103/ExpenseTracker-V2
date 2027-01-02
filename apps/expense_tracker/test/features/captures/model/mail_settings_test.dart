import 'dart:convert';
import 'dart:io';

import 'package:expense_tracker/src/core/formatting/json_fields.dart';
import 'package:expense_tracker/src/features/captures/model/mail_settings.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_captures/ledger_captures.dart' show MailReader;

import '../../../baseline/baseline_ledger.dart';
import '../../../support/saved_parts.dart';

void main() {
  test('off until turned on; on, it is kept for the next start', () async {
    final files = Directory.systemTemp.createTempSync('mail_settings');
    addTearDown(() => files.deleteSync(recursive: true));
    final settings = await keptIn(MailSettings(), files);
    expect((settings.since, settings.readOn), (null, null));
    settings
      ..turnOn(day(2026, 12, 14))
      ..readUpTo(day(2026, 12, 21));
    await settings.saved;
    final again = await keptIn(MailSettings(), files);
    expect(again.since, day(2026, 12, 14));
    expect(again.readOn, day(2026, 12, 21));
    again.turnOff();
    await again.saved;
    final off = await keptIn(MailSettings(), files);
    expect((off.since, off.readOn), (null, null));
  });

  test('connected again, it goes on from the day it was turned on', () {
    final settings = MailSettings()
      ..turnOn(day(2026, 12, 1))
      ..turnOn(day(2026, 12, 14));
    expect(settings.since, day(2026, 12, 1));
  });

  test('a day that cannot be read is none: it stays off', () {
    final settings = MailSettings()
      ..keepInMemory(
        const JsonFields({'mailSince': 'someday', 'mailReadOn': 5}),
        const JsonFields({}),
      );
    expect((settings.since, settings.readOn), (null, null));
  });

  test('told when it is turned on or off, not for each reading', () {
    final settings = MailSettings();
    var told = 0;
    settings.watch(const {MailTopic.reading}).addListener(() => told++);
    settings.turnOn(day(2026, 12, 14));
    settings.readUpTo(day(2026, 12, 21));
    expect(told, 1);
    settings.turnOff();
    expect(told, 2);
  });

  test("the bill's password is sealed, never plain, and let go of with the "
      'rest', () async {
    final files = Directory.systemTemp.createTempSync('mail_settings');
    addTearDown(() => files.deleteSync(recursive: true));
    final settings = await keptIn(MailSettings(), files);
    settings
      ..turnOn(day(2026, 12, 14))
      ..openBillsWith('A123456789')
      ..readBill('b1');
    await settings.saved;
    for (final file in files.listSync(recursive: true).whereType<File>()) {
      expect(
        latin1.decode(file.readAsBytesSync()),
        isNot(contains('A123456789')),
        reason: file.path,
      );
    }
    final again = await keptIn(MailSettings(), files);
    expect(
      (again.passwordOf(MailReader.cathayBill), again.billRead),
      ('A123456789', 'b1'),
    );
    again.turnOff();
    await again.saved;
    final off = await keptIn(MailSettings(), files);
    expect((off.passwordOf(MailReader.cathayBill), off.billRead), (null, null));
  });

  test('that the password opened a bill is kept with it alone', () async {
    final files = Directory.systemTemp.createTempSync('mail_settings');
    addTearDown(() => files.deleteSync(recursive: true));
    final settings = await keptIn(MailSettings(), files);
    settings.opened(MailReader.cathayBill);
    expect(settings.hasOpened(MailReader.cathayBill), isFalse);
    settings
      ..openBillsWith('A123456789')
      ..opened(MailReader.cathayBill);
    await settings.saved;
    final again = await keptIn(MailSettings(), files);
    expect(again.hasOpened(MailReader.cathayBill), isTrue);
    again.openBillsWith('B123456789');
    expect(again.hasOpened(MailReader.cathayBill), isFalse);
    again
      ..opened(MailReader.cathayBill)
      ..turnOff();
    expect(again.hasOpened(MailReader.cathayBill), isFalse);
  });

  test('how often a mail was tried is kept until it is done with, or none is '
      'read any more', () async {
    final files = Directory.systemTemp.createTempSync('mail_settings');
    addTearDown(() => files.deleteSync(recursive: true));
    final settings = await keptIn(MailSettings(), files);
    expect(settings.triesOf('a'), 0);
    settings
      ..tryMail('a')
      ..tryMail('a')
      ..tryMail('b')
      ..tryMail('c')
      ..endTries('c');
    await settings.saved;
    final again = await keptIn(MailSettings(), files);
    expect([for (final id in 'abc'.split('')) again.triesOf(id)], [2, 1, 0]);
    again.turnOff();
    await again.saved;
    expect((await keptIn(MailSettings(), files)).triesOf('a'), 0);
  });

  test('tries that cannot be read are none', () {
    for (final (kept, a) in [
      (5, 0),
      ({'a': 'x', 'b': 2}, 0),
      ({'a': 2.0}, 2),
    ]) {
      final settings = MailSettings()
        ..keepInMemory(JsonFields({'mailTries': kept}), const JsonFields({}));
      expect(settings.triesOf('a'), a, reason: '$kept');
    }
  });

  test('another password reads the last bill again', () {
    final settings = MailSettings()
      ..readBill('b1')
      ..openBillsWith('B123456789');
    expect(settings.billRead, isNull);
  });

  group("the broker's statements", () {
    const bills = MailReader.cathayBill;
    const trades = MailReader.cathayTrades;

    test('have a password and a first day of their own, sealed, and kept for '
        'the next start', () async {
      final files = Directory.systemTemp.createTempSync('mail_settings');
      addTearDown(() => files.deleteSync(recursive: true));
      final settings = await keptIn(MailSettings(), files);
      expect((settings.tradesSince, settings.passwordOf(trades)), (null, null));
      settings
        ..turnOn(day(2026, 12, 14))
        ..openBillsWith('A123456789')
        ..readTrades(day(2026, 11, 21), 'C123456789')
        ..opened(trades);
      await settings.saved;
      for (final file in files.listSync(recursive: true).whereType<File>()) {
        expect(
          latin1.decode(file.readAsBytesSync()),
          isNot(contains('C123456789')),
          reason: file.path,
        );
      }
      final again = await keptIn(MailSettings(), files);
      expect(again.tradesSince, day(2026, 11, 21));
      expect(
        [again.passwordOf(bills), again.passwordOf(trades)],
        ['A123456789', 'C123456789'],
      );
      expect([again.hasOpened(bills), again.hasOpened(trades)], [false, true]);
      again.turnOff();
      await again.saved;
      final off = await keptIn(MailSettings(), files);
      expect(
        (off.passwordOf(bills), off.passwordOf(trades), off.tradesSince),
        (null, null, null),
      );
    });

    test('leave no trace in the files of who never had them read', () async {
      final files = Directory.systemTemp.createTempSync('mail_settings');
      addTearDown(() => files.deleteSync(recursive: true));
      final settings = await keptIn(MailSettings(), files);
      settings
        ..turnOn(day(2026, 12, 14))
        ..openBillsWith('A123456789');
      expect(settings.plainFields.keys, ['mailSince']);
      expect(settings.privateFields.keys, ['billPassword']);
      await settings.saved;
    });

    test('are off without their first day, as an older version leaves it out, '
        'whatever password is still there', () async {
      final files = Directory.systemTemp.createTempSync('mail_settings');
      addTearDown(() => files.deleteSync(recursive: true));
      final settings = await keptIn(MailSettings(), files);
      settings
        ..turnOn(day(2026, 12, 14))
        ..openBillsWith('A123456789')
        ..readTrades(day(2026, 11, 21), 'C123456789');
      await settings.saved;
      final plain = File('${files.path}/settings/mail.json');
      final json = jsonDecode(plain.readAsStringSync()) as Map;
      json.remove('tradesSince');
      plain.writeAsStringSync(jsonEncode(json));
      final again = await keptIn(MailSettings(), files);
      expect(again.passwordOf(bills), 'A123456789');
      expect(again.passwordOf(trades), isNull);
      again.openBillsWith('B123456789');
      expect(again.privateFields.keys, ['billPassword']);
      await again.saved;
    });

    test('a password that opened nothing is let go of alone; their reading '
        'stays on', () {
      for (final (wrong, kept) in [(bills, trades), (trades, bills)]) {
        final settings = MailSettings()
          ..openBillsWith('A123456789')
          ..readTrades(day(2026, 11, 21), 'A123456789')
          ..opened(kept)
          ..letGoOf(wrong);
        expect(settings.passwordOf(wrong), isNull, reason: wrong.name);
        expect(settings.passwordOf(kept), 'A123456789', reason: wrong.name);
        expect(settings.hasOpened(kept), isTrue, reason: wrong.name);
        expect(settings.tradesSince, day(2026, 11, 21), reason: wrong.name);
      }
    });

    test('another password goes on from the first day; stopped, it is '
        'forgotten', () {
      final settings = MailSettings()
        ..readTrades(day(2026, 11, 21), 'B123456789')
        ..readTrades(day(2026, 12, 1), 'C123456789');
      expect(settings.tradesSince, day(2026, 11, 21));
      settings
        ..openBillsWith('A123456789')
        ..stopTrades();
      expect((settings.tradesSince, settings.passwordOf(trades)), (null, null));
      expect(settings.passwordOf(bills), 'A123456789');
      settings.readTrades(day(2026, 12, 1), 'C123456789');
      expect(settings.tradesSince, day(2026, 12, 1));
    });

    test('turned on or off are told', () {
      final settings = MailSettings();
      var told = 0;
      settings.watch(const {MailTopic.reading}).addListener(() => told++);
      settings.readTrades(day(2026, 11, 21), 'C123456789');
      settings.opened(trades);
      expect(told, 1);
      settings.stopTrades();
      expect(told, 2);
    });
  });
}
