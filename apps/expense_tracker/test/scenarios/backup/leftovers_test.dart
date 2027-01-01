import 'dart:io';

import 'package:expense_tracker/src/features/backup/model/file_cleanup.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory files;
  late Directory cache;

  setUp(() {
    files = Directory.systemTemp.createTempSync('files-');
    cache = Directory.systemTemp.createTempSync('cache-');
  });
  tearDown(() {
    files.deleteSync(recursive: true);
    cache.deleteSync(recursive: true);
  });

  File make(Directory folder, String path, {DateTime? at}) {
    final file = File('${folder.path}/$path')
      ..createSync(recursive: true)
      ..writeAsStringSync('plain');
    if (at != null) file.setLastModifiedSync(at);
    return file;
  }

  test('plain copies left by a stopped run are deleted', () async {
    final now = DateTime(2026, 10, 27, 12);
    final export = make(files, 'exports/記帳本.etbk');
    final ready = make(cache, 'receipt-ready.jpg');
    final restore = make(cache, 'restore.etbk');
    final chosen = make(cache, 'chosen/0');
    final camera = make(
      cache,
      'camera/receipt.jpg',
      at: now.subtract(const Duration(hours: 1)),
    );
    final ledger = make(files, 'ledger.db');
    // Android's backup takes all of cloud/: only its one copy stays.
    final copy = make(files, 'cloud/記帳本.etbk');
    final half = make(files, 'cloud/記帳本-20261027-120000000.etbk');
    // A weekly backup still being written when the app was stopped; the
    // finished ones stay.
    final cut = make(files, 'backups/記帳本-20261027-120000000.etbk.part');
    final weekly = make(files, 'backups/記帳本-20261020-120000000.etbk');
    await clearLeftovers(files, cache: cache, now: now);
    expect(copy.existsSync(), isTrue);
    expect(weekly.existsSync(), isTrue);
    for (final gone in [export, ready, restore, chosen, camera, half, cut]) {
      expect(gone.existsSync(), isFalse, reason: gone.path);
    }
    expect(ledger.existsSync(), isTrue);
  });

  test("a photo taken while the app was closed waits a day", () async {
    final now = DateTime(2026, 10, 27, 12);
    final fresh = make(
      cache,
      'receipt-leftover.jpg',
      at: now.subtract(const Duration(hours: 2)),
    );
    await clearLeftovers(files, cache: cache, now: now);
    expect(fresh.existsSync(), isTrue);
    fresh.setLastModifiedSync(now.subtract(const Duration(days: 2)));
    await clearLeftovers(files, cache: cache, now: now);
    expect(fresh.existsSync(), isFalse);
  });

  test('receipt photos no entry keeps are swept away', () async {
    final kept = make(files, 'receipts/kept.jpg');
    final dropped = make(files, 'receipts/dropped.jpg');
    await sweepReceipts(files, {'kept.jpg'});
    expect(kept.existsSync(), isTrue);
    expect(dropped.existsSync(), isFalse);
    // No folder yet: nothing to do.
    await sweepReceipts(Directory('${files.path}/none'), const {});
  });

  test('a copy cut short in before-restore/ is cleared at start, '
      'a whole one kept', () async {
    final files = Directory.systemTemp.createTempSync('r49-3-');
    addTearDown(() => files.deleteSync(recursive: true));
    final backups = Directory('${files.path}/backups')..createSync();
    final before = Directory('${files.path}/before-restore')..createSync();
    final a = File('${backups.path}/記帳本-20261125-101010000.etbk.abc.part')
      ..writeAsBytesSync([1]);
    final b = File(
      '${before.path}/before-upgrade-20261125-101010000.etbk.xyz.part',
    )..writeAsBytesSync(List.filled(1 << 20, 0));
    final kept = File('${before.path}/before-upgrade-20261124.etbk')
      ..writeAsBytesSync([2]);
    await clearLeftovers(files);
    expect(a.existsSync(), isFalse);
    expect(b.existsSync(), isFalse);
    expect(kept.existsSync(), isTrue);
  });
}
