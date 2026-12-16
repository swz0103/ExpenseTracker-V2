// Review 127 LOW-1: a sealed settings part whose Keystore key reads as
// gone for good (`key-invalidated`) is never lost on one reading: it is
// kept aside, read again at the next start, and comes back when the key
// works; only a second start with the key gone gives it up, and only a
// choice made anew writes over it.
import 'dart:convert';
import 'dart:io';

import 'package:expense_tracker/src/core/platform/memory_keystore.dart';
import 'package:expense_tracker/src/core/platform/state_files.dart';
import 'package:expense_tracker/src/features/backup/model/backup_settings.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_test/flutter_test.dart';
import 'package:vault/backup_security.dart' show DeviceKeyWrapper;

void main() {
  late Directory folder;
  late _Keystore keystore;
  setUp(() {
    folder = Directory.systemTemp.createTempSync('state-files-');
    keystore = _Keystore();
  });
  tearDown(() => folder.deleteSync(recursive: true));

  File own() => File('${folder.path}/backup.sealed');
  File lost() => File('${folder.path}/backup.sealed.lost');
  File plainFile() => File('${folder.path}/backup.json');

  /// One start of the app: the backup settings read from [folder].
  Future<BackupSettings> start({SealedElsewhere? elsewhere}) async {
    final settings = BackupSettings();
    await settings.keepIn(
      (kept) => StateFiles(
        folder,
        BackupSettings.savedAs,
        keystore,
        kept,
        elsewhere: elsewhere,
      ),
    );
    return settings;
  }

  /// The folder and the account chosen, and sealed.
  Future<void> chosen() async {
    final first = await start();
    first
      ..phoneFolderSet('content://tree/backups', name: '備份')
      ..driveAccountIs('alice@example.com');
    await first.saved;
    expect(own().existsSync(), isTrue);
  }

  test('the review repro: a change made while the key reads as gone, and '
      'the key working again, loses nothing', () async {
    await chosen();
    keystore.gone = true;
    final gone = await start();
    expect(gone.phoneFolder, isNull);
    // Kept aside, not counted as gone yet: read as one refused.
    expect(own().existsSync(), isFalse);
    expect(lost().existsSync(), isTrue);
    expect(gone.privateUnread, isTrue);
    // An unrelated change, written while the key reads as gone.
    gone.update(photosOnWifi: false);
    await gone.saved;
    expect(lost().existsSync(), isTrue);
    keystore.gone = false;
    final back = await start();
    expect(back.phoneFolder, 'content://tree/backups');
    expect(back.driveAccount, 'alice@example.com');
    expect(back.photosOnWifi, isFalse);
    expect(back.privateUnread, isFalse);
    // Its own again.
    expect(own().existsSync(), isTrue);
    expect(lost().existsSync(), isFalse);
  });

  test('given up only at a second start with the key gone, and still '
      'kept: the key working later brings it back', () async {
    await chosen();
    keystore.gone = true;
    expect((await start()).privateUnread, isTrue);
    final second = await start();
    // Given up: the folder is to be chosen again (the reminder may say
    // so), but the copy is kept.
    expect(second.privateUnread, isFalse);
    expect(second.phoneFolder, isNull);
    second.update(photosOnWifi: false);
    await second.saved;
    expect(lost().existsSync(), isTrue);
    expect(own().existsSync(), isFalse);
    expect((await start()).privateUnread, isFalse);
    keystore.gone = false;
    final back = await start();
    expect(back.phoneFolder, 'content://tree/backups');
    expect(back.driveAccount, 'alice@example.com');
    expect(lost().existsSync(), isFalse);
  });

  test('a choice made anew wins over the copy, which then goes', () async {
    await chosen();
    keystore.gone = true;
    await start();
    final second = await start();
    // Sealed with the key there is now.
    keystore.gone = false;
    second.phoneFolderSet('content://tree/new', name: '新的');
    await second.saved;
    expect(lost().existsSync(), isFalse);
    final again = await start();
    expect(again.phoneFolder, 'content://tree/new');
    expect(again.driveAccount, isNull);
  });

  test('a choice made at the first start wins over the copy too', () async {
    await chosen();
    keystore.gone = true;
    final first = await start();
    keystore.gone = false;
    first.driveAccountIs('bob@example.com');
    await first.saved;
    expect(lost().existsSync(), isFalse);
    final again = await start();
    expect(again.driveAccount, 'bob@example.com');
    expect(again.phoneFolder, isNull);
  });

  test('a Keystore busy at the start keeps the file where it is', () async {
    await chosen();
    keystore.busy = true;
    final busy = await start();
    expect(busy.privateUnread, isTrue);
    expect(own().existsSync(), isTrue);
    expect(lost().existsSync(), isFalse);
    keystore.busy = false;
    expect((await start()).phoneFolder, 'content://tree/backups');
  });

  test(
    'a copy kept aside that is older than its own file is dropped',
    () async {
      await chosen();
      lost().writeAsBytesSync(own().readAsBytesSync());
      final read = await start();
      expect(read.phoneFolder, 'content://tree/backups');
      expect(lost().existsSync(), isFalse);
    },
  );

  test('the old file\'s sealed part, its key gone: the pointer is kept '
      'through a change, and it is read when the key works', () async {
    final context = utf8.encode('expense_tracker/preferences');
    final former = File('${folder.path}/preferences.sealed')
      ..writeAsBytesSync(
        await MemoryKeystore.instance.wrap(
          utf8.encode(jsonEncode({'driveAccount': 'alice@example.com'})),
          context,
        ),
      );
    plainFile().writeAsStringSync(jsonEncode({StateFiles.elsewhereKey: true}));
    final elsewhere = (file: former, context: context, waited: true);
    keystore.gone = true;
    final gone = await start(elsewhere: elsewhere);
    expect(gone.driveAccount, isNull);
    gone.update(photosOnWifi: false);
    await gone.saved;
    final plain = jsonDecode(plainFile().readAsStringSync()) as Map;
    expect(plain[StateFiles.elsewhereKey], isTrue);
    expect(own().existsSync(), isFalse);
    keystore.gone = false;
    final back = await start(elsewhere: elsewhere);
    expect(back.driveAccount, 'alice@example.com');
    expect(back.photosOnWifi, isFalse);
  });
}

/// The phone's Keystore: while [gone], its key reads as gone for good, as
/// `KeystoreHandler.kt` says it; while [busy], it refuses for a moment.
final class _Keystore implements DeviceKeyWrapper {
  var gone = false;
  var busy = false;

  @override
  Future<List<int>> wrap(List<int> secret, List<int> context) =>
      MemoryKeystore.instance.wrap(secret, context);

  @override
  Future<List<int>> unwrap(List<int> wrapped, List<int> context) {
    if (gone) throw PlatformException(code: 'key-invalidated');
    if (busy) throw StateError('keystore busy');
    return MemoryKeystore.instance.unwrap(wrapped, context);
  }
}
