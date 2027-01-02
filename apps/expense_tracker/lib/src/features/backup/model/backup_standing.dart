import 'backup_rules.dart';
import 'drive_sync.dart';
import 'phone_backup.dart';

/// A way of backing up that is on, with something to back up, and has not
/// got through for longer than its rhythm allows ([BackupRules.stale]).
final class LateBackup {
  const LateBackup(this.way, {this.last, this.why});

  /// Which one, as the cards name it: 雲端硬碟, 資料夾.
  final String way;

  /// When its last backup was; null when none has got through yet.
  final DateTime? last;

  /// Why the last try did not go, in words; null when not known.
  final String? why;

  /// [way] as late at [now], when its last backup was at [last]; null
  /// while it is not. [failed] says that the last try did not go: what
  /// tells a way no backup has gone by yet from one just turned on.
  static LateBackup? of(
    String way, {
    required DateTime? last,
    required DateTime now,
    required Duration every,
    required bool changed,
    required bool failed,
    required String? why,
  }) {
    // Nothing to back up is not late, however long ago the last was.
    final due = BackupRules.due(last, now, every: every, changed: changed);
    final late = last == null
        ? failed
        : BackupRules.stale(last, now, every: every);
    return due && late ? LateBackup(way, last: last, why: why) : null;
  }
}

/// How the backups stand at a moment, the one reading of it that 設定's
/// card, 備份與還原 and 總覽 tell: each way that is on by itself, so one
/// that goes well does not hide one that does not.
final class BackupStanding {
  const BackupStanding._(this.ways, this.latest, this.late);

  /// The ways that are on, of [drive] and [phone], at [now], with the last
  /// backup taken out by hand, [byHand], where that counts.
  factory BackupStanding.of({
    required DriveSync? drive,
    required PhoneBackup? phone,
    required DateTime now,
    DateTime? byHand,
  }) {
    final linked = drive?.linked ?? false;
    final folder = phone?.on ?? false;
    DateTime? latest;
    for (final at in [
      if (linked) drive?.backedUp,
      if (folder) phone?.backedUp,
      byHand,
    ]) {
      if (at != null && (latest == null || at.isAfter(latest))) latest = at;
    }
    return BackupStanding._((linked ? 1 : 0) + (folder ? 1 : 0), latest, [
      ?drive?.lateAt(now),
      ?phone?.lateAt(now),
    ]);
  }

  /// How many ways are on.
  final int ways;
  bool get on => ways > 0;

  /// The latest backup of them all.
  final DateTime? latest;

  /// Those late.
  final List<LateBackup> late;

  /// Whether [latest] is itself late: every way is, and none was taken
  /// out by hand since.
  bool get stale =>
      on &&
      latest != null &&
      late.length == ways &&
      late.any((way) => way.last == latest);

  /// Whether what is said of [latest] says it of the one way on too.
  bool get alone => ways == 1 && late.length == 1 && late.first.last == latest;
}
