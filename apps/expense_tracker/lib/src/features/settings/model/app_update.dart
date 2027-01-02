import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../../core/messages/legal_messages.dart';
import '../../../core/messages/update_messages.dart';
import '../../../core/platform/bounded_https.dart';
import '../../../core/platform/distribution.dart';
import 'update_opening.dart';
import 'update_settings.dart';
import '../../../core/platform/update_status.dart';
import '../../../core/diagnostics/error_log.dart';
import '../../../core/time/app_clock.dart';
import '../../../core/formatting/json_fields.dart';
import '../../../core/platform/app_files.dart';
import '../../../core/diagnostics/app_fault.dart';

/// This build's number, set by the APK build (android.yml); 0 in a build
/// made by hand and in the preview, which never look for updates.
const currentBuild = int.fromEnvironment('APP_BUILD');

/// The newest published build, as `update.json` beside the APK on the
/// newest version's release, `v<version>`, says it (android.yml).
final class UpdateInfo {
  const UpdateInfo({
    required this.build,
    required this.version,
    required this.commit,
    required this.sha256,
    required this.size,
    this.notes = const [],
  });

  final int build;
  final String version;
  final String commit;

  /// The APK's SHA-256, checked before it is installed.
  final String sha256;

  /// The APK's size in bytes.
  final int size;

  /// What this version changes, a few short lines (whats_new.txt).
  final List<String> notes;

  /// 0.9.6: every published build has a version.
  String get name => version;

  /// Reads `update.json`; null for anything else.
  static UpdateInfo? parse(String text) {
    try {
      final json = jsonDecode(text);
      if (json is! Map<String, Object?>) return null;
      final build = json['build'];
      final sha256 = json['sha256'];
      final size = json['size'];
      final version = JsonFields(json).text('version') ?? '';
      // The APK is found by the version: a build without one has no
      // release to download from.
      if (build is! int ||
          !RegExp(r'^[0-9]+\.[0-9]+\.[0-9]+$').hasMatch(version) ||
          size is! int ||
          sha256 is! String ||
          !RegExp(r'^[0-9a-f]{64}$').hasMatch(sha256)) {
        return null;
      }
      return UpdateInfo(
        build: build,
        version: version,
        commit: JsonFields(json).text('commit') ?? '',
        sha256: sha256,
        size: size,
        notes: [
          if (json['notes'] case final List<Object?> lines)
            for (final line in lines)
              if (line is String && line.trim().isNotEmpty) line.trim(),
        ],
      );
    } on FormatException {
      // A feed that cannot be read says nothing new.
      return null;
    }
  }

  /// 「第 186 版（2.0.0 · 8af812b）」.
  String get label => UpdateMessages.build(build, version, commit);
}

/// What became of handing the APK to Android's installer.
enum UpdateInstall {
  /// Android asks the person, then installs it with nothing on the screen
  /// to say so ([AppUpdate.installing]).
  started,

  /// Android's installer is open with the file itself, and shows how it
  /// gets on; how it ends is not heard.
  opened,

  /// The app may not install apps yet: Android's setting for it was
  /// opened, to allow it and try again.
  needsPermission,

  /// The download does not match its SHA-256, is larger than allowed or
  /// cannot be read as an APK, and was deleted.
  damaged,

  /// The file is an APK, but not a newer version of this app signed with
  /// the same key (its package name, version code or signing certificate
  /// differ), and was deleted: it is not installed.
  rejected,
}

/// How an update handed to Android ended with nothing installed
/// (`installEnd` in InstallSession.kt). One installed is never heard of:
/// it takes the running app's place.
enum InstallEnd {
  /// The person said no in Android's installer.
  cancelled(null),
  unverified(UpdateFailure.unverified),
  unchecked(UpdateFailure.unchecked),
  blocked(UpdateFailure.blocked),
  noSpace(UpdateFailure.noSpace),
  failed(UpdateFailure.notInstalled);

