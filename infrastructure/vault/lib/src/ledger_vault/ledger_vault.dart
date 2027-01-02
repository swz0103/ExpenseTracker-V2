import 'dart:io';
import 'dart:math' show max;

import 'package:storage/files.dart' show syncFolder;
import 'package:storage/storage.dart';
import 'package:vault/backup_security.dart';

import '../ledger_backup/book_lineage.dart';
import '../problems.dart';
import 'rows_to_copy.dart';
import 'take_turns.dart';

/// An unlocked ledger: its keys and its open database.
final class OpenVault {
  OpenVault._(this._vault, this._keys, this.store);

  final LedgerVault _vault;
  UnlockedKeyring _keys;
  final EncryptedDatabase store;

  UnlockedKeyring get keys => _keys;

  /// Changes the keys to what [change] makes of them, such as a new
  /// password or device, in its turn ([LedgerVault.keyChanges]): made from
  /// the keys the change before left, so two asked for at once are both
  /// kept. Nothing is waited for in [change] that may not end, as a
  /// prompt: the next opening waits for it. Refused as [updateKeys] is.
  Future<void> changeKeys(
    Future<UnlockedKeyring> Function(UnlockedKeyring keys) change,
  ) => _vault.keyChanges(() async {
    _requireOpen();
    await updateKeys(await change(_keys));
  });

  /// Stores [keys], made from [OpenVault.keys] within one turn of
  /// [LedgerVault.keyChanges], and uses them from now on ([changeKeys]
  /// takes the turn itself). Refused with a [StateError] once this opening
  /// is closed: the ledger may have been opened again and its keyring
  /// changed since, which keys made from this one's would undo.
  Future<void> updateKeys(UnlockedKeyring keys) async {
    await _vault.save(keys, allowed: _requireOpen);
    _keys = keys;
  }

  void _requireOpen() {
    if (!store.isOpen) {
      throw StateError('The ledger was closed: its keys are not changed.');
    }
  }

  void close() => store.close();

  /// The databases kept beside this ledger ([LedgerVault.keptDatabases]).
  List<File> keptDatabases() => _vault.keptDatabases();

  /// Deletes [file], one of [keptDatabases], with its log.
  Future<void> deleteKept(File file) => _vault.deleteKept(file);
}

/// The ledger's files on this device: `keyring.json` next to `ledger.db`.
///
/// The keyring holds the database key wrapped by the password, the
/// recovery code and any device keys, so the database opens even if the
/// device key is lost, and nothing secret is kept in plain form. The
/// keyring file is replaced atomically.
final class LedgerVault {
  LedgerVault(
    this.directory, {
    required this.codec,
    this.now = DateTime.now,
    this.noteFailed,
    this.salvageFailed,
    this.stagingPageLimit,
    this.bookMeta = const [],
  });

  /// The keys of what the app keeps beside the records (its meta) that
  /// go on with the book when it is made again from its records
  /// ([salvage]) or sealed with new keys ([resetKeys]), as its history
  /// ([BookLineage]) does: the trash's clock. Not carried
  /// by a backup.
  final List<String> bookMeta;

  /// [BookLineage] and [bookMeta] as [store] keeps them, those it has.
  Map<String, int> _goingOn(EncryptedDatabase store) => {
    for (final key in [BookLineage.key, ...bookMeta]) key: ?store.meta(key),
  };

  /// Keeps [meta] ([_goingOn]) in [staging].
  static void _keepGoingOn(EncryptedDatabase staging, Map<String, int> meta) {
    if (meta.isEmpty) return;
    staging.write((w) {
      for (final MapEntry(:key, :value) in meta.entries) {
        w.setMeta(key, value);
      }
    }, counts: false);
  }

  final Directory directory;
  final KeyringCodec codec;

  /// The changes of the keys, in the order asked for: each is made from the
  /// keys the one before left ([OpenVault.changeKeys]). An opening waits for
  /// those asked for before it.
  final keyChanges = TakeTurns();

  /// What reads or writes the keyring and the files that go with it, one
  /// at a time, so that what a change or a replacement left part way is
  /// finished or undone ([_settle]) only once it has stopped. Taken within
  /// a turn of [keyChanges], never around one.
  final _files = TakeTurns();

  /// The time a damaged database is set aside at ([setAsideDamaged]):
  /// the app's clock, where the app is put together.
  final DateTime Function() now;

  /// Told when a note kept beside the database failed, and which
  /// ([KeptNote]): the one that records were kept here ([_recordsKept])
  /// could not be written as a write was kept (the write stands, and the
  /// note is tried again at the next write and the next opening); or the
  /// one that the journal was found damaged could not be let go of once
  /// the book was made again on opening (the next opening makes it again).
  final void Function(KeptNote note, Object error, StackTrace stack)?
  noteFailed;

  /// Told when making the book again as it opens ([salvage]) failed
  /// before the copy was put in place ([SalvageNotMade]), with why: the
  /// opening fails with that error, which says nothing of the book being
  /// made again, so the app notes it as it notes the same failure from
  /// its damage report.
  final void Function(Object error, StackTrace stack)? salvageFailed;

