import 'dart:io';

import 'package:expense_tracker/src/core/platform/ledger_folder.dart';
import 'package:expense_tracker/src/core/platform/startup.dart';
import 'package:expense_tracker/src/core/platform/startup_state.dart';
import 'package:expense_tracker/src/core/platform/unseen_recovery.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault/backup_security.dart';
import 'package:vault/ledger_vault.dart';

const _password = 'correct horse battery';

/// 新的救援碼 under way when the ledger locks, and unlocked again at once
/// (review 147 MED-1): the code either took effect and is shown, or did
/// not and the old one still opens; never in effect and never shown. The
/// opening holds the keyring the ledger keeps, so no change made from it
/// writes an older one back.
void main() {
  final codec = KeyringCodec(kdf: PasswordKdf.insecureForTests);
  late Directory directory;

  setUp(() => directory = Directory.systemTemp.createTempSync('code-lock-'));
  tearDown(() => directory.deleteSync(recursive: true));

  LedgerVault vault() => LedgerVault(directory, codec: codec);

  Keyring onDisk() =>
      Keyring.parse(File('${directory.path}/keyring.json').readAsStringSync());

  Future<bool> opens(Keyring keyring, String code) async {
    try {
      await codec.unlockWithRecovery(keyring, code);
      return true;
    } on Object {
      return false;
    }
  }

  bool sealed() => directory.listSync().any(
    (f) => f.uri.pathSegments.last.startsWith('recovery-unseen'),
  );

  // Review 147's probe Q8, 20 times: on 9f4e6c0 every run left C in
  // effect, unseen, its sealed copy deleted, and the opening on A.
  test('locked and unlocked while a new code is made, 20 times', () async {
    for (var run = 0; run < 20; run++) {
      final s = Startup(vault());
      final first = await s.setUp(_password);
      s.takeRecoveryCode();
      await s.recoverySeen(first);
      final rotating = s
          .newRecoveryCode((s.state as Ready).vault)
          .then<String?>((code) => code)
          // Locked before the keys changed: they did not.
          .catchError((Object _) => null, test: (e) => e is StateError);
      s.lock();
      await s.unlockWithPassword(_password);
      final made = await rotating;
      final shown = s.takeRecoveryCode();
      final held = (s.state as Ready).vault;
      final disk = onDisk();
      expect(held.keys.keyring.encode(), disk.encode(), reason: 'run $run');
      if (made != null && await opens(disk, made)) {
        expect(shown, made, reason: 'in effect, so shown (run $run)');
        expect(sealed(), isTrue, reason: 'kept until seen (run $run)');
      } else {
        expect(await opens(disk, first), isTrue, reason: 'run $run');
        expect(shown, isNull, reason: 'run $run');
      }
      // A change of the keys from this opening keeps whichever code is
      // in effect.
      final code = shown ?? first;
      await held.updateKeys(await held.keys.changePassword('$_password!'));
      expect(await opens(onDisk(), code), isTrue, reason: 'run $run');
      s.lock();
      for (final f in directory.listSync()) {
        f.deleteSync(recursive: true);
      }
    }
  });

  test('a new code asked for by an opening locked meanwhile changes no '
      'keys, and its sealed copy goes at the next unlock', () async {
    final s = Startup(vault());
    final first = await s.setUp(_password);
    s.takeRecoveryCode();
    await s.recoverySeen(first);
    final kept = File('${directory.path}/keyring.json').readAsStringSync();
    final rotating = s.newRecoveryCode((s.state as Ready).vault);
    s.lock();
    await expectLater(rotating, throwsStateError);
    expect(File('${directory.path}/keyring.json').readAsStringSync(), kept);
    await s.unlockWithPassword(_password);
    expect(s.takeRecoveryCode(), isNull);
    expect(sealed(), isFalse);
    expect(await opens(onDisk(), first), isTrue);
    s.lock();
  });

  test('a sealed code is held to the keyring kept, not to keys an opening '
      'holds that a change has left behind', () async {
    final v = vault();
    final (behind, first) = await v.create(_password);
    behind.close();
    final unseen = UnseenRecovery(v, LedgerFolder(directory).recoveryGiven);
    final current = await v.unlockWithPassword(_password);
    addTearDown(current.close);
    // Changed through the other opening: [behind] still holds A.
    final made = await unseen.rotate(current);
    expect(await opens(behind.keys.keyring, made), isFalse);
    expect(await opens(onDisk(), first), isFalse);

    await unseen.reopen(behind, codec);
    expect(unseen.take(), made, reason: 'it opens the ledger as kept');
    expect(sealed(), isTrue);
  });

  test('an unlock waits for a change of the code under way', () async {
    final s = Startup(vault());
    final first = await s.setUp(_password);
    s.takeRecoveryCode();
    await s.recoverySeen(first);
    final open = (s.state as Ready).vault;
    final order = <String>[];
    final rotating = s
        .newRecoveryCode(open)
        .then<String?>((code) {
          order.add('changed');
          return code;
        })
        .catchError((Object _) {
          order.add('changed');
          return null;
        }, test: (e) => e is StateError);
    // Locked only once the code was made, as the keys change.
    final unseen = File('${directory.path}/recovery-unseen.next');
    while (!unseen.existsSync()) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    s.lock();
    final unlocking = s.unlockWithPassword(_password).then((_) {
      order.add('opened');
    });
    final made = await rotating;
    await unlocking;
    expect(order, ['changed', 'opened']);
    expect((s.state as Ready).vault.keys.keyring.encode(), onDisk().encode());
    if (made != null) expect(s.takeRecoveryCode(), made);
    s.lock();
  });
}
