import 'dart:convert';
import 'dart:io';

import 'package:expense_tracker/src/core/formatting/json_fields.dart';
import 'package:expense_tracker/src/features/captures/model/mail_settings.dart';
import 'package:flutter_test/flutter_test.dart';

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
    expect((again.billPassword, again.billRead), ('A123456789', 'b1'));
    again.turnOff();
    await again.saved;
    final off = await keptIn(MailSettings(), files);
    expect((off.billPassword, off.billRead), (null, null));
  });

  test('that the password opened a bill is kept with it alone', () async {
    final files = Directory.systemTemp.createTempSync('mail_settings');
    addTearDown(() => files.deleteSync(recursive: true));
    final settings = await keptIn(MailSettings(), files);
    settings.openedBill();
    expect(settings.billOpened, isFalse);
    settings
      ..openBillsWith('A123456789')
      ..openedBill();
    await settings.saved;
    final again = await keptIn(MailSettings(), files);
    expect(again.billOpened, isTrue);
    again.openBillsWith('B123456789');
    expect(again.billOpened, isFalse);
    again
      ..openedBill()
      ..turnOff();
    expect(again.billOpened, isFalse);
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
}
