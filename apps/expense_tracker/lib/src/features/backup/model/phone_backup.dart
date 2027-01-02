import '../../../core/platform/app_files.dart';

import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../../core/messages/backup_messages.dart';
import 'backup_settings.dart';
import 'backup_standing.dart';
import '../../../core/diagnostics/error_log.dart';
import '../../../core/diagnostics/error_steps.dart';
import '../../../core/time/app_clock.dart';
import 'backup_keeping.dart';
import 'backup_rules.dart';
import '../../../core/diagnostics/app_fault.dart';

/// The folder chosen cannot be kept: Android gave no lasting permission
/// for it, as for the storage's top or 下載 since Android 11.
final class FolderRejected implements AppFault {
  const FolderRejected();

  @override
  String toString() => '這個位置不能存備份';
}

/// The phone's folder chosen for backups no longer lets the app write:
/// the person took the permission back. The background job hands the
/// same as its code (`BackupPlan.FOLDER_DENIED`).
final class FolderDenied implements AppFault {
  const FolderDenied();

  @override
  String toString() => 'FolderDenied';
}

/// A file in the chosen folder.
typedef FolderFile = ({String id, String name, DateTime modified});

/// What the chosen folder says it holds, and whether that is all of it
/// (`whole`): one still fetching its list leaves files out.
typedef FolderListing = ({List<FolderFile> files, bool whole});

/// How a backup's key epoch is read from its first bytes: how many to
/// read first (`start`), how many of them hold the header (`extent`, from
/// those first ones), and the epoch they name (`epochIn`); the last two
/// throw when they are not a backup's start ([headerBytes]).
/// `EncryptedBackupManager.head`.
typedef BackupHead = ({
  int start,
  int Function(List<int> first) extent,
  int Function(List<int> leading) epochIn,
});

/// Whether a backup marked with the key epoch [sealed] was sealed with
/// keys before those of [now]: the one rule for the outbox, the folder
/// and Drive. One not marked (null) is: it was
/// written by a version from before the marks, so before the reset.
bool sealedBefore(int? sealed, int now) => sealed == null || sealed < now;

/// What a backup's header says of the book it holds: the ledger's
/// revision, and the history (lineage) of the book, null for one written
/// before backups carried it (`BackupHeader.lineage`).
typedef BackupMark = ({int revision, String? lineage});

/// How a backup's [BackupMark] is read from its first bytes, as a
/// [BackupHead] reads its epoch: `start` and `extent` say how many, and
/// `markIn` what they say. `EncryptedBackupManager.facts`.
typedef BackupFacts = ({
  int start,
  int Function(List<int> first) extent,
  BackupMark Function(List<int> leading) markIn,
});

/// The leading bytes of a backup that hold its header, read by [read]
/// (a file's first that many bytes) in two steps: [start] of them, then
/// as many as [extent] finds they say, when that is more.
/// A header is a few KB; its most is 1 MiB, never read whole
/// for one that is not.
Future<List<int>> headerBytes(
  int start,
  int Function(List<int> first) extent,
  Future<List<int>> Function(int bytes) read,
) async {
  final first = await read(start);
  final end = extent(first);
  return end <= first.length ? first : read(end);
}

/// [file]'s leading bytes that hold its header ([headerBytes]).
Future<List<int>> _headerOfFile(
  File file,
  int start,
  int Function(List<int> first) extent,
) async {
  final read = await file.open();
  try {
    return await headerBytes(start, extent, (bytes) async {
      await read.setPosition(0);
      return read.read(bytes);
    });
  } finally {
    await read.close();
  }
}

/// What [file], a backup about to be copied, says in its header, read by
/// [facts]; null without them, or when it cannot be read (logged as
/// [step]).
Future<BackupMark?> markOfFile(
  BackupFacts? facts,
  File file, {
  required String step,
}) async {
  if (facts == null) return null;
  try {
    return facts.markIn(await _headerOfFile(file, facts.start, facts.extent));
  } on Object catch (error, stack) {
    ErrorLog.instance.record(step, error, stack);
    return null;
  }
}

/// The key epoch [file], a backup, is sealed with, read by [head] from its
/// first bytes; null without one, or when it cannot be read (logged as
/// [step]).
Future<int?> epochOfFile(
  BackupHead? head,
  File file, {
  required String step,
}) async {
  if (head == null) return null;
  try {
    return head.epochIn(await _headerOfFile(file, head.start, head.extent));
  } on Object catch (error, stack) {
    ErrorLog.instance.record(step, error, stack);
    return null;
  }
}