  /// The most pages a staging database ([_replace]) may grow to: a write
  /// past it is refused as on a full device (SQLITE_FULL). Tests use it to
  /// fill the staging database; the app leaves it null.
  final int? stagingPageLimit;

  File get keyringFile => File('${directory.path}/keyring.json');
  File get databaseFile => File('${directory.path}/ledger.db');
  File get _pending => File('${directory.path}/keyring.json.new');

  /// Kept once records were first written to the database here: without
  /// it, a database of no bytes was cut short before it held anything (a
  /// first launch interrupted), and opens as a new book.
  File get _recordsKept => File('${directory.path}/ledger.db.kept');

  /// Kept when the tables of the journal an earlier version kept were
  /// found damaged: the next opening makes the database again from its
  /// records first ([salvage]).
  File get _journalDamaged => File('${directory.path}/journal.damaged');

  /// A ledger is here: its keyring, or a complete replacement that a
  /// crash left before the rename. A half-written first keyring is not a
  /// ledger, so setup can start again.
  bool get exists => keyringFile.existsSync() || _completePending();

  bool _completePending() {
    if (!_pending.existsSync()) return false;
    try {
      Keyring.parse(_pending.readAsStringSync());
      return true;
    } on KeyringException {
      return false;
    } on FormatException {
      return false;
    }
  }

  /// First launch. Returns the vault and the recovery code, which is shown
  /// once and never stored.
  Future<(OpenVault, String)> create(String password) async {
    _requireAbsent();
    final created = await codec.create(password);
    return (await adopt(created.unlocked), created.recoveryCode);
  }

  /// A new device restoring a backup: the keyring comes from the backup
  /// header, already unlocked with the password or recovery code.
  Future<OpenVault> adopt(UnlockedKeyring keys) async {
    _requireAbsent();
    await directory.create(recursive: true);
    if (await databaseFile.exists()) await databaseFile.delete();
    // A new ledger: no records were written to it yet, nor a journal
    // found damaged in it.
    if (await _recordsKept.exists()) await _recordsKept.delete();
    if (await _journalDamaged.exists()) await _journalDamaged.delete();
    // The database first, then the keyring: a keyring without a database
    // then always means the database was lost (see [missingDatabase]).
    _openStore(databaseFile, keys).close();
    await _write(keys.keyring);
    return _open(keys);
  }

  Future<OpenVault> unlockWithPassword(String password) async {
    final keyring = await _keyring();
    return _openKept(await codec.unlockWithPassword(keyring, password));
  }

  Future<OpenVault> unlockWithRecovery(String recoveryCode) async {
    final keyring = await _keyring();
    return _openKept(await codec.unlockWithRecovery(keyring, recoveryCode));
  }

  /// Opens with the recovery code, or with the backup passphrase where one
  /// is set ([KeyringCodec.unlockWithCode]).
  Future<OpenVault> unlockWithCode(String typed) async {
    final keyring = await _keyring();
    return _openKept(await codec.unlockWithCode(keyring, typed));
  }

  /// Opens with the backup passphrase, as a ledger restored from a backup
  /// does until a password is set for it.
  Future<OpenVault> unlockWithPassphrase(String passphrase) async {
    final keyring = await _keyring();
    return _openKept(await codec.unlockWithPassphrase(keyring, passphrase));
  }

  Future<OpenVault> unlockWithDevice(
    String deviceId,
    DeviceKeyWrapper wrapper,
  ) async {
    final keyring = await _keyring();
    return _openKept(await codec.unlockWithDevice(keyring, deviceId, wrapper));
  }

  /// Opens the ledger again with [keys] it was open with a moment ago,
  /// as when a restore from settings is given up: nothing is typed again.
  /// The keys must be this ledger's as it is kept now.
  Future<OpenVault> reopen(UnlockedKeyring keys) async {
    final keyring = await _keyring();
    if (keyring.id != keys.keyring.id) {
      throw const VaultException(VaultProblem.otherLedger);
    }
    return _openKept(keys);
  }

  /// Stores a changed keyring: a new password, recovery code, device or
  /// backup key. It must belong to this ledger; [allowed] throws when, as
  /// its turn comes, it may no longer be stored.
  Future<void> save(UnlockedKeyring keys, {void Function()? allowed}) =>
      _files(() async {
        allowed?.call();
        final current = await _settledKeyring();
        if (current.id != keys.keyring.id) {
          throw const VaultException(VaultProblem.otherLedger);
        }
        await _write(keys.keyring);
      });

  void _requireAbsent() {
    if (exists) throw const VaultException(VaultProblem.alreadyExists);
  }

  File get _staging => File('${directory.path}/ledger.db.restore');

  /// The sealed receipt photos kept beside the ledger, each sealed by a
  /// [FileBox] of purpose `receipts` under its file name.
  Directory get receiptsDirectory => Directory('${directory.path}/receipts');