  const InstallEnd(this.failure);

  /// Why, to be said; null when there is nothing to say.
  final UpdateFailure? failure;
}

/// The most an update may weigh, in bytes: the APK is about 28 MB, so
/// 150 MiB stops a download that fills the phone. Checked before it is
/// downloaded (against `update.json`'s size), while it arrives, and again
/// by Android's side before it is installed (UpdateGate.kt, which is told
/// this number with the file).
const maxApkBytes = 150 * 1024 * 1024;

/// The most `update.json` may weigh, in bytes: it is a few hundred bytes,
/// and it is read at every opening, so a huge answer must not fill the
/// phone's memory.
const maxUpdateInfoBytes = 64 * 1024;

/// The internet and Android's installer; `AndroidUpdatePort` with the app's
/// channel on the phone, a fake in tests.
abstract interface class UpdatePort {
  Future<String> fetch(Uri url);

  /// Saves [url] into [into], saying how much has arrived. When [cancel]
  /// is asked, the transfer stops at once, even while nothing arrives
  /// (the connection is closed), and what had arrived is deleted; it
  /// returns or throws only once it has stopped.
  Future<void> download(
    Uri url,
    File into,
    void Function(int received) progress, {
    required DownloadCancel cancel,
  });

  /// Checks [apk] (its size, [sha256], its package name, version code and
  /// signing certificate against the running app's) and opens Android's
  /// installer with it.
  Future<UpdateInstall> install(File apk, String sha256);

  /// Completes once the install last [UpdateInstall.started] ended with
  /// nothing installed; null when another began meanwhile. It may never
  /// complete: installed, the app is gone.
  Future<InstallEnd?> installEnd();

  /// What comes once an install has taken the running app's place, with
  /// 更新後自動打開 as it was chosen ([opens], null when never).
  Future<AfterInstall> afterInstall({required bool? opens});

  /// Whether the app may come to the screen by itself.
  Future<OverlayAccess> overlayAccess();

  /// Opens the system's page to allow that, or take it back; false when
  /// this phone has none.
  Future<bool> askOverlayAccess();
}

/// Asks a download under way to stop ([UpdatePort.download]).
final class DownloadCancel {
  final _asked = Completer<void>();

  /// Whether stopping was asked.
  bool get asked => _asked.isCompleted;

  /// Completes when stopping is asked.
  Future<void> get whenAsked => _asked.future;

  void ask() {
    if (!asked) _asked.complete();
  }
}

/// Newer versions of the app, from the release the APKs are published on:
/// looked for by hand in 設定 › 關於, and by itself when allowed each time
/// the app is opened or come back to, not again within [recheckAfter]
/// ([checkIfDue]); downloaded, checked against their SHA-256 and handed to
/// Android's installer, where the person confirms. Nothing of the ledger
/// is sent: only the two files are fetched from GitHub.
final class AppUpdate extends ChangeNotifier {
  AppUpdate(
    this._port,
    this._preferences, {
    required this._cache,
    this._build = currentBuild,
    DateTime Function()? clock,
    this.installWait = const Duration(minutes: 1),
  }) : _clock = clock ?? AppClock.now;

  final UpdatePort _port;
  final UpdateSettings _preferences;

  /// 更新後自動打開.
  late final opening = UpdateOpening(_port, _preferences);
  final Directory _cache;
  final int _build;
  final DateTime Function() _clock;

  /// The repository's releases: where its source is, named once
  /// (`LicenseWords.repository`); UpdateWorker.kt keeps [infoUrl] for
  /// the background check, held to it by kotlin_literals_test.
  static const _releases = '${LicenseWords.repository}/releases';

  /// `update.json` on the release GitHub marks the latest: each version
  /// has a release of its own, `v<version>`.
  static final infoUrl = Uri.parse('$_releases/latest/download/update.json');

  /// The APK of [version], on that version's release.
  static Uri apkUrl(String version) =>
      Uri.parse('$_releases/download/v$version/ExpenseTracker-$version.apk');

