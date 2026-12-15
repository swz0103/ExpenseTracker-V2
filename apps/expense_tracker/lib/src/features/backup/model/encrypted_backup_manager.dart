import 'dart:io';
import 'dart:math';

import 'package:core/foundation_values.dart';
import 'package:domain/data_exchange.dart' show FileText, readFileText;
import 'package:vault/ledger_backup.dart';
import 'package:vault/ledger_vault.dart';

import '../../../core/messages/backup_messages.dart';
import '../../../core/messages/key_failures.dart' as words;
import '../../../core/platform/startup.dart';
import 'backup_manager.dart';
import 'hand_over.dart';
import 'backup_keeping.dart';
import 'phone_backup.dart' show BackupFacts, BackupHead, BackupMark;
import '../../../core/time/app_clock.dart';
import '../../../core/diagnostics/error_log.dart';
import '../../../core/diagnostics/error_steps.dart';
import '../../../core/platform/app_files.dart';
import 'backup_rules.dart';
import 'own_backups.dart';

/// The keys and backups of the open encrypted ledger.
final class EncryptedBackupManager implements BackupManager {
  EncryptedBackupManager(
    this._startup,
    this._vault, {
    this._beforeLock,
    Future<bool> Function(String path, String name)? export,
    this._pick,
    this._still,
  }) : _export = export ?? _toDownloads;

  final Startup _startup;
  final OpenVault _vault;

  /// Waits for what the screens still have to keep, such as the ledger's
  /// queued changes.
  final Future<void> Function()? _beforeLock;

  /// Whether this opening is still the open one and not being closed
  /// (`OpenedLedger`'s); [Startup.isOpen] when none is given.
  final bool Function()? _still;

  /// Hands a backup file to the person: the system's save dialog on a
  /// phone, the Downloads folder on a computer.
  final Future<bool> Function(String path, String name) _export;

  /// Lets the person choose a file and returns the path of a copy: the
  /// system's file picker on a phone; none on a computer.
  final Future<String?> Function()? _pick;

  static Future<bool> _toDownloads(String path, String name) async {
    final home =
        Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'];
    if (home == null) return false;
    final downloads = Directory('$home/Downloads');
    await downloads.create(recursive: true);
    await File(path).copy('${downloads.path}/$name');
    return true;
  }

  /// The sealed receipt photos, by name, for a backup to carry.
  Map<String, File> _receipts() {
    final folder = Directory('${_startup.directory.path}/${AppFiles.receipts}');
    if (!folder.existsSync()) return const {};
    return {
      for (final entity in folder.listSync())
        if (entity is File) entity.uri.pathSegments.last: entity,
    };
  }

  /// Where a file to hand over is written until the person has it;
  /// emptied at each start (leftovers.dart).
  Directory get _exports => exportsIn(_startup.directory);

  @override
  Future<bool> exportBackup() async {
    // A backup taken out of the phone carries the receipt photos too; the
    // weekly ones on the phone stay small. It is written to [_exports], not
    // beside the weekly ones, so it never fills the cloud backup's quota.
    final file = await _write(_exports, withPhotos: true);
    try {
      final saved = await _export(
        file.path,
        file.path.split(RegExp(r'[/\\]')).last,
      );
      if (saved) {
        await _exported.writeAsString(
          AppClock.now().toUtc().toIso8601String(),
          flush: true,
        );
      }
      return saved;
    } finally {
      if (file.existsSync()) await file.delete();
    }
  }

  /// Notes when a backup was last handed over by hand.
  File get _exported => File('${_startup.directory.path}/exported-at');

  @override
  DateTime? get exportedAt {
    final file = _exported;
    if (!file.existsSync()) return null;
    return DateTime.tryParse(file.readAsStringSync().trim())?.toLocal();
  }

  /// The ledger's revision: it changes with every change kept.
  int get revision => _vault.store.revision;

  /// The ledger's own id, the same in its backups and on another phone it
  /// is restored to.
  String get ledgerId => _vault.keys.keyring.id;

  /// The backup key epoch backups are sealed with now: raised by a reset
  /// of the keys (or a new backup key), so older ones can be told apart.
  int get backupEpoch => _vault.keys.currentBackupEpoch;