  /// Files a [restore] or [resetKeys] puts beside the ledger, each at its
  /// path under [directory] (such as `receipts/r1.etr`). Written while
  /// the staging database is filled, and moved into place with it, after
  /// its check: never before, so a restore that fails keeps the photos
  /// here as they were.
  Directory get stagedFiles => Directory('${directory.path}/files.restore');

  /// The files [stagedFiles] replaced, until the move is done.
  Directory get _replacedFiles => Directory('${directory.path}/files.replaced');

  /// Finishes, or undoes, what a crash during [restore], [resetKeys] or
  /// [_write] left part way, so the keyring, the database and the files
  /// beside it belong together:
  ///
  /// - the copy still waiting beside a database: the restore had not
  ///   begun replacing, so the copy, its files and its keyring go and the
  ///   ledger here stays as it was;
  /// - the copy waiting and no database: the old one was already gone,
  ///   so what is left of its log goes too (SQLite would read it into the
  ///   copy), and the copy goes into place, then its files, with the
  ///   keyring written for it;
  /// - no copy and a complete new keyring: the database is the new one
  ///   (or the same, for a changed password), so its files go into place
  ///   and the new keyring is used.
  Future<void> _settle() async {
    if (await _staging.exists()) {
      if (!await databaseFile.exists() && _completePending()) {
        await _deleteDatabase(databaseFile);
        await _staging.rename(databaseFile.path);
      } else {
        await _dropStagedFiles();
        await _deleteDatabase(_staging);
        if (await keyringFile.exists() && await _pending.exists()) {
          await _pending.delete();
        }
        return;
      }
    }
    if (_completePending()) {
      await _placeStagedFiles();
      if (await keyringFile.exists()) await _placeKeyring();
    } else {
      // Files of a copy that never went into place.
      await _dropStagedFiles();
    }
  }

  /// Moves every file of [stagedFiles] into place, the one it replaces
  /// first aside into [_replacedFiles], then lets those go. Done again
  /// after a crash, it picks up where it stopped.
  Future<void> _placeStagedFiles() async {
    final staged = stagedFiles;
    if (await staged.exists()) {
      final files = [
        for (final entity in staged.listSync(recursive: true))
          if (entity is File) entity,
      ]..sort((a, b) => a.path.compareTo(b.path));
      for (final file in files) {
        final path = file.path.substring(staged.path.length + 1);
        final target = File('${directory.path}/$path');
        if (await target.exists()) {
          final aside = File('${_replacedFiles.path}/$path');
          await aside.parent.create(recursive: true);
          await target.rename(aside.path);
        }
        await target.parent.create(recursive: true);
        await file.rename(target.path);
      }
      await staged.delete(recursive: true);
    }
    if (await _replacedFiles.exists()) {
      await _replacedFiles.delete(recursive: true);
    }
  }

  Future<void> _dropStagedFiles() async {
    if (await stagedFiles.exists()) await stagedFiles.delete(recursive: true);
    if (await _replacedFiles.exists()) {
      await _replacedFiles.delete(recursive: true);
    }
  }

  Future<Keyring> _keyring() => _files(_settledKeyring);

  /// The keyring, read within a turn of [_files].
  Future<Keyring> _settledKeyring() async {
    await _settle();
    if (!await keyringFile.exists()) {
      // A crash during the replace leaves only the new file behind.
      if (!_completePending()) {
        throw const VaultException(VaultProblem.missing);
      }
      await _placeStagedFiles();
      await _placeKeyring();
    }
    try {
      return Keyring.parse(await keyringFile.readAsString());
    } on KeyringException {
      throw const VaultException(VaultProblem.damagedKeyring);
    } on FormatException {
      throw const VaultException(VaultProblem.damagedKeyring);
    }
  }

  /// Renames the keyring written beside over the one in use, then asks
  /// the disk to keep the folder's new name too ([syncFolder]): the
  /// keyring's bytes were flushed as it was written, and without the
  /// folder a power cut could bring back the old keyring for a database
  /// already the new one's.
  Future<void> _placeKeyring() async {
    await _pending.rename(keyringFile.path);
    syncFolder(directory);
  }

  /// Writes the new file in full, then renames it over the old one, so a
  /// crash leaves either the old keyring or the new one, never half.
  Future<void> _write(Keyring keyring) async {
    await _pending.writeAsString(keyring.encode(), flush: true);
    await _placeKeyring();
  }

