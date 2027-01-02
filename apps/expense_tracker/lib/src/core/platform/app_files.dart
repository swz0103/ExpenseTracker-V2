/// The names of the app's own files and folders, in its private files
/// directory and its cache: the one place they are written. The app
/// writes and reads them through these, `clearLeftovers` deletes the
/// plain copies by them, and the Android side, which needs some of them
/// before the app runs (the background backup, the widget, the photo and
/// file pickers), has the same names in `AppFiles.kt`; a test holds the
/// two together (test/core/platform/app_files_test.dart), and another
/// keeps these names out of every other Kotlin file
/// (test/rules/kotlin_literals_test.dart).
///
/// A name changed on one side only would leave a file behind, plaintext
/// among them, with nothing failing: hence one table.
abstract final class AppFiles {
  // ---- in the files directory ----

  /// The settings up to 0.22, in one file: the choices, nothing that names
  /// the person. Moved into [settings] once, and never written since
  /// (`StateFolder`).
  static const preferences = 'preferences.json';

  /// The settings up to 0.22 that could name the person (the Google
  /// account, the backup folder, the budgets told of), sealed by the
  /// phone's Keystore. Moved and kept as [preferences] is.
  static const preferencesSealed = 'preferences.sealed';

  /// The settings, a file or two for each feature (`StateFolder`): the
  /// choices plain, what could name the person sealed by the Keystore.
  static const settings = 'settings';

  /// What the background jobs need of the settings, and no more
  /// (`BackgroundPlan.plan`; BackupWorker.kt, UpdateWorker.kt).
  static const background = 'background.json';

  /// What the home-screen widget shows (`HomeWidget`).
  static const widget = 'widget.json';

  /// This install's name for its fingerprint key (`androidDeviceUnlock`).
  /// Dart only: not in [all].
  static const deviceId = 'device-id';

  /// The sealed receipt photos.
  static const receipts = 'receipts';

  /// The encrypted backups the app keeps on the phone, one a week.
  static const backups = 'backups';

  /// Files waiting to be handed to another app (a backup, a CSV).
  static const exports = 'exports';

  /// The ledgers kept before a restore or an upgrade (`LedgerFolder`).
  static const beforeRestore = 'before-restore';

  /// The folders a whole backup is written into through a `.part` first
  /// (`EncryptedBackupManager`): one a stop cut short is left there, and
  /// cleared at the next start ([exports] goes whole).
  static const writtenWhole = [backups, beforeRestore];

  /// What Android's own backup takes: [cloudCopy] and nothing else
  /// (res/xml/backup_rules.xml, data_extraction_rules.xml).
  static const cloud = 'cloud';

  /// How the name of every encrypted backup ends, in [backups],
  /// [beforeRestore] and on Google Drive (`BackupRules.suffix`): a mark
  /// the backups already taken carry. [cloudCopy] ends so too, spelled
  /// whole as the copies already taken carry it.
  static const backupEnd = '.etbk';

  /// When the backup named [name] was taken, on the phone's clock, by the
  /// time in its name (…-20261226-1204….etbk); null for a name without
  /// one. A folder or Google Drive says when the file came there, which
  /// can be days later.
  static DateTime? backupTimeIn(String name) {
    final stamp = RegExp(r'-(\d{8})-(\d{4})\d*').allMatches(name).lastOrNull;
    return stamp == null ? null : DateTime.tryParse('${stamp[1]}T${stamp[2]}');
  }

  /// The encrypted copy of the ledger in [cloud]. A mark, not
  /// `Words.appName`: the copies already taken carry it, so it stays as
  /// it is whatever the app is called.
  static const cloudCopy = '記帳本.etbk';

  /// The backup waiting for the background job (`Outbox`), with
  /// [outboxReady] saying what it is and [outboxDelivered] what the job
  /// did with it; [outboxUpload], the job's upload to Drive under way
  /// (`UploadSession.kt`).
  static const outbox = 'outbox';
  static const outboxReady = 'ready.json';
  static const outboxDelivered = 'delivered.json';
  static const outboxUpload = 'upload.txt';

  // ---- in the cache ----

  /// A chosen backup copied in to be restored (`FilesHandler.kt`).
  static const restoreCopy = 'restore$backupEnd';

  /// The files chosen together, copied in to be read (`FilesHandler.kt`).
  static const chosen = 'chosen';

  /// A newer version handed to the installer.
  static const updates = 'updates';

  /// The camera's own photo before it is sealed (`PhotosHandler.kt`;
  /// res/xml/file_paths.xml shares this folder with the camera).
  static const camera = 'camera';

  /// The photo the camera writes into [camera].
  static const cameraPhoto = 'receipt.jpg';

  /// The photo made smaller, before the app seals it.
  static const receiptReady = 'receipt-ready.jpg';

  /// A photo taken while the phone closed the app, kept for a day.
  static const receiptLeftover = 'receipt-leftover.jpg';

  /// Every name above the Android side needs, by the name `AppFiles.kt`
  /// gives it.
  static const all = <String, String>{
    'PREFERENCES': preferences,
    'PREFERENCES_SEALED': preferencesSealed,
    'SETTINGS': settings,
    'BACKGROUND': background,
    'WIDGET': widget,
    'RECEIPTS': receipts,
    'BACKUPS': backups,
    'EXPORTS': exports,
    'CLOUD': cloud,
    'CLOUD_COPY': cloudCopy,
    'OUTBOX': outbox,
    'OUTBOX_READY': outboxReady,
    'OUTBOX_DELIVERED': outboxDelivered,
    'OUTBOX_UPLOAD': outboxUpload,
    'RESTORE_COPY': restoreCopy,
    'CHOSEN': chosen,
    'UPDATES': updates,
    'CAMERA': camera,
    'CAMERA_PHOTO': cameraPhoto,
    'RECEIPT_READY': receiptReady,
    'RECEIPT_LEFTOVER': receiptLeftover,
  };
}
