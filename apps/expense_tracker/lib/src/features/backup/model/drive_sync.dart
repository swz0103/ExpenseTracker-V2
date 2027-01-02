import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../../core/diagnostics/error_log.dart';
import '../../../core/diagnostics/error_steps.dart';
import '../../../core/messages/backup_messages.dart';
import 'backup_settings.dart';
import 'backup_standing.dart';
import 'drive_backup.dart';
import 'phone_backup.dart' show BackupFacts, markOfFile;
import '../../../core/time/app_clock.dart';
import 'backup_rules.dart';

/// Backups on the person's Google Drive: linked once with Google's
/// sign-in, then sent by hand from the settings and daily by themselves
/// when the ledger changed. Each carries the ledger, and the receipt
/// photos only when asked ([photos]); the newest five are kept
/// (`BackupKeeping`).
final class DriveSync extends ChangeNotifier {
  DriveSync(
    this._drive,
    this._preferences, {
    required this._withBackup,
    required this._revision,
    required this._ledger,
    this._epoch,
    this._unmetered,
    this._facts,
    this._leaveShared,
    DateTime Function()? clock,
  }) : _clock = clock ?? AppClock.now;

  final DriveBackup _drive;
  final BackupSettings _preferences;
  final Future<void> Function(
    Future<void> Function(File file) use, {
    bool withPhotos,
  })
  _withBackup;
  final int Function() _revision;

  /// The ledger's own id, marking its backups on Drive apart from those of
  /// another ledger kept in the same folder.
  final String _ledger;

  /// The backup key epoch the backups are sealed with now, marking each
  /// on Drive so those of keys since replaced can be found.
  final int Function()? _epoch;

  /// How a backup tells the lineage and revision of the book it holds,
  /// marked on Drive with both so the newest are kept there. None
  /// (as in tests of other things): marked with none.
  final BackupFacts? _facts;

  /// Whether the phone is on Wi-Fi: a backup with the photos carries
  /// every one, so it waits for one rather than spend mobile data.
  final Future<bool> Function()? _unmetered;

  /// Whether the leave Google gave the app is used for something else too,
  /// reading the person's Gmail: it is taken back only whole.
  final bool Function()? _leaveShared;
  final DateTime Function() _clock;

  bool get linked => _preferences.driveLinked;

  /// The Google account the backups go to; null until Drive has said.
  String? get account => _preferences.driveAccount;
  DateTime? get backedUp => _preferences.driveBackedUp;

  /// The backups carry the receipt photos too.
  bool get photos => _preferences.drivePhotos;

  /// Backups with the photos wait for Wi-Fi ([BackupSettings.photosOnWifi]).
  bool get photosOnWifi => _preferences.photosOnWifi;

  /// How the last try of this opening to send one by itself or by hand
  /// went: not made yet, sent or not due, held for Wi-Fi, or failed.
  var _last = _Try.none;
  DriveException? _problem;

  /// Drive as late at [now] ([LateBackup.of]), and why; null while it is
  /// not. Not before this opening's own try: a book opened after days
  /// away is backed up by that.
  LateBackup? lateAt(DateTime now) {
    if (!linked || busy || _last == _Try.none) return null;
    final problem = _problem;
    return LateBackup.of(
      BackupWords.driveShort,
      last: backedUp,
      now: now,
      every: BackupRules.drive,
      changed: _preferences.driveRevision != _revision(),
      failed: _last == _Try.failed || _last == _Try.held,
      why: switch (_last) {
        _Try.held when photos && photosOnWifi => BackupWords.photosWaiting,
        _Try.failed when problem != null => driveNote(problem),
        _Try.failed => BackupWords.lastFailed,
        _ => null,
      },
    );
  }

  void _tried(_Try how, [DriveException? problem]) {
    _last = how;
    _problem = problem;
    // None after a lock closed this one while it was being asked.
    if (hasListeners) notifyListeners();
  }

  /// Lets backups with the photos go up on any network, or only on Wi-Fi.
  void setPhotosOnWifi(bool on) {
    _preferences.update(photosOnWifi: on);
    notifyListeners();
  }

  /// Adds the photos to the backups, sending one with them now, or
  /// leaves them out from the next one. Off Wi-Fi while backups with the
  /// photos keep to it ([photosOnWifi]), none is sent now: the first goes
  /// at the next start on Wi-Fi ([backUpIfDue]), and
  /// [PhotosTurnedOn.waiting] is answered for the person to be told.
  Future<PhotosTurnedOn> setPhotos(bool on) async {
    _preferences.update(drivePhotos: on, drivePhotosWaiting: false);
    notifyListeners();
    if (!on || !linked) return PhotosTurnedOn.later;
    if (!await _onAllowedNetwork()) {
      _preferences.update(drivePhotosWaiting: true);
      notifyListeners();
      return PhotosTurnedOn.waiting;
    }
    await backUpNow();
    return PhotosTurnedOn.sent;
  }

