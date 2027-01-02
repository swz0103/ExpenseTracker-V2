import 'dart:io';

import 'package:expense_tracker/src/app/half_written.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory directory;
  setUp(() => directory = Directory.systemTemp.createTempSync('half'));
  tearDown(() => directory.deleteSync(recursive: true));

  final now = DateTime(2026, 12, 8, 12);
  final old = now.subtract(const Duration(hours: 1));

  void touch(String name, DateTime at) {
    final file = File('${directory.path}/$name');
    file.parent.createSync(recursive: true);
    file
      ..writeAsStringSync(name)
      ..setLastModifiedSync(at);
  }

  List<String> left() => [
    for (final e in directory.listSync(recursive: true))
      if (e is File) e.path.substring(directory.path.length + 1),
  ]..sort();

  test('a stop part way leaves no copy beside the ledger\'s files for '
      'good', () async {
    for (final name in [
      // The chart's months, this install's name, the widget's figures.
      'prices.sealed.11.new',
      'device-id.12.new',
      'widget.json.22.new',
      // The outbox: the app's and the background job's.
      'outbox/ready.json.33.new',
      'outbox/delivered.json.1733700000000000.new',
      // UploadSession.kt's upload under way.
      'outbox/upload.txt.new',
      // The inbox: the vault's and InboxWriter.kt's.
      'inbox.pub.44.new',
      'inbox/1-2.json.55.new',
      'inbox/3-4.json.new',
    ]) {
      touch(name, old);
    }
    for (final name in [
      // The files themselves.
      'prices.sealed',
      'widget.json',
      'outbox/ready.json',
      'outbox/upload.txt',
      // A write under way, by the job or by this run.
      'outbox/delivered.json.66.new',
      'widget.json.77.new',
      // Others' copies: the keyring's pending one, and the backup's.
      'keyring.json.new',
      'outbox/1.etbk.part',
    ]) {
      touch(name, name.endsWith('.new') ? now : old);
    }

    await clearHalfWritten(directory, now: now);

    expect(left(), [
      'keyring.json.new',
      'outbox/1.etbk.part',
      'outbox/delivered.json.66.new',
      'outbox/ready.json',
      'outbox/upload.txt',
      'prices.sealed',
      'widget.json',
      'widget.json.77.new',
    ]);
  });

  test('a ledger folder with nothing written yet is fine', () async {
    await clearHalfWritten(Directory('${directory.path}/none'));
    expect(left(), isEmpty);
  });

  test('an upload under way is kept while it may still be written, '
      '5 minutes', () async {
    touch('outbox/upload.txt.new', now.subtract(const Duration(minutes: 4)));
    await clearHalfWritten(directory, now: now);
    expect(left(), ['outbox/upload.txt.new']);
    await clearHalfWritten(directory, now: now.add(const Duration(minutes: 2)));
    expect(left(), isEmpty);
  });
}
