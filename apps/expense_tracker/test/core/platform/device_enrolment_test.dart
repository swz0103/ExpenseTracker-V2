import 'dart:io';

import 'package:expense_tracker/src/core/platform/startup.dart';
import 'package:expense_tracker/src/core/platform/startup_state.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault/backup_security.dart';
import 'package:vault/ledger_vault.dart';

const _password = 'correct horse battery';

/// The phone's one fingerprint key, as `KeystoreHandler.kt` answers:
/// Android voids it when a finger is added, which shows only as it is
/// asked to open.
final class _Phone implements DeviceKeyWrapper {
  int? _key;
  var _made = 0;
  var voided = false;

  /// How many keys were made, each of which asked the person once.
  int get made => _made;
  final _kept = <String, (int, List<int>)>{};

  Future<bool> hasKey() async => _key != null;

  @override
  Future<List<int>> wrap(List<int> secret, List<int> context) async {
    final key = _key = ++_made;
    voided = false;
    _kept['$key'] = (key, List.of(secret));
    return '$key'.codeUnits;
  }

  @override
  Future<List<int>> unwrap(List<int> wrapped, List<int> context) async {
    if (voided) _key = null;
    final kept = _kept[String.fromCharCodes(wrapped)];
    if (_key == null || kept == null || kept.$1 != _key) {
      throw PlatformException(code: 'key-invalidated');
    }
    return kept.$2;
  }
}

/// This phone's fingerprint as a key of the ledger, from one key of it to
/// the next.
void main() {
  late Directory directory;
  late _Phone phone;

  setUp(() {
    directory = Directory.systemTemp.createTempSync('enrolment-');
    phone = _Phone();
  });
  tearDown(() => directory.deleteSync(recursive: true));

  Startup startup() => Startup(
    LedgerVault(
      directory,
      codec: KeyringCodec(kdf: PasswordKdf.insecureForTests),
    ),
    device: DeviceUnlock('phone-1', phone, hasKey: phone.hasKey),
  );

  test('a key found void as it is asked is made again at the next password, '
      'and the fingerprint opens the ledger from then on', () async {
    final s = startup();
    await s.setUp(_password);
    s.lock();
    expect(await s.unlockWithDevice(), DeviceAnswer.opened);
    s.lock();

    phone.voided = true;
    // As one already gone is told: the password makes a new one.
    await expectLater(
      s.unlockWithDevice(),
      throwsA(
        isA<KeyringException>().having(
          (e) => e.error,
          'error',
          KeyringError.unknownDevice,
        ),
      ),
    );
    await s.unlockWithPassword(_password);
    expect(phone.made, 2);
    expect(s.deviceEnrolled, isTrue);
    s.lock();
    expect(await s.unlockWithDevice(), DeviceAnswer.opened);
    s.lock();
  });

  test('the phone\'s keys all gone, the password and the recovery code '
      'still open the ledger', () async {
    final first = startup();
    final code = await first.setUp(_password);
    await first.recoverySeen(code);
    first.lock();
    phone = _Phone();
    final s = startup();
    await expectLater(s.unlockWithDevice(), throwsA(isA<KeyringException>()));
    await s.unlockWithRecovery(code);
    s.lock();
    await s.unlockWithPassword(_password);
    s.lock();
  });
}