  /// Whether this build can be updated: one built by hand cannot, nor
  /// can the play build (distribution.dart).
  bool get possible => canSelfUpdate && _build > 0;

  /// The newer build found; null when none was, or not yet looked.
  UpdateInfo? get newer => _newer;
  UpdateInfo? _newer;

  /// Looked and found this build the newest.
  bool get upToDate => _upToDate;
  var _upToDate = false;

  /// Looking for a newer build now.
  var _checking = false;

  /// The share downloaded, 0 to 1, while downloading; null otherwise.
  double? get progress => _progress;
  double? _progress;

  /// Whether [newer] is on the phone, whole, with only the install left,
  /// as when the person said no in Android's installer or has yet to let
  /// the app install. Not for a file that was refused, and so deleted.
  bool get downloaded => _downloaded != null && _downloaded == _newer?.build;
  int? _downloaded;

  /// Why the last look or download did not work; null when it did.
  UpdateFailure? get failure => _failure;
  UpdateFailure? _failure;

  /// [failure] in words; null when nothing went wrong.
  String? get problem => switch (_failure) {
    final failure? => UpdateMessages.failure(failure),
    null => null,
  };

  /// Whether the file is complete and with Android: read once more, asked
  /// of the person, installed. Android shows nothing between the person's
  /// yes and the app's end, a few seconds the panel has to speak for. Not
  /// past [installWait], for one whose end is never heard, as when the
  /// person leaves Android's question for the home screen.
  bool get installing => _handing || (_installWait?.isActive ?? false);
  var _handing = false;
  Timer? _installWait;

  /// What comes once the install under way is done, for the panel to say
  /// while it waits: asked as the file is handed over.
  AfterInstall get afterInstall => _after;
  var _after = AfterInstall.closes;

  /// How long [installing] holds without a word from Android.
  final Duration installWait;

  bool get busy => _checking || _progress != null || installing;

  /// How this build stands against the newest, for 關於 to say: always
  /// one answer, whatever was or was not found.
  UpdateStatus get status {
    if (!canSelfUpdate) return const UpdateNotOffered();
    if (_build <= 0) return const UpdateHandBuilt();
    if (_progress case final share?) return UpdateDownloading(share);
    if (installing) return const UpdateInstalling();
    if (_checking) return const UpdateChecking();
    if (_newer case final newer?) return UpdateAvailable(newer.version);
    if (_failure case final failure?) return UpdateFailed(failure);
    if (_upToDate) return const UpdateCurrent();
    return const UpdateNotLooked();
  }

  /// Looks for a newer build. Returns it, or null when there is none or
  /// it could not tell ([failure] says why). Whatever happens, [status]
  /// has the answer afterwards.
  Future<UpdateInfo?> check() async {
    if (!possible || busy) return null;
    _checking = true;
    _failure = null;
    notifyListeners();
    try {
      final info = UpdateInfo.parse(await _port.fetch(infoUrl));
      _preferences.updateChecked(_clock());
      _lookedThisRun = true;
      if (info == null) {
        ErrorLog.instance.record(
          UpdateMessages.checkStep,
          const _UnreadableFeed(),
        );
        _failure = UpdateFailure.unreadableFeed;
        return null;
      }
      _newer = info.build > _build ? info : null;
      _upToDate = _newer == null;
      return _newer;
    } on Object catch (error, stack) {
      ErrorLog.instance.record(UpdateMessages.checkStep, error, stack);
      _failure = switch (error) {
        HttpException() => UpdateFailure.refused,
        IOException() || TimeoutException() => UpdateFailure.offline,
        _ => UpdateFailure.checkUnforeseen,
      };
      return null;
    } finally {
      _checking = false;
      notifyListeners();
    }
  }