/// Whether [file], a backup, is sealed with the key [epoch] itself, read
/// by [head] from its first bytes; one that cannot be read (logged as
/// [step]) is not. Not [sealedBefore]'s converse: an epoch is how many
/// backup keys a keyring holds, so one later than the book's own was
/// sealed by another keyring (a book replaced by a restore of an older
/// one), not with the keys of now.
Future<bool> sealedWith(
  BackupHead head,
  int epoch,
  File file, {
  required String step,
}) async => await epochOfFile(head, file, step: step) == epoch;

/// The backup just written into the phone's folder could not be read
/// back as the one written: nothing older is let go for it, the
/// copy is taken away, and it is written again at the next
/// backup.
final class FolderCopyUnread implements AppFault {
  const FolderCopyUnread();

  @override
  String toString() => 'FolderCopyUnread';
}

/// A folder on the phone chosen once, which the app keeps writing into:
/// Android's folder chooser and its documents API; a fake in tests.
abstract interface class FolderPort {
  /// Opens the folder chooser at Documents; the folder's address and
  /// name, or null when the person cancels. Throws [FolderRejected] when
  /// the folder picked cannot be kept.
  Future<({String uri, String name})?> pick();

  /// Whether the app may still write into [uri]: the person can take the
  /// permission back.
  Future<bool> allowed(String uri);

  /// Gives the permission for [uri] back.
  Future<void> forget(String uri);

  /// The files in [uri]; it throws when the folder does not answer.
  Future<FolderListing> list(String uri);

  /// Copies [file] into [uri] as [name], under another name until all of
  /// it is there and read back the same: the new file's id, which the
  /// folder may name apart when [name] is taken (`name (1)`); null when
  /// it does not tell. It throws when the copy is not whole.
  Future<String?> write(String uri, File file, String name);
  Future<void> delete(String uri, String id);

  /// The first bytes of file [id], at most [bytes] of them: enough to
  /// read a backup's header without copying the whole file.
  Future<List<int>> head(String uri, String id, int bytes);

  /// Whether the backup [id] is there to its end, told without its keys:
  /// not one a write cut short left.
  Future<bool> whole(String uri, String id);
}

/// Backups to a folder on the phone, such as one in Documents that the
/// phone's own backup or a computer can copy: chosen once, then written
/// daily or weekly when the ledger changed, each with the receipt photos.
/// The newest five are kept ([BackupKeeping]); the app only touches its
/// own files there.
final class PhoneBackup extends ChangeNotifier {
  PhoneBackup(
    this._folder,
    this._preferences, {
    required this._withBackup,
    required this._revision,
    required String ledger,
    this._facts,
    DateTime Function()? clock,
  }) : _mark = BackupRules.markOf(ledger),
       _clock = clock ?? AppClock.now;

  /// How a backup in the folder tells the revision it holds: the one just
  /// written is read back before an older one is let go, and the older
  /// ones are told apart by it rather than by the phone's clock. None (as
  /// in tests of other things): by the times in their names alone.
  final BackupFacts? _facts;

  final FolderPort _folder;
  final BackupSettings _preferences;
  final Future<void> Function(Future<void> Function(File file) use) _withBackup;
  final int Function() _revision;
  final DateTime Function() _clock;

  /// The ledger's mark in its backups' names ([BackupRules.markOf]).
  final String _mark;

  bool get on => _preferences.phoneFolder != null;
  String get folderName => _preferences.phoneFolderName;
  bool get daily => _preferences.phoneDaily;
  DateTime? get backedUp => _preferences.phoneBackedUp;

  /// A backup is being written; shared by every [PhoneBackup] of the run.
  bool get busy => _busy;
  static var _busy = false;

  /// What went wrong with the last backup made by itself; null when it
  /// went well.
  String? get problem => _problem;
  String? _problem;

  /// The folder chosen no longer lets the app write ([FolderDenied]), as
  /// last found by a backup or by [check]: the settings say so and offer
  /// to choose again, until a folder is chosen.
  bool get denied => _denied;
  var _denied = false;

  /// Whether this opening tried by itself yet, as [lateAt] waits for.
  var _tried = false;

