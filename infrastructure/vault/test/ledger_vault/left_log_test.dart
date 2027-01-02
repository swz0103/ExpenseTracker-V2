// A ledger whose app was killed keeps the log of its last writes beside its
// database. Replaced, and the app stopped again part way: the log of the
// old database is never read into the new one.
import 'dart:io';

import 'package:test/test.dart';
import 'package:vault/backup_security.dart';
import 'package:vault/ledger_vault.dart';

const oldPassword = 'correct horse battery';
const newPassword = 'another long one';
final codec = KeyringCodec(kdf: PasswordKdf.insecureForTests);

void main() {
  late Directory directory;
  setUp(() => directory = Directory.systemTemp.createTempSync('left-log-'));
  tearDown(() => directory.deleteSync(recursive: true));

  LedgerVault vault(String name) =>
      LedgerVault(Directory('${directory.path}/$name'), codec: codec);

  /// A ledger made under [password] holding [id], its app killed with the
  /// last write in the log only: the database, its log and the keyring.
  Future<LedgerVault> killed(String name, String password, String id) async {
    final running = vault('$name-running');
    final (open, _) = await running.create(password);
    open.store.write((w) => w.put('entry', id, '{}'));
    final left = vault(name)..directory.createSync();
    for (final part in running.directory.listSync().whereType<File>()) {
      part.copySync('${left.directory.path}/${part.uri.pathSegments.last}');
    }
    open.close();
    return left;
  }

  Set<String> logs(LedgerVault vault) => {
    for (final file in vault.directory.listSync())
      if (file.path.endsWith('-wal') || file.path.endsWith('-shm'))
        file.uri.pathSegments.last,
  };

  // The checked copy and its keyring waiting, the old database deleted and
  // as many of its other files as the stop let go of.
  for (final gone in [
    ['ledger.db'],
    ['ledger.db', 'ledger.db-wal'],
    ['ledger.db', 'ledger.db-wal', 'ledger.db-shm'],
  ]) {
    test('the app stopped once $gone went: the ledger restored opens, with '
        'its own records', () async {
      final here = await killed('here', oldPassword, 'old');
      expect(logs(here), {'ledger.db-wal', 'ledger.db-shm'});
      final source = vault('source');
      final (made, _) = await source.create(newPassword);
      made.store.write((w) => w.put('entry', 'new', '{}'));
      made.close();
      final path = here.directory.path;
      source.databaseFile.copySync('$path/ledger.db.restore');
      source.keyringFile.copySync('$path/keyring.json.new');
      for (final name in gone) {
        File('$path/$name').deleteSync();
      }

      final back = await here.unlockWithPassword(newPassword);
      addTearDown(back.close);
      expect([for (final row in back.store.rows()) row.id], ['new']);
      expect(here.damagedCopies(), isEmpty);
    });
  }

  test('the app stopped before anything went: the old ledger opens with '
      'the writes of its log', () async {
    final here = await killed('here', oldPassword, 'old');
    final source = vault('source');
    (await source.create(newPassword)).$1.close();
    final path = here.directory.path;
    source.databaseFile.copySync('$path/ledger.db.restore');
    source.keyringFile.copySync('$path/keyring.json.new');
    final back = await here.unlockWithPassword(oldPassword);
    addTearDown(back.close);
    expect([for (final row in back.store.rows()) row.id], ['old']);
  });

  test('a first set-up killed before its keyring was written: set up again, '
      'the ledger opens', () async {
    final here = await killed('here', oldPassword, 'first');
    here.keyringFile.deleteSync();
    expect(here.exists, isFalse);
    final (open, _) = await here.create(newPassword);
    open.store.write((w) => w.put('entry', 'second', '{}'));
    open.close();
    final back = await here.unlockWithPassword(newPassword);
    addTearDown(back.close);
    expect([for (final row in back.store.rows()) row.id], ['second']);
  });
}