  /// Looks by itself each time the app is opened or come back to (not
  /// again within [recheckAfter]), when allowed. One small file from
  /// GitHub.
  Future<UpdateInfo?> checkIfDue() async {
    if (!possible || !_preferences.updateChecks) return null;
    return checkIfOlder(recheckAfter);
  }

  /// How long a look is taken as the one there is now: not looked again
  /// within it, on coming back to the app or on opening 關於.
  static const recheckAfter = Duration(minutes: 10);

  /// Looks unless it did within [age], as on opening 設定 › 關於, where the
  /// version shown should be the one there is now.
  Future<UpdateInfo?> checkIfOlder(Duration age) async {
    final last = _preferences.updateCheckedAt;
    // Only a look made this run counts: the answer of one before a restart
    // is not kept, and a newer version would go unsaid until [age] passed.
    if (_lookedThisRun && last != null && _clock().difference(last) < age) {
      return _newer;
    }
    return check();
  }

  var _lookedThisRun = false;

  /// Whether [info] may be offered on its own, on opening the app: not
  /// while put off with 晚一點再說, nor when 略過這一版 passed it over.
  bool mayOffer(UpdateInfo info) {
    final until = _preferences.updateLaterUntil;
    if (until != null && _clock().isBefore(until)) return false;
    return _preferences.updateSkipped != info.build;
  }

  /// 晚一點再說: not offered again on its own until tomorrow.
  void later() {
    final now = _clock().toLocal();
    _preferences.updateLater(until: DateTime(now.year, now.month, now.day + 1));
  }

  /// 略過這一版: offered again on its own only when a newer build comes.
  void skip(UpdateInfo info) => _preferences.updateLater(skip: info.build);

  /// Stops the download under way ([cancelDownload]); null when none is,
  /// and once the file has arrived and is being handed to the installer.
  DownloadCancel? _cancel;

  /// Completes when the [install] under way has ended.
  Completer<void>? _ended;

  /// Whether the download under way can still be stopped: 取消下載 shows
  /// only then, not once it is asked nor once the file is complete.
  bool get canCancel => !(_cancel?.asked ?? true);

  /// Stops the download under way: the transfer is told to stop,
  /// and this completes once it has, what had arrived deleted, [install]
  /// returned null with no [failure] and [busy] false. Only then can the
  /// download be started again, so two never write one file.
  /// Once the file is complete and handed to the installer, it is too
  /// late: nothing is stopped.
  Future<void> cancelDownload() async {
    final cancel = _cancel;
    if (cancel == null || cancel.asked) return _ended?.future;
    cancel.ask();
    notifyListeners();
    await _ended?.future;
  }

  /// Hands [apk], complete, to Android: too late to stop, 取消下載 goes.
  Future<UpdateInstall> _hand(File apk, UpdateInfo info) async {
    _cancel = null;
    _progress = null;
    _handing = true;
    _downloaded = info.build;
    notifyListeners();
    try {
      _after = await _port.afterInstall(opens: _preferences.updateOpens);
    } on Object catch (error, stack) {
      // Only what the panel says of it: the update goes on.
      ErrorLog.instance.record(UpdateMessages.installStep, error, stack);
      _after = AfterInstall.closes;
    }
    notifyListeners();
    final outcome = await _port.install(apk, info.sha256);
    switch (outcome) {
      case UpdateInstall.started:
        unawaited(_hearEnd());
      case UpdateInstall.damaged:
        _downloaded = null;
        _failure = UpdateFailure.damaged;
      case UpdateInstall.rejected:
        _downloaded = null;
        _failure = UpdateFailure.notThisApp;
      case UpdateInstall.opened || UpdateInstall.needsPermission:
        break;
    }
    return outcome;
  }