  /// The folder as late at [now] ([LateBackup.of]), and why; null while it
  /// is not. Not before this opening's own try, which backs up a book
  /// opened after days away.
  LateBackup? lateAt(DateTime now) => !on || busy || !_tried
      ? null
      : LateBackup.of(
          BackupWords.folderShort,
          last: backedUp,
          now: now,
          every: BackupRules.phoneEvery(daily: daily),
          changed: _preferences.phoneRevision != _revision(),
          failed: denied || problem != null,
          why: denied
              ? BackupWords.folderDenied
              : problem != null
              ? BackupWords.lastFailed
              : null,
        );

  /// Asks whether the folder chosen still lets the app write, and notes
  /// it in [denied]: a refusal the background job met shows too.
  Future<void> check() async {
    final uri = _preferences.phoneFolder;
    if (uri == null) return;
    final refused = !await _folder.allowed(uri);
    if (refused == _denied || _preferences.phoneFolder != uri) return;
    _denied = refused;
    notifyListeners();
  }

  /// Asks for a folder and writes a first backup into it. False when the
  /// person cancelled.
  Future<bool> choose() async {
    final picked = await _folder.pick();
    if (picked == null) return false;
    _preferences.phoneFolderSet(picked.uri, name: picked.name);
    _denied = false;
    await backUpNow();
    return true;
  }

  /// Stops; the backups in the folder stay.
  Future<void> stop() async {
    final uri = _preferences.phoneFolder;
    _preferences.phoneFolderSet(null);
    _problem = null;
    _denied = false;
    notifyListeners();
    if (uri != null) await _folder.forget(uri);
  }

  void setDaily(bool daily) => _preferences.update(phoneDaily: daily);

  /// Writes a backup now.
  Future<void> backUpNow() => _write();