  /// How a backup's key epoch is read from its first bytes alone, for one
  /// in the folder chosen on the phone (`PhoneBackup.writtenBefore`).
  static const BackupHead head = (
    reach: LedgerBackup.headerReach,
    epochIn: _epochIn,
  );

  static int _epochIn(List<int> leading) =>
      LedgerBackup.headerOf(leading).backupEpoch;

  /// How a backup's revision and lineage are read from its first bytes
  /// alone, for those in the folder chosen on the phone (`PhoneBackup`).
  static const BackupFacts facts = (
    reach: LedgerBackup.headerReach,
    markIn: _markIn,
  );

  static BackupMark _markIn(List<int> leading) {
    final header = LedgerBackup.headerOf(leading);
    return (revision: header.revision, lineage: header.lineage);
  }

  /// Writes a backup with the receipt photos where files wait to be handed
  /// over, gives it to [use], then deletes it.
  Future<T> withBackup<T>(
    Future<T> Function(File file) use, {
    bool withPhotos = true,
  }) async {
    final file = await _write(_exports, withPhotos: withPhotos);
    try {
      return await use(file);
    } finally {
      if (file.existsSync()) await file.delete();
    }
  }

  /// Writes a backup, with the receipt photos unless told not to, into
  /// [folder] and leaves it there, for the background job to deliver
  /// (outbox.dart).
  Future<File> writeInto(Directory folder, {bool withPhotos = true}) =>
      _write(folder, withPhotos: withPhotos);

  @override
  Future<bool> exportFile(String name, String text) =>
      // Written beside the ledger only until it is handed over.
      textHandOver(_startup.directory, _export)(name, text);

  @override
  Future<bool> exportBytes(String name, List<int> bytes) =>
      handOver(_exports, name, bytes, _export);

  @override
  Future<FileText?> readFile() async {
    final path = await _pick?.call();
    if (path == null) return null;
    final file = File(path);
    try {
      return readFileText(await file.readAsBytes());
    } finally {
      if (file.existsSync()) await file.delete();
    }
  }

  /// Where the weekly backups are kept.
  Directory get _folder =>
      Directory('${_startup.directory.path}/${AppFiles.backups}');

  /// Writes an encrypted backup into the backups folder and returns its
  /// path.
  Future<String> backUp({bool withPhotos = false}) async {
    final file = await _write(_folder, withPhotos: withPhotos);
    return file.path;
  }

  /// What a backup's file name starts with, before the time it was taken
  /// (`BackupWords.phoneNameStart` finds them): a mark, not
  /// `Words.appName`, that stays as it is whatever the app is called.
  static const _backupName = BackupWords.backupMark;

  /// The backups being written, one after another: two at once could take
  /// the same name in the same millisecond (F65).
  var _writing = Future<void>.value();

  /// Runs [work] once every backup asked for before it is written.
  Future<T> _oneAtATime<T>(Future<T> Function() work) {
    final run = _writing.then((_) => work());
    _writing = run.then<void>((_) {}, onError: (Object _) {});
    return run;
  }

  /// Writes an encrypted backup into [folder], named [name] and the time
  /// it was taken, once the backups asked for before are written.
  Future<File> _write(
    Directory folder, {
    required bool withPhotos,
    String name = _backupName,
  }) =>
      _oneAtATime(() => _writeNow(folder, withPhotos: withPhotos, name: name));