  /// Waits for how the install handed to Android ended, and says why when
  /// Android did not install it: [failure], as of any other step.
  Future<void> _hearEnd() async {
    final wait = _installWait = Timer(installWait, notifyListeners);
    try {
      if ((await _port.installEnd())?.failure case final failure?) {
        ErrorLog.instance.record(
          UpdateMessages.installStep,
          _NotInstalled(failure),
        );
        _failure = failure;
      }
    } on Object catch (error, stack) {
      ErrorLog.instance.record(UpdateMessages.installStep, error, stack);
    }
    // Its own alone: an install begun meanwhile has another.
    wait.cancel();
    notifyListeners();
  }

  @override
  void dispose() {
    _installWait?.cancel();
    opening.dispose();
    super.dispose();
  }

  /// Downloads the newer build, unless it is [downloaded], checks it and
  /// hands it to Android's installer. Null when there was nothing to
  /// install, it was cancelled ([cancelDownload]) or it failed ([failure]
  /// says why).
  Future<UpdateInstall?> install() async {
    final info = _newer;
    if (info == null || busy) return null;
    _failure = null;
    if (info.size > maxApkBytes) {
      // Not even started: nothing this large is an update of this app.
      _failure = UpdateFailure.absurdSize;
      notifyListeners();
      return null;
    }
    final folder = Directory('${_cache.path}/${AppFiles.updates}');
    final apk = File('${folder.path}/ExpenseTracker-${info.build}.apk');
    final ended = _ended = Completer<void>();
    final cancel = _cancel = DownloadCancel();
    try {
      if (!apk.existsSync() || apk.lengthSync() != info.size) {
        _downloaded = null;
        _progress = 0;
        notifyListeners();
        await folder.create(recursive: true);
        // Waited for to its end, cancelled or not: a new download starts
        // only once this one has stopped writing.
        await _port.download(apkUrl(info.version), apk, (received) {
          if (cancel.asked) throw const _DownloadCancelled();
          // More than update.json says it weighs: stopped, not saved.
          if (received > info.size) throw const _OversizedDownload();
          _progress = info.size == 0
              ? 0
              : (received / info.size).clamp(0, 1).toDouble();
          notifyListeners();
        }, cancel: cancel);
      }
      if (cancel.asked) {
        // The person stopped it: nothing went wrong, nothing to say.
        if (apk.existsSync()) await apk.delete();
        return null;
      }
      return await _hand(apk, info);
    } on Object catch (error, stack) {
      _downloaded = null;
      if (apk.existsSync()) await apk.delete();
      // Stopped as asked: whatever the transfer ended with is the stop's,
      // and nothing went wrong.
      if (cancel.asked) return null;
      if (error is _OversizedDownload) {
        ErrorLog.instance.record(
          UpdateMessages.downloadStep,
          UpdateMessages.grewPastSize,
          stack,
        );
        _failure = UpdateFailure.grewPastSize;
        return null;
      }
      ErrorLog.instance.record(UpdateMessages.downloadStep, error, stack);
      // A cap or a redirect refused is not the network: said before the
      // IOException they are.
      _failure = switch (error) {
        AnswerTooLarge() => UpdateFailure.grewPastSize,
        RedirectRefused() => UpdateFailure.refused,
        IOException() || TimeoutException() => UpdateFailure.downloadCut,
        _ => UpdateFailure.installUnforeseen,
      };
      return null;
    } finally {
      _cancel = null;
      _progress = null;
      _handing = false;
      notifyListeners();
      ended.complete();
    }
  }
}

/// An `update.json` that does not say a build and its version.
final class _UnreadableFeed implements AppFault {
  const _UnreadableFeed();

  @override
  String toString() => 'update.json is not an update feed';
}

/// An update Android did not install.
final class _NotInstalled implements AppFault {
  const _NotInstalled(this._why);

  final UpdateFailure _why;

  @override
  String toString() => 'not installed: ${_why.name}';
}

/// A download the person stopped ([AppUpdate.cancelDownload]).
final class _DownloadCancelled implements Exception {
  const _DownloadCancelled();
}

/// A download that went past the size `update.json` gave for it.
final class _OversizedDownload implements Exception {
  const _OversizedDownload();
}
