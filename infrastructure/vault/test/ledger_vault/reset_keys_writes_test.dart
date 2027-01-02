// A write on the ledger's store while LedgerVault.resetKeys copies it,
// after the records were read and before the swap: it
// is refused, never kept where the copy no longer looks and lost.
import 'dart:io';

import 'package:storage/storage.dart';
import 'package:test/test.dart';
import 'package:vault/backup_security.dart';
import 'package:vault/ledger_vault.dart';

const password = 'correct horse battery';
final codec = KeyringCodec(kdf: PasswordKdf.insecureForTests);

void main() {
  late Directory directory;
  setUp(() => directory = Directory.systemTemp.createTempSync('reset-writes-'));
  tearDown(() => directory.deleteSync(recursive: true));

  /// A ledger of 3000 records, open, so its copy takes a while.
  Future<(LedgerVault, OpenVault)> opened(String name) async {
    final vault = LedgerVault(
      Directory('${directory.path}/$name'),
      codec: codec,
    );
    final (open, _) = await vault.create(password);
    open.store.write((w) {
      for (var i = 0; i < 3000; i++) {
        w.put('entry', 'e$i', '{"amount":$i,"note":"${'x' * 200}"}');
      }
    });
    return (vault, open);
  }

  bool has(EncryptedDatabase store, String id) =>
      store.rows().any((row) => row.id == id);

  /// Waits until the reset has read the records of [store].
  Future<void> untilRead(EncryptedDatabase store) async {
    while (!store.frozen) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    expect(store.isOpen, isTrue, reason: 'the reset is not done yet');
  }

  test('a write once the reset read the records is refused, and the reset '
      'goes on', () async {
    final (vault, open) = await opened('read');
    final reset = await open.keys.reset(password: password);
    final going = vault.resetKeys(open, reset.unlocked);
    await untilRead(open.store);
    expect(
      () => open.store.write((w) => w.put('entry', 'late', '{}')),
      throwsStateError,
    );
    await expectLater(
      open.store.writeApart([const RowChange.put('entry', 'apart', '{}')]),
      throwsStateError,
    );
    final next = await going;
    addTearDown(next.close);
    expect(has(next.store, 'e2999'), isTrue);
    expect(has(next.store, 'late'), isFalse);
    expect(has(next.store, 'apart'), isFalse);
  });

  test('a reset that fails after reading the records leaves the store '
      'written again', () async {
    final (vault, open) = await opened('fails');
    addTearDown(open.close);
    final reset = await open.keys.reset(password: password);
    // The new keyring cannot be written: the copy never goes in.
    Directory('${vault.directory.path}/keyring.json.new').createSync();
    await expectLater(
      vault.resetKeys(open, reset.unlocked),
      throwsA(isA<FileSystemException>()),
    );
    expect(open.store.frozen, isFalse);
    open.store.write((w) => w.put('entry', 'after', '{}'));
    expect(has(open.store, 'after'), isTrue);
  });

  test('an opening closed changes no keys: the keyring the ledger was '
      'opened with since stays', () async {
    final (vault, open) = await opened('closed');
    open.close();
    final kept = vault.keyringFile.readAsStringSync();
    final again = await vault.unlockWithPassword(password);
    addTearDown(again.close);
    final rotated = await open.keys.rotateRecovery();
    await expectLater(open.updateKeys(rotated.unlocked), throwsStateError);
    expect(vault.keyringFile.readAsStringSync(), kept);
  });

  for (final ms in [0, 1, 5, 20, 60]) {
    test('a change of the keys $ms ms into a reset is refused or kept, and '
        'the ledger opens with all it holds', () async {
      final (vault, open) = await opened('keys-$ms');
      final reset = await open.keys.reset(password: password);
      final going = vault.resetKeys(open, reset.unlocked);
      await Future<void>.delayed(Duration(milliseconds: ms));
      final changing = open
          .changeKeys((keys) async => keys.removePassphrase())
          .then<void>((_) {}, onError: (Object e) => expect(e, isStateError));
      (await going).close();
      await changing;
      final again = await vault.unlockWithRecovery(reset.recoveryCode);
      addTearDown(again.close);
      expect(again.store.count, 3000);
    });
  }

  // Written at 0, 1, 5 and 20 ms into the reset, the
  // write is kept in the new store, or refused; never taken and lost.
  for (final ms in [0, 1, 5, 20]) {
    test('a write $ms ms into a reset is kept or refused', () async {
      final (vault, open) = await opened('sync-$ms');
      final reset = await open.keys.reset(password: password);
      final going = vault.resetKeys(open, reset.unlocked);
      await Future<void>.delayed(Duration(milliseconds: ms));
      var refused = false;
      try {
        open.store.write((w) => w.put('entry', 'late', '{}'));
      } on StateError {
        refused = true;
      }
      final next = await going;
      addTearDown(next.close);
      expect(has(next.store, 'late'), !refused);
    });

    test('a write apart $ms ms into a reset is kept or refused', () async {
      final (vault, open) = await opened('apart-$ms');
      final reset = await open.keys.reset(password: password);
      final going = vault.resetKeys(open, reset.unlocked);
      await Future<void>.delayed(Duration(milliseconds: ms));
      var refused = false;
      final writing = open.store
          .writeApart([const RowChange.put('entry', 'late', '{}')])
          .then<void>((_) {}, onError: (Object _) => refused = true);
      final next = await going;
      addTearDown(next.close);
      await writing;
      expect(has(next.store, 'late'), !refused);
    });
  }
}