  /// [_write], to be called only while no other backup is written.
  Future<File> _writeNow(
    Directory folder, {
    required bool withPhotos,
    required String name,
  }) async {
    final now = AppClock.now();
    final two = twoDigits;
    final stamp =
        '${BusinessDate.of(now).compact}'
        '-${two(now.hour)}${two(now.minute)}${two(now.second)}'
        '${now.millisecond.toString().padLeft(3, '0')}';
    await folder.create(recursive: true);
    var file = File('${folder.path}/$name-$stamp${BackupRules.suffix}');
    // Two written in the same millisecond, as the outbox may.
    for (var n = 2; file.existsSync(); n++) {
      file = File('${folder.path}/$name-$stamp-$n${BackupRules.suffix}');
    }
    // Written beside and renamed once whole: a write cut short, as when
    // the phone stops the app, never looks like a backup, and so never
    // takes the place of one of the good ones kept. Its name is its own,
    // so no other write can take it away before the rename (F65).
    // Two draws below 2^30: `1 << 32` is 0 on the web, where
    // `nextInt(0)` throws (review 102, R102-1).
    final random = Random.secure();
    final tag = [
      for (var i = 0; i < 2; i++) random.nextInt(_draw).toRadixString(36),
    ].join();
    final part = File('${file.path}.$tag.part');
    // A large change being kept on a worker is waited for: the backup
    // reads the whole book in one read on a worker (readApart, D41), as
    // one state (DAT-03). Nothing waits between this and that read.
    final store = _vault.store;
    while (store.busyApart) {
      await store.idle;
    }
    try {
      await LedgerBackup.write(
        store: _vault.store,
        keys: _vault.keys,
        file: part,
        backupId: PublicId.generate().value,
        createdAt: now,
        files: withPhotos ? _receipts() : const {},
      );
      return await part.rename(file.path);
    } on Object {
      if (part.existsSync()) part.deleteSync();
      rethrow;
    }
  }

  /// Every backup the app keeps on the phone, the weekly ones and the
  /// copies kept before a restore or an upgrade, with the key epoch it
  /// was sealed with and when it was taken; one whose header cannot be
  /// read is left out, noted.
  Future<List<(File, int, DateTime)>> keptBackups() async {
    final kept = <(File, int, DateTime)>[];
    for (final file in [
      ..._backups(),
      ..._startup.folder.keptBeforeRestore(),
    ]) {
      try {
        final header = await LedgerBackup.readHeader(file);
        kept.add((file, header.backupEpoch, header.createdAt));
      } on Object catch (error, stack) {
        ErrorLog.instance.record(ErrorSteps.backupHeader, error, stack);
      }
    }
    return kept;
  }

  @override
  Future<({int count, int bytes})?> ownBackups() => countFiles([
    (_folder, BackupRules.suffix),
    (_startup.folder.beforeRestore, AppFiles.backupEnd),
  ]);

  /// The databases kept beside the ledger (copies set aside as damaged,
  /// a ledger set aside in the old format), each with when it was last
  /// written: still encrypted with the keys they were made under.
  List<(File, DateTime)> keptDatabases() => [
    for (final file in _vault.keptDatabases())
      if (file.existsSync()) (file, file.lastModifiedSync()),
  ];

  /// Deletes [file], one of [keptDatabases], with its log.
  Future<void> deleteKeptDatabase(File file) => _vault.deleteKept(file);

  /// The backups in the backups folder, newest first; their names carry the
  /// time they were taken.
  List<File> _backups() {
    if (!_folder.existsSync()) return const [];
    return [
      for (final entity in _folder.listSync())
        if (entity is File && entity.path.endsWith(BackupRules.suffix)) entity,
    ]..sort((a, b) => b.path.compareTo(a.path));
  }

  /// Writes a backup when one is due ([BackupRules.due]): none was taken
  /// yet, the last is older than [every] and the ledger changed since, or
  /// the last was taken by a clock set wrong, after now (COR-02). The new
  /// one is read through before any is let go (PRF-07); then only those
  /// [BackupKeeping] keeps stay. Returns the new backup's path, or null
  /// when none was due.
  Future<String?> backUpIfDue({Duration every = BackupRules.own}) async {
    final now = AppClock.now();
    final kept = <KeptBackup<File>>[];
    // The last taken, of those not taken after now.
    KeptBackup<File>? last;
    for (final file in _backups()) {
      try {
        final header = await LedgerBackup.readHeader(file);
        final backup = (
          item: file,
          revision: header.revision,
          at: header.createdAt,
          lineage: header.lineage,
        );
        kept.add(backup);
        if (!backup.at.isAfter(now) &&
            (last == null || backup.at.isAfter(last.at))) {
          last = backup;
        }
      } on Object catch (error, stack) {
        // Unreadable: no backup to wait for, and let go as the others.
        ErrorLog.instance.record(ErrorSteps.backupHeader, error, stack);
        kept.add((
          item: file,
          revision: null,
          at: file.lastModifiedSync(),
          lineage: null,
        ));
      }
    }
    final due = BackupRules.due(
      last?.at,
      now,
      every: every,
      changed: last?.revision != _vault.store.revision,
    );
    if (!due) return null;
    final path = await backUp();
    final file = File(path);
    final BackupHeader written;
    try {
      written = await LedgerBackup.verify(file, _vault.keys);
    } on Object {
      // Not whole: it never takes the place of a good one.
      if (file.existsSync()) await file.delete();
      rethrow;
    }
    kept.add((
      item: file,
      revision: written.revision,
      at: written.createdAt,
      lineage: written.lineage,
    ));
    final gone = BackupKeeping.beyond(kept, kept: (f) => f.path == path);
    for (final old in gone) {
      await old.delete();
    }
    return path;
  }

