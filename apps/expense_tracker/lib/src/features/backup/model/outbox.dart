import 'dart:convert';
import 'dart:io';
import 'dart:math';

import '../../../core/diagnostics/app_fault.dart';
import '../../../core/diagnostics/error_steps.dart';
import 'backup_names.dart' show BackupLeft, BackupPlace;
import 'backup_settings.dart';
import 'backup_rules.dart';
import 'phone_backup.dart'
    show BackupFacts, BackupHead, epochOfFile, markOfFile;
import '../../../core/diagnostics/error_log.dart';
import '../../../core/time/app_clock.dart';
import '../../../core/formatting/json_fields.dart';
import '../../../core/platform/app_files.dart';
import '../../../core/platform/one_at_a_time.dart';
import '../../../core/platform/replaced_files.dart';

/// Backups that reach the phone's folder and Google Drive without the app
/// being opened. The ledger's key is only in the open app, so the backup
/// is written, already encrypted, when the app is left with changes not
/// yet in a backup: into `outbox/`, beside `ready.json` saying what it
/// is. A background job (BackupWorker.kt) delivers it when one is due by
/// the chosen rhythm, and notes each delivery in `delivered.json`, which
/// the app reads back into [BackupSettings] when it is next opened. The job
/// never needs the key, and never sees anything but the sealed backup.
///
/// The receipt photos a backup carries are not written here again: it
/// names them, `ready.json` lists them, and the job adds them, sealed as
/// the app keeps them, as it delivers it (BackupParcel.kt). Leaving the
/// app writes as much as the records are, however many photos there are.
///
/// The folder is this phone's own: it stays out of Android's cloud backup
/// and the move to a new phone (res/xml).
final class Outbox {
  Outbox(
    this.directory,
    this._preferences, {
    required this._write,
    required this._revision,
    required this._ledger,
    required this._readable,
    this._schedule,
    this._facts,
    this._head,
    DateTime Function()? clock,
  }) : assert(_readable.isNotEmpty, 'no version handed over'),
       _clock = clock ?? AppClock.now;

  /// How the backup written tells the revision it holds: handed over as
  /// that, a change kept while it was written is never taken for a copy
  /// that does not read back. None: the revision asked
  /// before it was written.
  final BackupFacts? _facts;

  /// How the backup written tells the key epoch it is sealed with, handed
  /// over for the job to mark it on Drive as the app does. None: not
  /// told, and it goes up unmarked.
  final BackupHead? _head;

  /// The ledger's directory.
  final Directory directory;
  final BackupSettings _preferences;

  /// Writes an encrypted backup into each folder asked, the receipt
  /// photos named in it where asked, from one read of the book.
  final WriteBackups _write;
  final int Function() _revision;
  final String _ledger;

  /// The header versions of a backup the app reads, lowest first
  /// (`BackupHeader.readable`): handed to the job with each backup.
  final List<int> _readable;

  /// Starts the background job, or stops it with `on: false`.
  final Future<void> Function({required bool on})? _schedule;
  final DateTime Function() _clock;

  static Directory folderOf(Directory directory) =>
      Directory('${directory.path}/${AppFiles.outbox}');

  /// The highest revision a backup of the ledger in [directory] is known
  /// to have been delivered or to wait at: the folder's and Drive's as
  /// [preferences] note them, what the job noted in `delivered.json`
  /// that the app has not read back yet, and the backup waiting in
  /// `ready.json`; 0 when none says. Read without the ledger's keys, of
  /// any ledger: a restore goes on from above it, so no delivery passes
  /// for the book restored.
  static int deliveredRevision(
    Directory directory,
    BackupSettings preferences,
  ) {
    final folder = folderOf(directory);
    int? revisionIn(Object? json) => switch (json) {
      {'revision': final int revision} => revision,
      _ => null,
    };
    final delivered = _read(File('${folder.path}/${AppFiles.outboxDelivered}'));
    return [
      preferences.phoneRevision,
      preferences.driveRevision,
      revisionIn(delivered?['phone']),
      revisionIn(delivered?['drive']),
      revisionIn(_read(File('${folder.path}/${AppFiles.outboxReady}'))),
    ].nonNulls.fold(0, max);
  }