  /// Writes a backup when one is due by the chosen rhythm and the ledger
  /// changed since the last, or [anyway]. True when one was written; a
  /// failure is kept in [problem] rather than thrown.
  Future<bool> backUpIfDue({bool anyway = false}) async {
    if (!on || _busy) return false;
    _tried = true;
    final due = BackupRules.due(
      backedUp,
      _clock(),
      every: BackupRules.phoneEvery(daily: daily),
      changed: _preferences.phoneRevision != _revision(),
    );
    if (!due && !anyway) return false;
    try {
      await _write();
      return true;
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.phoneBackup, error, stack);
      // Exception to error words: kept for the log; the screen says only
      // that the last backup did not work (上次沒有成功).
      _problem = ErrorLog.describe(error);
      notifyListeners();
      return false;
    }
  }

  /// The name of this ledger's backup taken at [at]: sorts by time.
  String nameAt(DateTime at) => BackupRules.phoneName(_mark, at);

  Future<void> _write() async {
    final uri = _preferences.phoneFolder;
    if (uri == null || _busy) return;
    _busy = true;
    notifyListeners();
    try {
      if (!await _folder.allowed(uri)) {
        _denied = true;
        throw const FolderDenied();
      }
      _denied = false;
      final at = _clock();
      BackupMark mark = (revision: _revision(), lineage: null);
      final name = nameAt(at);
      String? id;
      await _withBackup((file) async {
        // The revision the backup holds: a change kept since it was asked
        // is in it.
        mark =
            await markOfFile(_facts, file, step: ErrorSteps.phoneBackup) ??
            mark;
        id = await _folder.write(uri, file, name);
      });
      // Found by the id the folder gave it, not by its name: a second
      // backup in one minute is named apart. A folder that
      // gives no id (none on Android) has it found by its name, and a
      // copy found so that does not read back is not taken away: it may
      // be an older backup of that name.
      final written = id ?? await _named(uri, name);
      if (written == null || !await _readsBack(uri, written, mark)) {
        // Taken away: tried again, it never leaves copy after copy.
        await _dropUnread(uri, id);
        throw const FolderCopyUnread();
      }
      _preferences.phoneBackup(at, mark.revision);
      _problem = null;
      await _prune(uri, written, mark);
    } finally {
      _busy = false;
      notifyListeners();
    }
  }

  /// This ledger's backups in the folder sealed before a reset of the
  /// keys at [at], newest first: those whose header, read by [head],
  /// names a key epoch before [epoch]. One whose header cannot be read is
  /// judged by the
  /// time in its name, and in the minute of [at] by when the file was
  /// written; a folder that gives no such time (0) keeps it out of the
  /// list. None when no folder is chosen.
  Future<List<FolderFile>> writtenBefore(
    DateTime at, {
    required int epoch,
    required BackupHead head,
  }) async {
    final uri = _preferences.phoneFolder;
    if (uri == null) return const [];
    final then = nameAt(at);
    return [
      for (final file in _oursOf(await _folder.list(uri)))
        if (switch (await _epochOf(uri, file, head)) {
          final sealed? => sealedBefore(sealed, epoch),
          null =>
            file.name.compareTo(then) < 0 ||
                (file.name == then &&
                    file.modified.millisecondsSinceEpoch > 0 &&
                    file.modified.isBefore(at)),
        })
          file,
    ];
  }

  /// The key epoch [file]'s header names; null when it cannot be read.
  Future<int?> _epochOf(String uri, FolderFile file, BackupHead head) async {
    try {
      return head.epochIn(await _headOf(uri, file.id, head.start, head.extent));
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.oldKeyBackups, error, stack);
      return null;
    }
  }

  /// Deletes this ledger's backup [id] from the folder ([writtenBefore]).
  Future<void> remove(String id) async {
    final uri = _preferences.phoneFolder;
    if (uri == null) return;
    await _folder.delete(uri, id);
  }

  /// The id of the file [name] in the folder; null when it is not there.
  Future<String?> _named(String uri, String name) async =>
      (await _folder.list(uri)).files
          .where((f) => f.name == name)
          .firstOrNull
          ?.id;

  /// This ledger's backups in [listing], newest first.
  List<FolderFile> _oursOf(FolderListing listing) => [
    for (final file in listing.files)
      if (file.name.startsWith(BackupRules.phonePrefix(_mark)) &&
          file.name.endsWith(BackupRules.suffix))
        file,
  ]..sort((a, b) => b.name.compareTo(a.name));

  /// Whether the backup just [written] reads back as the one of [mark]:
  /// its revision, of its lineage, there to its end; without [_facts], it
  /// is taken as written.
  Future<bool> _readsBack(String uri, String written, BackupMark mark) async =>
      _facts == null || await _markOf(uri, written) == mark;

  /// Takes away the copy [id] that did not read back; one that cannot be
  /// taken away is logged, the backup still said not to have worked.
  Future<void> _dropUnread(String uri, String? id) async {
    if (id == null) return;
    try {
      await _folder.delete(uri, id);
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.phoneBackup, error, stack);
    }
  }

  /// The leading bytes of the file [id] that hold its header, two asks of
  /// the folder ([headerBytes]).
  Future<List<int>> _headOf(
    String uri,
    String id,
    int start,
    int Function(List<int> first) extent,
  ) => headerBytes(start, extent, (bytes) => _folder.head(uri, id, bytes));

  /// What the header of the file [id] says; null when it cannot be read,
  /// or when the file is not there to its end: half a backup, whatever
  /// its header says, is never one of those kept in place of a whole one.
  Future<BackupMark?> _markOf(String uri, String id) async {
    final facts = _facts;
    if (facts == null) return null;
    try {
      final mark = facts.markIn(
        await _headOf(uri, id, facts.start, facts.extent),
      );
      return await _folder.whole(uri, id) ? mark : null;
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.phoneBackup, error, stack);
      return null;
    }
  }

  /// When [file] was taken, by the time in its name; by when the folder
  /// says it was written when its name has none.
  DateTime _takenAt(FolderFile file) =>
      AppFiles.backupTimeIn(file.name) ?? file.modified;

  /// Deletes this ledger's backups in the folder beyond those kept
  /// ([BackupKeeping]), never the one just written, [written], of
  /// [mark]; other files in the folder, another ledger's backups among
  /// them, are never touched. None goes while the folder does not list
  /// all it holds, the one written among it. The backup is there
  /// whatever comes of this: what cannot be read or taken away is logged
  /// and tried again after the next one.
  Future<void> _prune(String uri, String written, BackupMark mark) async {
    final List<FolderFile> gone;
    try {
      final listing = await _folder.list(uri);
      final ours = _oursOf(listing);
      if (!listing.whole || !ours.any((f) => f.id == written)) return;
      final seen = <KeptBackup<FolderFile>>[];
      for (final file in ours) {
        final read = file.id == written ? mark : await _markOf(uri, file.id);
        seen.add((
          item: file,
          revision: read?.revision,
          at: _takenAt(file),
          lineage: read?.lineage,
        ));
      }
      gone = BackupKeeping.beyond(seen, written: (f) => f.id == written);
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.phoneTrim, error, stack);
      return;
    }
    for (final old in gone) {
      try {
        await _folder.delete(uri, old.id);
      } on Object catch (error, stack) {
        ErrorLog.instance.record(ErrorSteps.phoneTrim, error, stack);
      }
    }
  }
}
