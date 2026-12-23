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
}