  /// Restores a backup as this device's ledger, all or nothing. [fill]
  /// writes into a staging database, which must pass SQLite's integrity
  /// check, and puts the files the backup carries into [stagedFiles].
  /// Only then is its keyring written beside the old one, the database
  /// renamed into place, then the files, and the keyring, which is what
  /// makes a ledger exist, named last. A failure before the check leaves
  /// things as they were, the photos too; a crash after it is finished on
  /// the next open ([_settle]).
  ///
  /// With [replacing], a closed ledger already here is replaced, as when
  /// a backup is restored from settings: until the copy has passed its
  /// check the old ledger is untouched, and a failure before then keeps
  /// it. The app keeps a backup of it first.
  ///
  /// The restored book's revision goes on, one further, from the higher
  /// of the revision [fill] leaves (the backup's) and [revisionBefore],
  /// the most this phone's ledger is known to have stood at: the restore
  /// counts as a change, so no backup or delivery made before it passes
  /// for one of the book restored, and a new one is due.
  ///
  /// [current] are the keys of the ledger replaced, when known: a backup
  /// taken before a reset of the keys ([resetKeys]) brings back the older
  /// keys, so the photos here that it does not carry, sealed under
  /// [current], are sealed again under [keys] with the rest of the
  /// restore, staged and crash-safe the same way.
  Future<OpenVault> restore(
    UnlockedKeyring keys,
    Future<void> Function(EncryptedDatabase staging) fill, {
    bool replacing = false,
    int revisionBefore = 0,
    UnlockedKeyring? current,
  }) async {
    if (!replacing) _requireAbsent();
    // The ledger replaced, where the backup's keys open it (a backup of
    // the same book): the restore goes on from above it too.
    final replaced = replacing ? _revisionOrZero(keys) : 0;
    await _replace(keys, (staging) async {
      await fill(staging);
      final from = max(staging.revision, max(revisionBefore, replaced));
      // A new history: the backups of the book restored over, and of the
      // book on another phone, are never taken for older ones of this.
      staging.write((w) {
        w.continueRevision(from);
        w.setMeta(BookLineage.key, BookLineage.fresh());
      });
      if (current != null && !_sameKey(current, keys)) {
        await _sealAgain(current, keys, keepStaged: true);
      }
    });
    // The backup is in place: copies set aside as damaged before it are
    // let go of but the newest few, and a journal found damaged
    // went with the database it was in.
    await pruneDamagedCopies();
    if (await _journalDamaged.exists()) await _journalDamaged.delete();
    return _open(keys);
  }

  /// The revision the database here stands at, read with [keys]; 0 when
  /// there is none, or it does not open with them (another ledger's, or
  /// damaged): then nothing of it is known.
  int _revisionOrZero(UnlockedKeyring keys) {
    if (!databaseFile.existsSync()) return 0;
    try {
      final old = _openStore(databaseFile, keys);
      try {
        return old.revision;
      } finally {
        old.close();
      }
    } on Object {
      // Not this ledger's, or not readable: the app layer's figure stands.
      return 0;
    }
  }

  /// Replaces every key of the ledger [open] with [next]
  /// ([UnlockedKeyring.reset]): the database is copied, record by record,
  /// into a new one encrypted with the new database key, and the receipt
  /// photos and the inbox key are sealed again under it, the same staged
  /// and checked way as [restore], so a crash at any step leaves either
  /// the old ledger with its old keys or the new one with its new keys.
  /// [open] is closed once the copy has passed its check; on a failure
  /// before then it stays open and nothing changed.
  ///
  /// Afterwards the old keyring, as an older backup carries it, opens
  /// only the old keys: no longer this database or these photos.
  Future<OpenVault> resetKeys(OpenVault open, UnlockedKeyring next) async {
    final old = open.keys;
    if (open._vault != this || next.keyring.id != old.keyring.id) {
      throw const VaultException(VaultProblem.otherLedger);
    }
    try {
      await _replace(
        next,
        (staging) => _copyKeyed(open, old, next, staging),
        beforeSwap: open.close,
      );
    } on Object {
      // The copy did not go in: the ledger stays as it was, and is
      // written again.
      open.store.thaw();
      rethrow;
    }
    return _open(next);
  }

  /// Copies the records of [open] into [staging], and seals the files
  /// again from [old] to [next] ([resetKeys]).
  Future<void> _copyKeyed(
    OpenVault open,
    UnlockedKeyring old,
    UnlockedKeyring next,
    EncryptedDatabase staging,
  ) async {
    // A write of the ledger's own running on a worker is waited for:
    // the store is not read under it. A read apart (a
    // backup) lets it be read, and is not waited for. What the copy
    // takes is read and the store frozen in one step ([rowsToCopy]), and
    // from then on the store takes no write until the swap closes it:
    // one after the read would not reach the copy, and is refused rather
    // than lost.
    final rows = await rowsToCopy(open.store);
    final revision = open.store.revision;
    final book = open.store.meta(EncryptedDatabase.bookVersionKey);
    final goingOn = _goingOn(open.store);
    // Written on a worker isolate, so a large book does not hold the
    // screen still while it is copied.
    await staging.writeApart([
      for (final row in rows) RowChange.put(row.shelf, row.id, row.body),
    ]);
    // The book's version goes with its records, so the book re-keyed is
    // not brought up again, nor copied first as before an upgrade. The
    // layout needs nothing: both files are at this build's.
    if (book != null) {
      staging.write(
        (w) => w.setMeta(EncryptedDatabase.bookVersionKey, book),
        counts: false,
      );
    }
    // The same book going on: the same history ([BookLineage]), and
    // the same trash clock ([bookMeta]).
    _keepGoingOn(staging, goingOn);
    // The revision goes on from the ledger's, one further: the book is
    // the same, but under new keys, so every backup and delivery of it
    // as it stood (sealed with the old keys) is behind it and a new one
    // is due by the rhythm.
    staging.write((w) => w.continueRevision(revision));
    await _sealAgain(old, next);
  }

