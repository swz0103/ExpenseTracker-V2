import 'package:core/foundation_values.dart' show PublicId;

import '../../../core/formatting/json_fields.dart';
import '../../../core/platform/background_plan.dart';
import '../../../core/platform/saved_state.dart';

/// The parts of [BackupSettings] that can be followed on their own.
enum BackupTopic {
  /// The phone's backup folder, its rhythm and its last backup.
  phoneBackup,

  /// Google Drive: linked, with the photos, on Wi-Fi, its last backup and
  /// the account.
  driveBackup,
}

/// What the backups keep of the person's choices, in files of their own
/// (`StateFolder`): Google Drive and the phone's folder, how often, and
/// what reached each last. What could say who the person is (the Google
/// account, the folder and its name) is sealed with the phone's
/// Keystore; the background jobs read neither file, only what
/// [handedDrive] and [handedPhone] say (`BackgroundPlan`).
final class BackupSettings extends SavedState<BackupTopic> {
  /// Kept in memory only, as in the preview and most tests, until kept in
  /// its files (`StateFolder.keep`).
  BackupSettings() : super(BackupTopic.values);

  /// Its keys, as the one settings file of 0.22 had them.
  static const savedAs = StatePart(
    'backup',
    keys: [
      'driveLinked',
      'drivePhotos',
      'photosOnWifi',
      'googleBackup',
      'driveBackedUp',
      'driveRevision',
      'drivePhotosWaiting',
      'phoneDaily',
      'phoneBackedUp',
      'phoneRevision',
    ],
    privateKeys: [
      'driveAccount',
      'phoneFolder',
      'phoneFolderName',
      'phoneFolderId',
    ],
  );

  @override
  StatePart get part => savedAs;

  @override
  void readPlain(JsonFields json) {
    _driveLinked = json.flag('driveLinked') ?? false;
    _drivePhotos = json.flag('drivePhotos') ?? false;
    _photosOnWifi = json.flag('photosOnWifi') ?? true;
    _googleBackup = json.flag('googleBackup') ?? true;
    _driveBackedUp = DateTime.tryParse(json.text('driveBackedUp') ?? '');
    _driveRevision = json.whole('driveRevision');
    _driveSince = DateTime.tryParse(json.text('driveSince') ?? '');
    _drivePhotosWaiting = json.flag('drivePhotosWaiting') ?? false;
    _phoneDaily = json.flag('phoneDaily') ?? false;
    _phoneBackedUp = DateTime.tryParse(json.text('phoneBackedUp') ?? '');
    _phoneRevision = json.whole('phoneRevision');
  }

  @override
  bool readPrivate(JsonFields json) {
    final had = privateFields.keys.any(json.json.containsKey);
    if (json.json.containsKey('driveAccount')) {
      _driveAccount = json.text('driveAccount');
    }
    if (json.json.containsKey('phoneFolder')) {
      _phoneFolder = json.text('phoneFolder');
      _phoneFolderName = json.text('phoneFolderName') ?? '';
      _phoneFolderId = json.text('phoneFolderId');
    }
    return had;
  }

  @override
  bool afterRead() {
    if (_phoneFolder == null || _phoneFolderId != null) return false;
    _phoneFolderId = PublicId.generate().value;
    return true;
  }

  @override
  Map<String, Object?> get plainFields => {
    'driveLinked': _driveLinked,
    'drivePhotos': _drivePhotos,
    'photosOnWifi': _photosOnWifi,
    'googleBackup': _googleBackup,
    'driveBackedUp': _driveBackedUp?.toUtc().toIso8601String(),
    'driveRevision': _driveRevision,
    // Written only when known, and only while it waits: a file of an older
    // version, which had neither, reads the same as before.
    'driveSince': ?_driveSince?.toUtc().toIso8601String(),
    if (_drivePhotosWaiting) 'drivePhotosWaiting': true,
    'phoneDaily': _phoneDaily,
    'phoneBackedUp': _phoneBackedUp?.toUtc().toIso8601String(),
    'phoneRevision': _phoneRevision,
  };

  /// The fields that could say who the person is: never in the plain
  /// file once sealed.
  @override
  Map<String, Object?> get privateFields => {
    'driveAccount': _driveAccount,
    'phoneFolder': _phoneFolder,
    'phoneFolderName': _phoneFolderName,
    'phoneFolderId': _phoneFolderId,
  };

  @override
  bool get noPrivate => _driveAccount == null && _phoneFolder == null;

  @override
  List<Object?> of(BackupTopic topic) => switch (topic) {
    BackupTopic.phoneBackup => [
      _phoneFolder,
      _phoneFolderName,
      _phoneDaily,
      _phoneBackedUp,
      _phoneRevision,
    ],
    BackupTopic.driveBackup => [
      _driveLinked,
      _drivePhotos,
      _photosOnWifi,
      _googleBackup,
      _driveBackedUp,
      _driveRevision,
      _driveSince,
      _drivePhotosWaiting,
      _driveAccount,
    ],
  };

  // ---- the phone's folder ----

  /// The folder on the phone backups are kept in, as the system names it
  /// for the app; null when none was chosen. Sealed.
  String? get phoneFolder => _phoneFolder;
  String? _phoneFolder;

  /// The folder's name as the chooser showed it. Sealed.
  String get phoneFolderName => _phoneFolderName;
  var _phoneFolderName = '';