  Directory get _folder => folderOf(directory);
  File get _ready => File('${_folder.path}/${AppFiles.outboxReady}');
  File get _delivered => File('${_folder.path}/${AppFiles.outboxDelivered}');

  /// Somewhere to deliver to: a folder on the phone, or Google Drive.
  bool get wanted =>
      _preferences.phoneFolder != null || _preferences.driveLinked;

  /// The [prepare] under way or waiting its turn: asked for again
  /// meanwhile, it is the answer, so two never write at once.
  Future<bool>? _preparing;

  /// [prepare] and [empty] take turns: [empty] never takes away a backup
  /// [prepare] has just named in `ready.json`.
  final _inTurn = TakeTurns();

  /// Writes the backup for the job to deliver when a place to deliver to
  /// does not hold this revision yet, and the one waiting is of another or
  /// has no file for that place ([_holds]); starts or stops the job. Once
  /// every place holds it, none is left waiting. True when one was written.
  /// Asked for while one is under way, it answers with that one. [write]
  /// writes them in place of the one it was made with: leaving the app,
  /// the copy for Android's own backup is written with them, from the
  /// same read of the book.
  Future<bool> prepare({WriteBackups? write}) =>
      _preparing ??= _inTurn(() => _prepare(write ?? _write))
          .whenComplete(() => _preparing = null);

  Future<bool> _prepare(WriteBackups write) async {
    final on = wanted;
    await _schedule?.call(on: on);
    if (!on) return false;
    final revision = _revision();
    // The phone's folder always takes the photos; Drive only when asked,
    // and then it gets its own copy without them.
    final phone = _preferences.phoneFolder != null;
    final drive = _preferences.driveLinked;
    final photos = _preferences.drivePhotos;
    // What the places without this revision take: a copy with the photos,
    // one without, or both.
    final lacking = {
      if (phone && _preferences.phoneRevision != revision) true,
      if (drive && _preferences.driveRevision != revision) photos,
    };
    if (lacking.isEmpty) {
      // An older one still waiting would be sent after the newer.
      await _empty(null);
      return false;
    }
    final ready = _read(_ready);
    if (ready != null &&
        ready['v'] == _version &&
        ready['ledger'] == _ledger &&
        ready['revision'] == revision &&
        lacking.every((photos) => _holds(ready, withPhotos: photos))) {
      return false;
    }
    // Both from one read of the book.
    final written = await write([
      (folder: _folder, withPhotos: phone || photos),
      if (phone && drive && !photos) (folder: _folder, withPhotos: false),
    ]);
    final (:file, photos: photoFiles) = written.first;
    final driveFile = written.length > 1 ? written[1].file : null;
    final at = _clock();
    final mark = await markOfFile(_facts, file, step: ErrorSteps.outboxFile);
    final epoch = await epochOfFile(_head, file, step: ErrorSteps.outboxFile);
    await _save(_ready, {
      'v': _version,
      'file': file.uri.pathSegments.last,
      'photos': phone || photos,
      'photoFiles': [
        for (final (:name, :length) in photoFiles) [name, length],
      ],
      'driveFile': ?driveFile?.uri.pathSegments.last,
      'drivePhotos': photos,
      'revision': mark?.revision ?? revision,
      // The history of the book it holds: the job marks it so on
      // Drive, and tells the backups there apart by it.
      'lineage': ?mark?.lineage,
      // The key it is sealed with, marked so too: after a reset of the
      // keys those of the old ones are told apart by it.
      'epoch': ?epoch,
      'ledger': _ledger,
      'mark': BackupRules.markOf(_ledger),
      'at': at.toUtc().millisecondsSinceEpoch,
      // The job keeps no rule of its own; the file is named by the
      // phone's clock, as the app's own backups there are.
      'plan': BackupRules.handover(
        BackupRules.markOf(_ledger),
        at,
        readable: _readable,
      ),
    });
    // The one waiting before is replaced: only the newest is delivered.
    for (final old in _folder.listSync()) {
      if (old is File &&
          old.path.endsWith(BackupRules.suffix) &&
          old.path != file.path &&
          old.path != driveFile?.path) {
        await old.delete();
      }
    }
    return true;
  }