  /// Whether [a] and [b] seal files alike: the same database key.
  static bool _sameKey(UnlockedKeyring a, UnlockedKeyring b) {
    final x = a.databaseKey;
    final y = b.databaseKey;
    if (x.length != y.length) return false;
    for (var i = 0; i < x.length; i++) {
      if (x[i] != y[i]) return false;
    }
    return true;
  }

  /// Seals the receipt photos and the inbox key again, from the box of
  /// [old] to that of [next], into [stagedFiles]. A file the old box does
  /// not open (not this ledger's) is left as it is; with [keepStaged], so
  /// is one a backup already put into [stagedFiles].
  Future<void> _sealAgain(
    UnlockedKeyring old,
    UnlockedKeyring next, {
    bool keepStaged = false,
  }) async {
    final receipts = receiptsDirectory;
    if (await receipts.exists()) {
      final from = await FileBox.derive(old, FileBox.receipts);
      final to = await FileBox.derive(next, FileBox.receipts);
      for (final entity in receipts.listSync()) {
        if (entity is! File) continue;
        final name = entity.uri.pathSegments.last;
        final staged = File('${stagedFiles.path}/receipts/$name');
        if (keepStaged && await staged.exists()) continue;
        final List<int> plain;
        try {
          plain = await from.open(name, await entity.readAsBytes());
        } on Object {
          continue;
        }
        await staged.parent.create(recursive: true);
        await staged.writeAsBytes(await to.seal(name, plain), flush: true);
      }
    }
    // The inbox's private key (LedgerInbox), so what was posted while
    // locked still opens.
    const inboxKey = LedgerInbox.keyName;
    final inbox = File('${directory.path}/$inboxKey');
    final inboxStaged = File('${stagedFiles.path}/$inboxKey');
    if (await inbox.exists() && !(keepStaged && await inboxStaged.exists())) {
      try {
        final from = await FileBox.derive(old, FileBox.inbox);
        final to = await FileBox.derive(next, FileBox.inbox);
        final seed = await from.open(inboxKey, await inbox.readAsBytes());
        await stagedFiles.create(recursive: true);
        await File('${stagedFiles.path}/$inboxKey')
            .writeAsBytes(await to.seal(inboxKey, seed), flush: true);
      } on Object {
        // Not this ledger's: the inbox makes a new one when it opens.
      }
    }
  }

  /// Fills a staging database and [stagedFiles], checks it, then puts
  /// both in place with [keys]' keyring (see [restore]). [beforeSwap]
  /// runs once the copy is checked, before anything here changes.
  ///
  /// With [keepOld], the database replaced is set aside as damaged
  /// ([setAsideDamaged]) rather than let go of.
  Future<void> _replace(
    UnlockedKeyring keys,
    Future<void> Function(EncryptedDatabase staging) fill, {
    void Function()? beforeSwap,
    bool keepOld = false,
  }) => _files(() async {
    await directory.create(recursive: true);
    final staging = _staging;
    await _dropStagedFiles();
    await _deleteDatabase(staging);
    var committed = false;
    try {
      final store = _openStore(staging, keys);
      try {
        await fill(store);
        // On a worker: a large copy is checked without holding the
        // screen still.
        if (await store.workApart(_checked) != 'ok') {
          throw const VaultException(VaultProblem.damagedRestore);
        }
      } finally {
        store.close();
      }
      if (await File('${staging.path}-wal').exists()) {
        throw const VaultException(VaultProblem.damagedRestore);
      }
      // The new keyring is written in full before the database changes,
      // and named last: a crash between any two steps leaves what
      // [_settle] can finish or undo, never a keyring, a database and
      // files that do not belong together.
      await _pending.writeAsString(keys.keyring.encode(), flush: true);
      beforeSwap?.call();
      committed = true;
      if (keepOld) {
        await setAsideDamaged();
      } else {
        await _deleteDatabase(databaseFile);
      }
      await staging.rename(databaseFile.path);
      // The copy holds records: a database here of no bytes from now on is
      // damage, not a first launch cut short.
      await _noteRecordsKept();
      await _placeStagedFiles();
      await _placeKeyring();
    } on Object {
      // Once the old database is gone, only going forward is left: the
      // next open finishes it ([_settle]).
      if (!committed) {
        await _dropStagedFiles();
        await _deleteDatabase(staging);
        // Written by this call, for a copy that does not go in.
        if (await _pending.exists()) await _pending.delete();
        if (!exists) await _deleteDatabase(databaseFile);
      }
      rethrow;
    }
  });