  /// An id of the chosen folder that says nothing of it, made when it is
  /// chosen: what the background job notes a delivery there by.
  String? get phoneFolderId => _phoneFolderId;
  String? _phoneFolderId;

  /// Backups to the phone's folder daily rather than weekly
  /// (`BackupRules.phoneEvery`), when the ledger changed.
  bool get phoneDaily => _phoneDaily;
  var _phoneDaily = false;

  /// When the last backup reached the phone's folder, and the ledger's
  /// revision in it.
  DateTime? get phoneBackedUp => _phoneBackedUp;
  DateTime? _phoneBackedUp;
  int? get phoneRevision => _phoneRevision;
  int? _phoneRevision;

  /// Keeps backups in the folder [uri] named [name], or stops with null.
  /// What the folder before received is not in another one.
  void phoneFolderSet(String? uri, {String name = ''}) => change(() {
    privateChosen = true;
    if (uri != _phoneFolder) {
      _phoneFolderId = uri == null ? null : PublicId.generate().value;
      _phoneBackedUp = null;
      _phoneRevision = null;
    }
    _phoneFolder = uri;
    _phoneFolderName = uri == null ? '' : name;
  });

  /// Notes a backup of the ledger at [revision] kept in the phone's
  /// folder.
  void phoneBackup(DateTime at, int revision) => change(() {
    _phoneBackedUp = at;
    _phoneRevision = revision;
  });

  // ---- Google Drive ----

  /// Was the switch for Android's own backup of the ledger, gone in
  /// 0.13.0, when the copy it takes became always kept; read and written
  /// still, so an older version given this file back finds it.
  bool get googleBackup => _googleBackup;
  var _googleBackup = true;

  /// Backups go up to Google Drive: by hand, and by themselves once a day
  /// when the ledger changed (`BackupRules.drive`).
  bool get driveLinked => _driveLinked;
  var _driveLinked = false;

  /// The backups on Google Drive carry the receipt photos too, and so wait
  /// for Wi-Fi; without them only the ledger goes, on any network.
  bool get drivePhotos => _drivePhotos;
  var _drivePhotos = false;

  /// Backups that carry the receipt photos go up only on Wi-Fi or another
  /// network that costs nothing per byte; off, on any network. On until
  /// the person turns it off. The background job is handed it
  /// ([handedDrive]).
  bool get photosOnWifi => _photosOnWifi;
  var _photosOnWifi = true;

  /// The photos were added to the backups while off Wi-Fi: the first
  /// backup with them waits for Wi-Fi ([photosOnWifi]), and goes at the
  /// next start on it whether or not one is due by the clock.
  bool get drivePhotosWaiting => _drivePhotosWaiting;
  var _drivePhotosWaiting = false;

  /// When the last backup reached Google Drive.
  DateTime? get driveBackedUp => _driveBackedUp;
  DateTime? _driveBackedUp;

  /// The ledger's revision in that backup.
  int? get driveRevision => _driveRevision;
  int? _driveRevision;

  /// When Drive was linked: what went up before went to the account then.
  /// Null when an older version linked it.
  DateTime? get driveSince => _driveSince;
  DateTime? _driveSince;

  /// The Google account the backups go to, as Drive names it (its
  /// address); null before it is known. Sealed.
  String? get driveAccount => _driveAccount;
  String? _driveAccount;

  /// Links Drive at [at], or unlinks it with null, forgetting the account:
  /// what the one before received is not on another one.
  void driveLink(DateTime? at) => change(() {
    _driveLinked = at != null;
    _driveSince = at;
    _driveBackedUp = null;
    _driveRevision = null;
    if (at == null) {
      privateChosen = true;
      _driveAccount = null;
    }
  });

  /// Notes the Google account Drive is linked to.
  void driveAccountIs(String account) => change(() {
    privateChosen = true;
    _driveAccount = account;
  });

  /// Notes a backup of the ledger at [revision] kept on Google Drive.
  void driveBackup(DateTime at, int revision) => change(() {
    _driveBackedUp = at;
    _driveRevision = revision;
  });

  void update({
    bool? phoneDaily,
    bool? drivePhotos,
    bool? photosOnWifi,
    bool? googleBackup,
    bool? drivePhotosWaiting,
  }) => change(() {
    _drivePhotosWaiting = drivePhotosWaiting ?? _drivePhotosWaiting;
    _phoneDaily = phoneDaily ?? _phoneDaily;
    _drivePhotos = drivePhotos ?? _drivePhotos;
    _photosOnWifi = photosOnWifi ?? _photosOnWifi;
    _googleBackup = googleBackup ?? _googleBackup;
  });

  // ---- for the background jobs ----

  /// What the background backup is handed of Drive: nothing unless
  /// linked.
  DriveHanded? get handedDrive => _driveLinked
      ? (
          photos: _drivePhotos,
          photosOnWifi: _photosOnWifi,
          since: _driveSince,
          at: _driveBackedUp,
          revision: _driveRevision,
        )
      : null;

  /// What it is handed of the phone's folder: nothing unless chosen.
  PhoneHanded? get handedPhone => switch (_phoneFolder) {
    null => null,
    final folder => (
      folder: folder,
      id: _phoneFolderId!,
      daily: _phoneDaily,
      at: _phoneBackedUp,
      revision: _phoneRevision,
    ),
  };
}
