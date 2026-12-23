import 'dart:io';

import 'package:expense_tracker/src/core/formatting/json_fields.dart';
import 'package:expense_tracker/src/features/captures/model/capture_settings.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/saved_parts.dart';

void main() {
  test('off until turned on; on, it is kept for the next start', () async {
    final files = Directory.systemTemp.createTempSync('capture_settings');
    addTearDown(() => files.deleteSync(recursive: true));
    final settings = await keptIn(CaptureSettings(), files);
    expect(settings.bookSure, isFalse);
    settings.update(bookSure: true);
    await settings.saved;
    expect((await keptIn(CaptureSettings(), files)).bookSure, isTrue);
  });

  test('a value that cannot be read leaves it off', () {
    final settings = CaptureSettings()
      ..keepInMemory(
        const JsonFields({'bookSure': 'yes'}),
        const JsonFields({}),
      );
    expect(settings.bookSure, isFalse);
  });
}