  /// Whether the backup waiting has a file for a place that takes it
  /// [withPhotos] or without: named in [ready] as one that holds them or
  /// not, and still there. The job reads it the same (`BackupPlan.Waiting`).
  bool _holds(Map<String, Object?> ready, {required bool withPhotos}) {
    final own = withPhotos ? null : ready['driveFile'];
    final name = own ?? (ready['photos'] == withPhotos ? ready['file'] : null);
    return name is String && File('${_folder.path}/$name').existsSync();
  }

  /// What `ready.json` is: from 2 on, it carries the plan the job follows
  /// ([BackupRules.handover]); from 3 on, the days, weeks and months kept
  /// in place of a count; from 4 on, the lineage of the backup waiting;
  /// from 5 on, the header versions the app reads; from 6 on, whether its file holds the photos; from 7 on,
  /// the photos its file names, for the job to add (before, the file held
  /// them); from 8 on, how many backups stay in all in place of the days,
  /// weeks and months, and the key epoch of the backup waiting. One of an older version is written again; the job
  /// delivers one still there, and lets nothing go for it.
  static const _version = 8;

  /// Takes away the backup waiting for the job, and what says it is
  /// ready: after a reset of the keys it is sealed with the old ones. The
  /// next [prepare] writes one with the new keys when one is wanted. One
  /// whose files [current] finds sealed with the keys of now stays, with
  /// them: written since the reset, while its code was not yet seen.
  /// In turn with [prepare].
  Future<void> empty({Future<bool> Function(File file)? current}) =>
      _inTurn(() => _empty(current));

  Future<void> _empty(Future<bool> Function(File file)? current) async {
    final folder = _folder;
    if (!folder.existsSync()) return;
    final ready = _read(_ready);
    final named = {
      for (final key in const ['file', 'driveFile'])
        if (ready?[key] case final String name) '${folder.path}/$name',
    };
    var keep = current != null && named.isNotEmpty;
    for (final path in named) {
      keep = keep && File(path).existsSync() && await current!(File(path));
    }
    if (!keep && _ready.existsSync()) await _ready.delete();
    for (final old in folder.listSync()) {
      if (old is File &&
          old.path.endsWith(BackupRules.suffix) &&
          !(keep && named.contains(old.path))) {
        await old.delete();
      }
    }
  }

  /// Notes in [BackupSettings] what the job delivered while the app was
  /// closed, so the settings show it and the app does not send the same
  /// backup again. Returns what went wrong there since last asked, to be
  /// logged.
  List<DeliveryFailed> collect() {
    final delivered = _read(_delivered);
    if (delivered == null) return const [];
    final phone = _delivery(delivered['phone']);
    final folder = _preferences.phoneFolder;
    // The job notes the folder by its id; an earlier version wrote the folder
    // itself, read still so a delivery noted then is not sent again.
    if (phone != null &&
        folder != null &&
        (phone.folder == _preferences.phoneFolderId || phone.uri == folder) &&
        _newer(phone.at, _preferences.phoneBackedUp)) {
      _preferences.phoneBackup(phone.at, phone.revision);
    }
    final drive = _delivery(delivered['drive']);
    if (drive != null &&
        _preferences.driveLinked &&
        _sinceLinked(drive.at) &&
        _newer(drive.at, _preferences.driveBackedUp)) {
      _preferences.driveBackup(drive.at, drive.revision);
    }
    final problems = <DeliveryFailed>[];
    final failed = delivered['problems'];
    if (failed is Map<String, Object?>) {
      for (final MapEntry(:key, :value) in failed.entries) {
        if (value is! Map<String, Object?>) continue;
        final at = value['at'];
        final message = value['message'];
        final place = DeliveryPlace.named(key);
        if (at is! int || message is! String || place == null) continue;
        if (at <= (_seen[key] ?? 0) || _putRight(place, at)) continue;
        _seen[key] = at;
        // Exception to error data: DeliveryFailed keeps a code of the
        // job's kind alone (`_code`), else `Unknown`.
        problems.add(DeliveryFailed(place, message));
      }
    }
    return problems;
  }

