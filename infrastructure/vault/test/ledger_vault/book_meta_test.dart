import 'dart:io';

import 'package:test/test.dart';
import 'package:vault/backup_security.dart';
import 'package:vault/ledger_backup.dart' show BookLineage;
import 'package:vault/ledger_vault.dart';

const password = 'correct horse battery';
final codec = KeyringCodec(kdf: PasswordKdf.insecureForTests);

/// Review 130 #7: the book made again from its records, or sealed with
/// new keys, keeps its history and what the app keeps beside its records
/// ([LedgerVault.bookMeta]: the trash's clock).
void main() {
  late Directory directory;
  late LedgerVault vault;

  setUp(() {
    directory = Directory.systemTemp.createTempSync('book-meta-');
    vault = LedgerVault(
      Directory('${directory.path}/ledger'),
      codec: codec,
      bookMeta: const ['trashClock', 'trashElapsed'],
    );
  });

  tearDown(() => directory.deleteSync(recursive: true));

  /// A book with a record, a lineage and a trash clock; closed.
  Future<int> made() async {
    final (open, _) = await vault.create(password);
    open.store.write((w) => w.put('account', 'cash', '{"name":"現金"}'));
    BookLineage.ensure(open.store);
    open.store.write((w) {
      w
        ..setMeta('trashClock', 20000)
        ..setMeta('trashElapsed', 1)
        ..setMeta('elsewhere', 7);
    }, counts: false);
    final lineage = open.store.meta(BookLineage.key)!;
    open.close();
    return lineage;
  }

  test('made again from its records: the same lineage and trash clock, '
      'and nothing else of its meta', () async {
    final lineage = await made();
    final keys = await codec.unlockWithPassword(
      Keyring.parse(vault.keyringFile.readAsStringSync()),
      password,
    );
    expect(await vault.salvage(keys), isA<Salvaged>());
    final opened = await vault.unlockWithPassword(password);
    addTearDown(opened.close);
    expect(opened.store.rows().single.id, 'cash');
    expect(opened.store.meta(BookLineage.key), lineage);
    expect(opened.store.meta('trashClock'), 20000);
    expect(opened.store.meta('trashElapsed'), 1);
    expect(opened.store.meta('elsewhere'), isNull);
  });

  test('sealed with new keys: the same lineage and trash clock', () async {
    final lineage = await made();
    final open = await vault.unlockWithPassword(password);
    final reset = await open.keys.reset(password: password);
    final opened = await vault.resetKeys(open, reset.unlocked);
    addTearDown(opened.close);
    expect(opened.store.meta(BookLineage.key), lineage);
    expect(opened.store.meta('trashClock'), 20000);
    expect(opened.store.meta('trashElapsed'), 1);
  });
}
