import 'dart:io';

import 'package:expense_tracker/src/core/platform/app_files.dart';
import 'package:flutter_test/flutter_test.dart';

/// The app's file and folder names have one owner (`AppFiles`); the
/// Android side needs some before the app runs and keeps them in
/// `AppFiles.kt`, and Android's own backup and file sharing name folders
/// in res/xml. A name changed on one side only would leave a file behind,
/// plaintext among them, with nothing failing, so this
/// holds every copy to the owner.
void main() {
  const android = 'android/app/src';

  test('the names are the ones the files on phones already have', () {
    // Literal: a change here strands every file written under the old name.
    expect(AppFiles.all, {
      'PREFERENCES': 'preferences.json',
      'PREFERENCES_SEALED': 'preferences.sealed',
      'SETTINGS': 'settings',
      'BACKGROUND': 'background.json',
      'WIDGET': 'widget.json',
      'RECEIPTS': 'receipts',
      'BACKUPS': 'backups',
      'EXPORTS': 'exports',
      'CLOUD': 'cloud',
      'CLOUD_COPY': '記帳本.etbk',
      'OUTBOX': 'outbox',
      'OUTBOX_READY': 'ready.json',
      'OUTBOX_DELIVERED': 'delivered.json',
      'OUTBOX_UPLOAD': 'upload.txt',
      'RESTORE_COPY': 'restore.etbk',
      'UPDATES': 'updates',
      'CAMERA': 'camera',
      'CAMERA_PHOTO': 'receipt.jpg',
      'RECEIPT_READY': 'receipt-ready.jpg',
      'RECEIPT_LEFTOVER': 'receipt-leftover.jpg',
      'CHOSEN': 'chosen',
    });
  });

  test('each name AppFiles.kt has is the app\'s', () {
    final kotlin = File(
      '$android/main/kotlin/io/github/swz0103/expensetracker/AppFiles.kt',
    ).readAsStringSync();
    final names = {
      for (final m in RegExp(r'const val (\w+) = "([^"]*)"').allMatches(kotlin))
        m[1]!: m[2]!,
    };
    // The names the Android side reads or writes itself: not the
    // settings, only what the app hands the background jobs of them.
    expect(names.keys.toSet(), {
      'BACKGROUND',
      'WIDGET',
      'RECEIPTS',
      'OUTBOX',
      'OUTBOX_READY',
      'OUTBOX_DELIVERED',
      'OUTBOX_UPLOAD',
      'RESTORE_COPY',
      'CAMERA',
      'CAMERA_PHOTO',
      'RECEIPT_READY',
      'RECEIPT_LEFTOVER',
      'CHOSEN',
    });
    for (final MapEntry(:key, :value) in names.entries) {
      expect(value, AppFiles.all[key], reason: key);
    }
  });

  test('Android\'s backup takes the cloud folder, and the camera and the '
      'installer share theirs', () {
    String read(String path) => File('$android/$path').readAsStringSync();
    for (final rules in [
      'main/res/xml/backup_rules.xml',
      'main/res/xml/data_extraction_rules.xml',
    ]) {
      expect(read(rules), contains('path="${AppFiles.cloud}/"'), reason: rules);
    }
    expect(
      read('main/res/xml/file_paths.xml'),
      contains('path="${AppFiles.camera}/"'),
    );
    final sideload = read('sideload/res/xml/file_paths.xml');
    expect(sideload, contains('path="${AppFiles.camera}/"'));
    expect(sideload, contains('path="${AppFiles.updates}/"'));
  });

  test('when a backup was taken is read from its name', () {
    final at = DateTime(2026, 12, 26, 12, 4);
    for (final name in [
      '記帳本-20261226-120430123.etbk',
      '記帳本-20261226-120430123-2.etbk',
      '記帳本-ab12cd-20261226-1204.etbk',
      // A ledger's mark can be all digits.
      '記帳本-123456-20261226-1204.etbk',
    ]) {
      expect(AppFiles.backupTimeIn(name), at, reason: name);
    }
    for (final name in ['a.etbk', '記帳本-20261226.etbk', '']) {
      expect(AppFiles.backupTimeIn(name), isNull, reason: name);
    }
  });
}