  /// Opens the ledger kept here, which must still have its database. One
  /// set aside as damaged, and not yet replaced by a backup, is still
  /// damaged: opening never starts an empty book in its place.
  ///
  /// A database of no bytes that never held a record ([_recordsKept]) is
  /// a first launch cut short: it opens as the new book it was to be. One
  /// whose journal was found damaged is made again from its records first
  /// ([salvage]).
  Future<OpenVault> _openKept(UnlockedKeyring keys) async {
    if (!await databaseFile.exists()) {
      if (damagedCopies().isNotEmpty) {
        throw const StorageUnavailable(StorageProblem.damaged);
      }
      throw const VaultException(VaultProblem.missingDatabase);
    }
    if (!await _recordsKept.exists() &&
        await databaseFile.length() == 0 &&
        EncryptedDatabase.cutShort(databaseFile)) {
      await _deleteDatabase(databaseFile);
    } else if (await _journalDamaged.exists()) {
      // Made again where the records can be read; else opened as it is,
      // and found damaged as it is read. One that failed before it was
      // put in place fails this opening, the file as it was: the next
      // opening makes it again.
      // Once this launch has failed to make it [salvageTries] times, it
      // is set aside as damaged instead: a failure that does
      // not go away would otherwise bring the lock screen back forever.
      // A note that could not be let go of is kept in the error log, as
      // the damage report's path keeps it: else every launch
      // makes the book again without a word of why.
      switch (await salvage(keys)) {
        case SalvageNotMade(:final error, :final stack, :final gaveUp):
          salvageFailed?.call(error, stack);
          if (!gaveUp) Error.throwWithStackTrace(error, stack);
          await setAsideDamaged();
          Error.throwWithStackTrace(
            const StorageUnavailable(StorageProblem.damaged),
            stack,
          );
        case Salvaged(noteKept: (final error, final stack)):
          noteFailed?.call(KeptNote.journalDamaged, error, stack);
        case Salvaged() || SalvageUnreadable():
          break;
      }
    }
    return _open(keys);
  }

  /// Notes that the journal's tables of the database here were found
  /// damaged, so the next opening makes it again from its records
  /// ([salvage]), should this session not get to it.
  Future<void> noteJournalDamaged() async {
    await directory.create(recursive: true);
    await _journalDamaged.writeAsString('', flush: true);
  }

  /// Makes the database here again from its records alone, closed:
  /// a page found damaged in the tables of the journal an earlier
  /// version kept, derived from the records and kept no more, costs
  /// nothing kept.
  /// Every record and the book's version are read from it on a worker,
  /// so a large book does not hold the screen still, and written into a
  /// new database, checked and put in its place as a restore is
  /// ([restore]). The old file is set aside as damaged
  /// ([setAsideDamaged]), so it can still be sent for a look; once the
  /// book made again has opened, the copies are let go of but the newest
  /// [keptDamagedCopies] and those set aside since the book last opened
  /// ([pruneDamagedCopies]).
  ///
  /// [Salvaged] once the copy is put in place; [SalvageUnreadable] when
  /// the records themselves cannot be read whole, and [SalvageNotMade]
  /// when anything else fails before the copy is put in place (a disk
  /// full as it is written): the database is then left exactly as it
  /// was. A failure once the copy is being put in place is thrown: only
  /// going forward is left, which the next opening finishes.
  Future<Salvage> salvage(UnlockedKeyring keys) async {
    var placing = false;
    try {
      final (List<RowChange>, int?, int) kept;
      var goingOn = const <String, int>{};
      try {
        final old = _openStore(databaseFile, keys);
        try {
          // Best effort: meta that cannot be read starts afresh, as a
          // book restored does.
          try {
            goingOn = _goingOn(old);
          } on Object {
            goingOn = const {};
          }
          kept = await old.readApart(_keptOf);
        } finally {
          old.close();
        }
      } on StorageUnavailable catch (error) {
        if (error.problem == StorageProblem.damaged) {
          return const SalvageUnreadable();
        }
        rethrow;
      }
      final (changes, book, revision) = kept;
      await _replace(
        keys,
        (staging) async {
          await staging.writeApart(changes);
          if (book != null) {
            staging.write(
              (w) => w.setMeta(EncryptedDatabase.bookVersionKey, book),
              counts: false,
            );
          }
          // The same book: the same history, the same trash clock.
          _keepGoingOn(staging, goingOn);
          // The same book under the same keys: it stands at the revision it
          // had, so its backups and deliveries still match it.
          staging.write((w) => w.continueRevision(revision), counts: false);
        },
        beforeSwap: () => placing = true,
        keepOld: true,
      );
    } on Object catch (error, stack) {
      if (placing) rethrow;
      // A disk full goes away once room is made: it is never what sets
      // a healthy book aside.
      if (!isNoSpace(error)) _salvagesNotMade++;
      return SalvageNotMade(
        error,
        stack,
        gaveUp: _salvagesNotMade >= salvageTries,
      );
    }
    _salvagedUnopened = true;
    // The copy is in place: a note that cannot be let go of only means
    // the next opening makes the book again, never that it was not made.
    try {
      if (await _journalDamaged.exists()) await _journalDamaged.delete();
    } on Object catch (error, stack) {
      return Salvaged(noteKept: (error, stack));
    }
    return const Salvaged();
  }