  /// Keeps `LedgerFolder.cloudCopy`, the copy Android's own backup takes to
  /// the person's Google account, as the ledger now stands, without its
  /// photos (they go to Drive or a folder). Written again only when the
  /// ledger changed since. True when it was written. Asked for twice at
  /// once, the second waits for the first and finds the copy current
  /// (F65: the two had raced over one file).
  Future<bool> keepCloudCopy() => _oneAtATime(_keepCloudCopy);

  Future<bool> _keepCloudCopy() async {
    final target = _startup.folder.cloudCopy;
    if (target.existsSync()) {
      try {
        final header = await LedgerBackup.readHeader(target);
        // The same revision sealed with keys since reset is written again:
        // the old keys must not stay in the person's Google account.
        if (header.revision == _vault.store.revision &&
            header.backupEpoch == backupEpoch) {
          return false;
        }
      } on Object catch (error, stack) {
        // Unreadable: written again.
        ErrorLog.instance.record(ErrorSteps.backupHeader, error, stack);
      }
    }
    // Written in exports/, not in cloud/: Android's backup takes all of
    // cloud/, so a write cut short there would go to the person's Google
    // account. Renamed over the last one in the same storage: Android
    // never takes half a file.
    final file = await _writeNow(
      _exports,
      withPhotos: false,
      name: _backupName,
    );
    await target.parent.create(recursive: true);
    await file.rename(target.path);
    return true;
  }

  @override
  DateTime? get cloudCopyAt {
    final copy = _startup.folder.cloudCopy;
    return copy.existsSync() ? copy.lastModifiedSync() : null;
  }