  /// Whether a backup with the photos may go up now: on Wi-Fi, or on any
  /// network when the person allowed it, or when the network cannot be
  /// told (as in tests of other things).
  Future<bool> _onAllowedNetwork() async {
    final unmetered = _unmetered;
    return !_preferences.photosOnWifi || unmetered == null || await unmetered();
  }

  /// A backup is going up. Shared by every [DriveSync] of this run, so a
  /// ledger locked and opened again while one goes up does not send a
  /// second.
  bool get busy => _busy;
  static var _busy = false;

  /// Signs in with Google's screens and sends a first backup. False when
  /// the person did not allow it.
  Future<bool> link() async {
    if (!await _drive.signIn()) return false;
    _preferences.driveLink(_clock());
    await _learnAccount(interactive: true);
    await backUpNow();
    return true;
  }

  /// Stops sending backups; those on Drive stay there.
  Future<void> unlink() async {
    _preferences.driveLink(null);
    await _drive.signOut(keepLeave: _leaveShared?.call() ?? false);
    notifyListeners();
  }

  /// This ledger's backups on Drive, newest first; never shows Google's
  /// screens.
  Future<List<DriveFile>> backups() =>
      _drive.list(interactive: false, ledger: _ledger);

  /// Moves the backup [id] to the Drive trash.
  Future<void> trash(String id) => _drive.trash(id, interactive: false);

  /// Sends a backup now, asking Google's screens when needed.
  Future<void> backUpNow() => _send(interactive: true);

  /// Sends a backup when linked and one is due ([BackupRules.due]: the
  /// last one older than [every] and the ledger changed since, or noted
  /// by a clock set wrong) or [anyway], on Wi-Fi when it carries the
  /// photos; never shows Google's screens. True when one was sent.
  Future<bool> backUpIfDue({
    Duration every = BackupRules.drive,
    bool anyway = false,
  }) async {
    if (!linked || _busy) return false;
    final due =
        (photos && _preferences.drivePhotosWaiting) ||
        BackupRules.due(
          backedUp,
          _clock(),
          every: every,
          changed: _preferences.driveRevision != _revision(),
        );
    if (!due && !anyway) {
      _tried(_Try.done);
      return false;
    }
    if (photos && !await _onAllowedNetwork()) {
      _tried(_Try.held);
      return false;
    }
    await _send(interactive: false);
    return true;
  }

  /// Asks Drive which account it is, so the card can say; best effort, a
  /// failure leaves it unknown until the next backup.
  Future<void> _learnAccount({required bool interactive}) async {
    try {
      final account = await _drive.account(interactive: interactive);
      if (account != null) _preferences.driveAccountIs(account);
    } on Object catch (error, stack) {
      ErrorLog.instance.record(BackupWords.accountLookup, error, stack);
    }
  }

  /// What a backup going up is doing now; null when none is.
  DriveStage? get stage => _busy ? _stage : null;
  static var _stage = DriveStage.packing;

  Future<void> _send({required bool interactive}) async {
    if (_busy) return;
    _busy = true;
    _stage = DriveStage.packing;
    notifyListeners();
    try {
      final revision = _revision();
      await _withBackup((file) async {
        _stage = DriveStage.uploading;
        notifyListeners();
        final mark = await markOfFile(
          _facts,
          file,
          step: ErrorSteps.driveBackup,
        );
        return _drive.upload(
          file,
          ledger: _ledger,
          epoch: _epoch?.call(),
          lineage: mark?.lineage,
          revision: mark?.revision,
          interactive: interactive,
        );
      }, withPhotos: photos);
      _preferences.driveBackup(_clock(), revision);
      if (photos) _preferences.update(drivePhotosWaiting: false);
      // Linked before the account was kept: learnt with the next backup.
      if (account == null) await _learnAccount(interactive: interactive);
      _tried(_Try.done);
    } on Object catch (error) {
      _tried(_Try.failed, error is DriveException ? error : null);
      rethrow;
    } finally {
      // Also when Google never answers: DriveBackup gives up on its
      // sign-in after a while, so a backup is never held for good.
      _busy = false;
      notifyListeners();
    }
  }
}

/// How a try to send a backup went, for [DriveSync.lateAt].
enum _Try { none, done, held, failed }

/// What turning on the photos for Drive did ([DriveSync.setPhotos]).
enum PhotosTurnedOn {
  /// A backup with them went up now.
  sent,

  /// Off Wi-Fi: the first backup with them waits for Wi-Fi.
  waiting,

  /// Turned off, or Drive is not linked: nothing went, nothing waits.
  later,
}

/// The steps of a backup going to Google Drive, as the card says them.
enum DriveStage {
  /// The ledger, and the photos when they go too, sealed into one file.
  packing('打包中…'),

  /// The file going to Drive, after Google's sign-in.
  uploading('上傳中…');

  const DriveStage(this.label);

  final String label;
}
