import 'dart:io';

import 'package:expense_tracker/src/app/android/keystore_adapter.dart';
import 'package:expense_tracker/src/app/android/platform_channel.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault/backup_security.dart';

/// This install's name for its fingerprint key, kept beside the ledger.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Directory directory;
  late File file;
  var usable = true;

  setUp(() {
    directory = Directory.systemTemp.createTempSync('device-id-');
    file = File('${directory.path}/ledger/device-id');
    usable = true;
    messenger.setMockMethodCallHandler(
      platformChannel,
      (call) async => switch (call.method) {
        'canUseBiometrics' => usable,
        // The key the phone makes stands for what it wraps.
        'wrap' => (call.arguments as Map)['data'],
        _ => null,
      },
    );
  });
  tearDown(() {
    messenger.setMockMethodCallHandler(platformChannel, null);
    directory.deleteSync(recursive: true);
  });

  /// Whether a ledger takes the fingerprint under [id].
  Future<bool> taken(String id) async {
    final codec = KeyringCodec(kdf: PasswordKdf.insecureForTests);
    final made = await codec.create('correct horse battery');
    final keys = await made.unlocked.addDevice(id, const KeystoreDeviceKey());
    return keys.keyring.deviceIds.contains(id);
  }

  test('made once, kept, and the same at every start', () async {
    final first = await androidDeviceUnlock(file.parent);
    expect(first!.id, matches(RegExp(r'^android-[0-9a-f-]{36}$')));
    expect(await taken(first.id), isTrue);
    final again = await androidDeviceUnlock(file.parent);
    expect(again!.id, first.id);
    expect([for (final f in file.parent.listSync()) f.path], [file.path]);
  });

  test('one that is no name of a key (nothing in it, cut short, or not '
      'text) is made again, and kept', () async {
    file.parent.createSync();
    for (final bytes in [
      <int>[],
      [0, 0, 0, 0, 0, 0, 0, 0],
      [0xff, 0xfe, 0x41],
      'Android 1'.codeUnits,
    ]) {
      file.writeAsBytesSync(bytes);
      final made = await androidDeviceUnlock(file.parent);
      expect(await taken(made!.id), isTrue, reason: '$bytes');
      expect((await androidDeviceUnlock(file.parent))!.id, made.id);
    }
  });

  test('a phone with no fingerprint has none, and no name is kept', () async {
    usable = false;
    expect(await androidDeviceUnlock(file.parent), isNull);
    expect(file.parent.existsSync(), isFalse);
  });
}
