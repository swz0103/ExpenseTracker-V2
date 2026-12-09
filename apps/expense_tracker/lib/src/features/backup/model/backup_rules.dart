import 'package:core/foundation_values.dart' show BusinessDate, twoDigits;

import '../../../core/messages/backup_messages.dart';
import '../../../core/platform/app_files.dart';
import 'backup_keeping.dart';

/// The rules of the automatic backups, decided here once: how many stay,
/// how often one is made, and how the files and the Drive folder are
/// named. The app's own backups (`EncryptedBackupManager`, `PhoneBackup`,
/// `DriveSync`, `DriveBackup`) follow them, and the background job
/// (BackupWorker.kt), which delivers while the app is closed, is handed
/// them with each backup ([handover], in the outbox's `ready.json`): it
/// keeps no number, name or word of its own (review 32, 2.1).
abstract final class BackupRules {
  /// Which of a ledger's backups stay, in the app's own folder, the
  /// phone's folder and on Drive alike: the newest of each of the last
  /// days, weeks and months ([BackupKeeping], COR-06).
  static const keepDays = BackupKeeping.days;
  static const keepWeeks = BackupKeeping.weeks;
  static const keepMonths = BackupKeeping.months;

  /// How many histories (lineages) of the book keep days, weeks and
  /// months of their own, and how many at least their newest
  /// ([BackupKeeping], WP4-B3).
  static const keepFullLines = BackupKeeping.fullLines;
  static const keepMostLines = BackupKeeping.mostLines;

  /// The two rhythms the person chooses between for the phone's folder;
  /// the app's own backups are weekly and Drive's daily.
  static const daily = Duration(days: 1);
  static const weekly = Duration(days: 7);
  static const drive = daily;
  static const own = weekly;

  /// How often the phone's folder gets a backup.
  static Duration phoneEvery({required bool daily}) =>
      daily ? BackupRules.daily : weekly;

  /// How long past its rhythm the last backup may be before it is told
  /// as late: a phone asleep or offline over a weekend is not a problem.
  /// Daily backups are late after three days, as they always were.
  static const staleGrace = Duration(days: 2);

  /// The rhythm the automatic backups on are kept to: the shorter of
  /// Drive's, when [drive] is linked, and the phone folder's, when
  /// [phone] is chosen ([phoneDaily] or weekly); null with neither.
  static Duration? rhythm({
    required bool drive,
    required bool phone,
    required bool phoneDaily,
  }) {
    final folder = phone ? phoneEvery(daily: phoneDaily) : null;
    if (!drive) return folder;
    return folder == null || BackupRules.drive < folder
        ? BackupRules.drive
        : folder;
  }

  /// Whether the last backup, [last], is late at [now] for backups made
  /// every [every]: more whole days ago than the rhythm and its grace
  /// (review 54 #2: a weekly backup is not late on days 4 to 7). One
  /// noted after [now] was noted by a clock set wrong (COR-02): how long
  /// ago it was is not known, so it is late.
  static bool stale(DateTime last, DateTime now, {required Duration every}) =>
      last.isAfter(now) ||
      now.difference(last).inDays > (every + staleGrace).inDays;

  /// Whether a backup is due at [now] by a rhythm of [every]: none was
  /// noted yet ([last] null), or the last is at least [every] old and the
  /// ledger changed since ([changed]). One noted after [now] was noted by
  /// a clock set wrong (COR-02): waiting for that time would hold every
  /// backup until the real date catches up, so one is due at once, and
  /// noting it puts the time right. BackupPlan.due says the same.
  static bool due(
    DateTime? last,
    DateTime now, {
    required Duration every,
    required bool changed,
  }) =>
      last == null ||
      last.isAfter(now) ||
      (now.difference(last) >= every && changed);

  /// The folder on Google Drive the backups go into.
  static const driveFolder = BackupWords.driveFolder;

  /// The start and end of the names of the backups in the phone's folder.
  static const _prefix = BackupWords.phoneNameStart;
  static const suffix = AppFiles.backupEnd;

  /// A short mark of [ledger] in its backups' names, so the folder can
  /// hold another ledger's backups (such as one restored in its place)
  /// and only this ledger's are ever deleted.
  static String markOf(String ledger) {
    final plain = ledger.replaceAll(RegExp('[^A-Za-z0-9]'), '');
    return plain.length > 6 ? plain.substring(0, 6) : plain;
  }

  /// How the names of the ledger marked [mark] start in the phone's folder.
  static String phonePrefix(String mark) => '$_prefix$mark-';

  /// The name of the backup of the ledger marked [mark] taken at [at] (on
  /// the phone's clock) in the phone's folder: sorts by time.
  static String phoneName(String mark, DateTime at) =>
      '${phonePrefix(mark)}${BusinessDate.of(at).compact}'
      '-${twoDigits(at.hour)}${twoDigits(at.minute)}$suffix';

  /// What the background job is handed with the backup of the ledger
  /// marked [mark] written at [at]: the rules above, the name that backup
  /// takes in the phone's folder, and the words it may have to say.
  static Map<String, Object?> handover(String mark, DateTime at) => {
    'keepDays': keepDays,
    'keepWeeks': keepWeeks,
    'keepMonths': keepMonths,
    'fullLines': keepFullLines,
    'mostLines': keepMostLines,
    'daily': daily.inMilliseconds,
    'weekly': weekly.inMilliseconds,
    'drive': drive.inMilliseconds,
    'phoneName': phoneName(mark, at),
    'phonePrefix': phonePrefix(mark),
    'suffix': suffix,
    'driveFolder': driveFolder,
  };
}