  /// How many times one launch tries to make the book again and fails
  /// before the copy is put in place ([SalvageNotMade]) before it gives
  /// up and has the book set aside as damaged. A failure
  /// for want of room ([isNoSpace]) is not counted.
  static const salvageTries = 3;

  /// The [SalvageNotMade]s of this launch.
  var _salvagesNotMade = 0;

  /// A book made again ([salvage]) and not yet opened: once it opens, the
  /// copies set aside are let go of but the newest few.
  var _salvagedUnopened = false;

  /// The records of [snapshot] as changes that put them in a new
  /// database, the book's version and the revision: run on the worker
  /// that read them.
  static Future<(List<RowChange>, int?, int)> _keptOf(
    StoreSnapshot snapshot,
  ) async => (
    [
      for (final row in snapshot.rows)
        RowChange.put(row.shelf, row.id, row.body),
    ],
    snapshot.book,
    snapshot.revision,
  );

  /// [ApartStore.integrityCheck], run on the worker.
  static Future<String> _checked(ApartStore store) async =>
      store.integrityCheck();

  Future<OpenVault> _open(UnlockedKeyring keys) async {
    try {
      final store = _openStore(databaseFile, keys);
      try {
        // Kept by a version before the note: a book written to has them
        // (read from the store's own numbers, not its records).
        if (store.revision > 0) await _noteRecordsKept();
      } on Object {
        store.close();
        rethrow;
      }
      if (_salvagedUnopened) {
        try {
          await pruneDamagedCopies();
          _salvagedUnopened = false;
        } on FileSystemException {
          // Let go of at the next opening, or the next restore.
        }
      }
      // The book opened: copies set aside before now may be let go of.
      _asideSinceOpen.clear();
      return OpenVault._(this, keys, store);
    } on StorageUnavailable catch (error) {
      if (error.problem == StorageProblem.damaged) {
        // Kept aside as it is, never written over nor erased: a restore
        // then puts the backup where it was.
        await setAsideDamaged();
        rethrow;
      }
      if (error.problem != StorageProblem.oldFormat) rethrow;
    }
    // A ledger from before records were kept as rows cannot be read: it
    // is set aside, never erased, and the keys open a new, empty one.
    for (final suffix in ['', '-wal', '-shm']) {
      final part = File('${databaseFile.path}$suffix');
      if (await part.exists()) {
        await part.rename('${directory.path}/ledger-v2.db$suffix');
      }
    }
    return OpenVault._(this, keys, _openStore(databaseFile, keys));
  }

  /// Every key here comes from the keyring's authenticated unwrap: the
  /// database's own, so a first page it does not open is damage, not a
  /// wrong key (EncryptedDatabase.open).
  EncryptedDatabase _openStore(File file, UnlockedKeyring keys) =>
      EncryptedDatabase.open(
        file,
        StorageKey(keys.databaseKey),
        keyVouched: true,
        written: file.path == databaseFile.path ? _noteRecordsKeptNow : null,
        pageLimit: file.path == _staging.path ? stagingPageLimit : null,
        writtenFailed: switch (noteFailed) {
          final told? => (error, stack) => told(
            KeptNote.recordsKept,
            error,
            stack,
          ),
          null => null,
        },
      );

  /// Notes that the database here has held records ([_recordsKept]).
  Future<void> _noteRecordsKept() async {
    if (!await _recordsKept.exists()) {
      await _recordsKept.writeAsString('', flush: true);
    }
  }

  /// [_noteRecordsKept] from a write as it is kept, before the next.
  void _noteRecordsKeptNow() {
    if (!_recordsKept.existsSync()) {
      _recordsKept.writeAsStringSync('', flush: true);
    }
  }

  /// How a database set aside as damaged is named, before its number
  /// and time.
  static const _damagedPrefix = 'ledger-damaged-';

  /// A copy's number, after [_damagedPrefix]: one more than any copy
  /// here, so the order copies were set aside in never hangs on the
  /// phone's clock, which can be set back.
  static final _numbered = RegExp(r'^ledger-damaged-n(\d+)-');

  /// How many digits a copy's number is written with, so names sort as
  /// numbers do in a file list.
  static const _numberDigits = 6;

  /// How many copies set aside as damaged a restore leaves, the newest
  /// ([pruneDamagedCopies]).
  static const keptDamagedCopies = 2;

  /// The copies set aside since the book here last opened: never let go
  /// of, the newest damage being the one to send for a look whatever
  /// the clock said. Held in memory: a restart before the
  /// next opening leaves the next prune to keep the newest few only.
  final _asideSinceOpen = <String>{};

  /// Lets go of the copies set aside as damaged but the newest
  /// [keptDamagedCopies], each with its log: once a backup is restored,
  /// older ones are of no more use than the newest to send for a look.
  /// One set aside since the book last opened is kept all the same.
  Future<void> pruneDamagedCopies() async {
    final copies = damagedCopies();
    if (copies.length <= keptDamagedCopies) return;
    for (final copy in copies.take(copies.length - keptDamagedCopies)) {
      if (_asideSinceOpen.contains(copy.path)) continue;
      await _deleteDatabase(copy);
    }
  }