  @override
  DateTime? get googleTakenAt {
    final file = File('${_startup.directory.path}/google-backup-taken');
    if (!file.existsSync()) return null;
    final ms = int.tryParse(file.readAsStringSync().trim());
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  @override
  bool get hasPassword => !_startup.passwordless;

  @override
  final KeysChanged keysChanged = KeysChanged();

  @override
  bool get canUseFingerprint => hasPassword && _startup.device != null;

  @override
  bool get fingerprintOn => _startup.deviceEnrolled;

  @override
  Future<bool> turnFingerprint({required bool on}) async {
    if (on) return _startup.enrolDevice();
    await _startup.removeDevice();
    return true;
  }

  @override
  bool get passwordBelowRule => hasPassword && _startup.passwordBelowRule;

  @override
  String get passwordRule => words.passwordRule;

  @override
  String? refusePassword(String password) => words.passwordRefusal(password);

  @override
  String get passphraseRule => words.passphraseRule;

  @override
  String? refusePassphrase(String passphrase) =>
      words.passphraseRefusal(passphrase);

  /// Runs [change], a refusal by the keys said in words ([KeyRefused]).
  static Future<T> _said<T>(Future<T> Function() change) async {
    try {
      return await change();
    } on Exception catch (error) {
      final said = words.keyRefusal(error);
      if (said == null) rethrow;
      throw KeyRefused(said);
    }
  }

  @override
  bool get hasBackupPassphrase => _vault.keys.keyring.hasPassphrase;

  @override
  Future<void> setBackupPassphrase(String passphrase) => _said(
    () async => _vault.updateKeys(await _vault.keys.setPassphrase(passphrase)),
  );

  @override
  Future<void> removeBackupPassphrase() =>
      _vault.updateKeys(_vault.keys.removePassphrase());

  /// Keeps what the screens still have to write, then replaces every key;
  /// the app opens the ledger afresh on the new ones and shows the new
  /// recovery code.
  @override
  Future<void> resetKeys(String? currentPassword) async {
    await _beforeLock?.call();
    await _said(() => _startup.resetKeys(password: currentPassword));
    keysChanged.changed();
  }

  @override
  Future<void> setPassword(String next) async {
    await changePassword(await _startup.quickSecret(), next);
    await _startup.forgetQuickKey();
    keysChanged.changed();
  }

  @override
  Future<void> changePassword(String current, String next) => _said(() async {
    await _startup.codec.unlockWithPassword(_vault.keys.keyring, current);
    await _vault.updateKeys(await _vault.keys.changePassword(next));
    keysChanged.changed();
  });

  @override
  Future<String> newRecoveryCode() => _startup.newRecoveryCode(_vault);

  /// Not once this opening is closing: the code stays for the next one.
  @override
  Future<void> recoverySeen(String code) async {
    if (_still?.call() ?? _startup.isOpen(_vault)) {
      await _startup.recoverySeen(code);
    }
  }

  @override
  bool get recoveryGiven => _startup.folder.recoveryGiven.existsSync();

  /// Locks once queued changes are kept and the backups being written
  /// have read what they need, so nothing writes to or reads from a
  /// closed store (ARC-04: the weekly backup did). Neither wait has a
  /// bound, unlike the leaving work before it (`LifecycleServices.leaving`):
  /// both are the app's own writes to its files, which end, and cutting
  /// one would close the store under it (review 135 LOW-4). A reset of
  /// the keys under way is waited for by `Startup.lock`.
  @override
  Future<void> lock() async {
    await _beforeLock?.call();
    await _writing;
    _startup.lock();
  }

  /// Keeps the ledger as it was before a restore from settings, with its
  /// photos, apart from the weekly backups. The two taken last stay, by
  /// when their backups say they were taken (their names do not sort by
  /// time: a copy Android brought back is named `brought-back-…`), and
  /// that copy is never one of those let go; the lock screen offers them
  /// to restore, and compares the backup chosen with this one.
  @override
  Future<String> restoreAnother() async {
    await _beforeLock?.call();
    final folder = _startup.folder.beforeRestore;
    final kept = await _write(folder, withPhotos: true);
    final header = await LedgerBackup.readHeader(kept);
    final older = [
      for (final (file, header) in await _startup.folder.keptLedgers())
        if (!file.uri.pathSegments.last.startsWith('brought-back') &&
            !file.uri.pathSegments.last.startsWith(_beforeUpgrade))
          (file, header),
    ];
    // keptLedgers is newest first; one that cannot be read counts as the
    // oldest.
    for (final (old, _) in older.skip(2)) {
      await old.delete();
    }
    _startup.lockToRestore(header);
    return kept.path;
  }

  /// How the copies [keepBeforeUpgrade] keeps are named.
  static const _beforeUpgrade = 'before-upgrade';

  /// Keeps the ledger as it is, with its photos, where the ledgers kept
  /// before a restore are, before an earlier version's book is brought up
  /// to this one (book_migrations.dart): the lock screen offers it to
  /// restore. The two written last stay; these are apart from the copies
  /// kept before a restore and never let go for them.
  Future<File> keepBeforeUpgrade() async {
    final folder = _startup.folder.beforeRestore;
    final kept = await _write(folder, withPhotos: true, name: _beforeUpgrade);
    // keptLedgers is newest first, by the time in each header; the one
    // just written stays whatever the times say.
    final copies = [
      kept,
      for (final (file, _) in await _startup.folder.keptLedgers())
        if (file.uri.pathSegments.last.startsWith(_beforeUpgrade) &&
            file.path != kept.path)
          file,
    ];
    for (final old in copies.skip(2)) {
      await old.delete();
    }
    return kept;
  }
}

/// The bound of each draw naming a backup's part file: 2^30, below the
/// 2^32 `Random.nextInt` takes on every platform.
const _draw = 1073741824;
