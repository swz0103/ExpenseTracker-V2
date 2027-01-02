// The keys of a ledger changed, one change after another: what each keeps
// of the one before, and what is left when the app stops at any write.
import 'dart:async';
import 'dart:io';

import 'package:test/test.dart';
import 'package:vault/backup_security.dart';
import 'package:vault/ledger_vault.dart';

const password = 'correct horse battery';
const passphrase = 'seven green lanterns walk';
final codec = KeyringCodec(kdf: PasswordKdf.insecureForTests);

/// A phone's key that asks: it answers once [answer] is done.
final class AskingKey implements DeviceKeyWrapper {
  final asked = Completer<void>();
  final answer = Completer<void>();

  @override
  Future<List<int>> wrap(List<int> secret, List<int> context) async {
    asked.complete();
    await answer.future;
    return [for (final b in secret) b ^ 0x5a];
  }

  @override
  Future<List<int>> unwrap(List<int> wrapped, List<int> context) async => [
    for (final b in wrapped) b ^ 0x5a,
  ];
}

void main() {
  late Directory directory;
  late LedgerVault vault;
  setUp(() {
    directory = Directory.systemTemp.createTempSync('change-keys-');
    vault = LedgerVault(directory, codec: codec);
  });
  tearDown(() => directory.deleteSync(recursive: true));

  Keyring kept() => Keyring.parse(vault.keyringFile.readAsStringSync());

  test('two changes asked for at once are both kept', () async {
    final (open, _) = await vault.create(password);
    await Future.wait([
      open.changeKeys((keys) => keys.setPassphrase(passphrase)),
      open.changeKeys((keys) => keys.changePassword('another long one')),
    ]);
    await codec.unlockWithPassphrase(kept(), passphrase);
    await codec.unlockWithPassword(kept(), 'another long one');
    open.close();
  });

  test('a change that fails leaves the keys, and the next is made', () async {
    final (open, _) = await vault.create(password);
    final before = kept().encode();
    final failing = open.changeKeys((keys) => keys.setPassphrase('short'));
    final next = open.changeKeys((keys) => keys.setPassphrase(passphrase));
    await expectLater(failing, throwsA(isA<KeyringException>()));
    await next;
    expect(before, isNot(contains('"passphrase"')));
    await codec.unlockWithPassphrase(kept(), passphrase);
    await codec.unlockWithPassword(kept(), password);
    open.close();
  });

  test('a change asked for before the ledger closed, and not yet made, is '
      'refused', () async {
    final (open, _) = await vault.create(password);
    final before = kept().encode();
    final change = open.changeKeys((keys) => keys.setPassphrase(passphrase));
    open.close();
    await expectLater(change, throwsStateError);
    expect(kept().encode(), before);
  });

  test('a device added while the person is asked keeps what changed '
      'meanwhile', () async {
    final (open, _) = await vault.create(password);
    final phone = AskingKey();
    final adding = open.keys.addDevice('phone', phone);
    await phone.asked.future;
    await open.changeKeys((keys) => keys.changePassword('another long one'));
    phone.answer.complete();
    final asked = await adding;
    await open.changeKeys((keys) async => keys.takeDevice('phone', asked));
    await codec.unlockWithPassword(kept(), 'another long one');
    await codec.unlockWithDevice(kept(), 'phone', phone);

    // Again, in place of its older key, and never of another ledger's or
    // of keys since reset.
    final twice = open.keys.takeDevice('phone', asked);
    expect(twice.keyring.deviceIds, ['phone']);
    final reset = await open.keys.reset(password: password);
    expect(
      () => reset.unlocked.takeDevice('phone', asked),
      throwsA(isA<KeyringException>()),
    );
    expect(
      () => open.keys.takeDevice('other', asked),
      throwsA(isA<KeyringException>()),
    );
    open.close();
  });

  // The new keyring is written beside, then named over the old one: what
  // each moment of it leaves opens with the old password or the new one,
  // and with the recovery code at every one.
  for (final moment in ['half written', 'written', 'named']) {
    test('the app stopped with the new keyring $moment: the ledger '
        'opens', () async {
      final (open, code) = await vault.create(password);
      open.store.write((w) => w.put('entry', 'e1', '{}'));
      final old = vault.keyringFile.readAsStringSync();
      await open.changeKeys((keys) => keys.changePassword('another long one'));
      open.close();
      final changed = vault.keyringFile.readAsStringSync();
      final beside = File('${directory.path}/keyring.json.new');
      switch (moment) {
        case 'half written':
          vault.keyringFile.writeAsStringSync(old);
          beside.writeAsStringSync(changed.substring(0, changed.length ~/ 2));
        case 'written':
          vault.keyringFile.writeAsStringSync(old);
          beside.writeAsStringSync(changed);
      }
      final used = moment == 'half written' ? password : 'another long one';
      for (final opening in [
        (LedgerVault v) => v.unlockWithPassword(used),
        (LedgerVault v) => v.unlockWithRecovery(code),
      ]) {
        final again = await opening(LedgerVault(directory, codec: codec));
        expect(again.store.count, 1);
        again.close();
      }
    });
  }
}