  /// Whether what went wrong at [place] at [at] is put right since: a
  /// backup reached it, or it is no longer a place to deliver to.
  bool _putRight(DeliveryPlace place, int at) => [
    if (place != DeliveryPlace.drive && _preferences.phoneFolder != null)
      _preferences.phoneBackedUp,
    if (place != DeliveryPlace.phone && _preferences.driveLinked)
      _preferences.driveBackedUp,
  ].every((last) => last != null && last.millisecondsSinceEpoch >= at);

  /// Whether a delivery to Drive noted at [at] went to the account linked
  /// now, not one linked before. One linked after now was noted by a clock
  /// set wrong, and holds nothing back (`BackupPlan.sinceLinked`).
  bool _sinceLinked(DateTime at) {
    final since = _preferences.driveSince;
    return since == null || since.isAfter(_clock()) || !at.isBefore(since);
  }

  /// The newest problem of each place already reported, this run.
  final _seen = <String, int>{};

  ({DateTime at, int revision, String uri, String? folder})? _delivery(
    Object? json,
  ) {
    if (json is! Map<String, Object?>) return null;
    final at = json['at'];
    final revision = json['revision'];
    if (at is! int || revision is! int || json['ledger'] != _ledger) {
      return null;
    }
    return (
      at: DateTime.fromMillisecondsSinceEpoch(at, isUtc: true),
      revision: revision,
      uri: JsonFields(json).text('uri') ?? '',
      folder: JsonFields(json).text('folder'),
    );
  }

  /// Whether a delivery noted at [at] is newer than the one noted
  /// [than]. One noted after now was noted by a clock set wrong:
  /// taken, it would hold the next backups until that time, so the
  /// app's own note stands and the next backup puts it right.
  bool _newer(DateTime at, DateTime? than) =>
      !at.isAfter(_clock()) && (than == null || at.isAfter(than));

  static Map<String, Object?>? _read(File file) {
    if (!file.existsSync()) return null;
    try {
      final json = jsonDecode(file.readAsStringSync());
      return json is Map<String, Object?> ? json : null;
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.outboxFile, error, stack);
      return null;
    }
  }

  /// Written beside, then renamed over: the job never reads half a file.
  static Future<void> _save(File file, Map<String, Object?> json) async {
    await file.parent.create(recursive: true);
    await replaceFile(file, utf8.encode(jsonEncode(json)));
  }

  /// The files the app and the job write here, whose copies a stop part
  /// way leaves beside them: the job's upload under way among them.
  static const replaced = {
    AppFiles.outboxReady,
    AppFiles.outboxDelivered,
    AppFiles.outboxUpload,
  };
}

/// Writes an encrypted backup into each of the places asked, from one
/// read of the book: what was left, in the same order.
typedef WriteBackups = Future<List<BackupLeft>> Function(
  List<BackupPlace> places,
);

/// Where the background job delivers a backup, by the name it notes it
/// under in `delivered.json`.
enum DeliveryPlace {
  phone('手機資料夾'),
  drive('雲端硬碟'),

  /// No one place: the run itself failed, as where what it delivered
  /// could not be noted.
  run(ErrorSteps.wholeRun);

  const DeliveryPlace(this.label);

  /// What the error log calls it.
  final String label;

  /// The place the job notes as [name]; null for one it does not have.
  static DeliveryPlace? named(String name) =>
      values.where((p) => p.name == name).firstOrNull;
}

/// The background job could not deliver to [place]: [code] is what it
/// handed over (BackupPlan.problemOf), a code in plain ASCII such as
/// `FolderDenied`, `Refused HTTP 403` or a failure's type, never words; a
/// code of anything else is kept as `Unknown`.
final class DeliveryFailed implements AppFault {
  DeliveryFailed(this.place, String code)
    : code = _code.hasMatch(code) ? code : unknown;

  /// What a code not of the job's kind is kept as.
  static const unknown = 'Unknown';

  // A type's name or the job's own words: letters first, then letters,
  // digits and spaces.
  static final _code = RegExp(r'^[A-Za-z][A-Za-z0-9 ]{0,59}$');

  final DeliveryPlace place;
  final String code;

  /// What the error log keeps it under: the step and the place.
  String get step => '${ErrorSteps.backgroundBackup} ${place.label}';

  @override
  // Exception to error data: the code is held to [_code], a type's name
  // or the job's own words.
  String toString() => 'DeliveryFailed(${place.name} $code)';
}