  /// Sets the database here aside as damaged, with its log, under
  /// a name of the next number and the time it was ([damagedCopies]):
  /// never erased, so it can still be sent for a look; the ledger then
  /// has no database until a backup is restored. Its path; null when
  /// there was none to set aside.
  Future<File?> setAsideDamaged() async {
    if (!await databaseFile.exists()) return null;
    // 2026-11-24T09:58:50.578Z, with no colon, which some file systems
    // refuse.
    final at = now().toUtc().toIso8601String().replaceAll(':', '-');
    var number = damagedCopies().fold(0, (high, f) => max(high, _numberOf(f)));
    File aside;
    do {
      number++;
      final digits = '$number'.padLeft(_numberDigits, '0');
      aside = File('${directory.path}/${_damagedPrefix}n$digits-$at.db');
    } while (await aside.exists());
    for (final suffix in ['', '-wal', '-shm']) {
      final part = File('${databaseFile.path}$suffix');
      if (await part.exists()) await part.rename('${aside.path}$suffix');
    }
    _asideSinceOpen.add(aside.path);
    return aside;
  }

  /// The number [copy] was set aside under; 0 for one named by a version
  /// before copies were numbered, which came before every numbered one.
  static int _numberOf(File copy) {
    final match = _numbered.firstMatch(copy.uri.pathSegments.last);
    return match == null ? 0 : int.parse(match.group(1)!);
  }

  /// The databases set aside as damaged here ([setAsideDamaged]), oldest
  /// first: by their number, then (those named before numbers) by name.
  List<File> damagedCopies() {
    if (!directory.existsSync()) return const [];
    return [
      for (final entity in directory.listSync())
        if (entity is File &&
            entity.uri.pathSegments.last.startsWith(_damagedPrefix) &&
            entity.path.endsWith('.db'))
          entity,
    ]..sort((a, b) {
      final byNumber = _numberOf(a).compareTo(_numberOf(b));
      return byNumber != 0 ? byNumber : a.path.compareTo(b.path);
    });
  }

  /// The databases kept here beside the ledger, oldest first: the copies
  /// set aside as damaged ([damagedCopies]) and a ledger set aside in the
  /// old format (`ledger-v2.db`). Each is still encrypted with the keys it
  /// was made under, so a reset of the keys leaves them openable with the
  /// old ones: the app lists them for the person to take away.
  List<File> keptDatabases() => [
    ...damagedCopies(),
    if (_oldFormatCopy.existsSync()) _oldFormatCopy,
  ];

  /// Where a ledger from before records were kept as rows is set aside.
  File get _oldFormatCopy => File('${directory.path}/ledger-v2.db');

  /// Deletes [file], one of [keptDatabases], with its log. Any other file
  /// is refused ([ArgumentError]): the ledger itself is never taken.
  Future<void> deleteKept(File file) async {
    if (!keptDatabases().any((kept) => kept.path == file.path)) {
      throw ArgumentError.value(file.path, 'file', 'not a kept database');
    }
    await _deleteDatabase(file);
  }

  /// Deletes [file], then its log: stopped in between, the log alone is
  /// left, never a database without the writes still in it.
  static Future<void> _deleteDatabase(File file) async {
    for (final suffix in ['', '-wal', '-shm', '-journal']) {
      final part = File('${file.path}$suffix');
      if (await part.exists()) await part.delete();
    }
  }
}

/// A note kept beside the database whose write or removal failed
/// ([LedgerVault.noteFailed]).
enum KeptNote {
  /// Records were kept here (`ledger.db.kept`), written as a write is.
  recordsKept,

  /// The journal was found damaged (`journal.damaged`), let go of once
  /// the book is made again.
  journalDamaged,
}

/// How making the database again from its records went
/// ([LedgerVault.salvage]).
sealed class Salvage {
  const Salvage();
}

/// Made again and put in place; the old file set aside as damaged.
final class Salvaged extends Salvage {
  const Salvaged({this.noteKept});

  /// Why the note that the journal was found damaged could not be let go
  /// of, if it could not: the next opening makes the book again.
  final (Object, StackTrace)? noteKept;
}

/// The records themselves cannot be read whole: nothing made, the
/// database left exactly as it was.
final class SalvageUnreadable extends Salvage {
  const SalvageUnreadable();
}

/// Making it again failed before the copy was put in place (a disk full
/// as it was written, say): the database is left exactly as it was, and
/// can be made again later. [error] is what failed.
final class SalvageNotMade extends Salvage {
  const SalvageNotMade(this.error, this.stack, {this.gaveUp = false});

  final Object error;
  final StackTrace stack;

  /// This launch has failed to make it [LedgerVault.salvageTries] times:
  /// the book is to be set aside as damaged rather than tried again.
  final bool gaveUp;
}
