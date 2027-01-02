import 'package:flutter/material.dart';

import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:design/settings_colors.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';

import '../core/messages/backup_messages.dart';
import '../core/time/app_clock.dart';
import '../features/backup/model/backup_settings.dart';
import '../features/backup/model/backup_standing.dart';
import '../features/backup/model/drive_sync.dart';
import '../features/backup/model/phone_backup.dart';
import '../features/backup/ui/backup_hero.dart' show lateTitle;
import '../features/overview/model/overview_settings.dart';
import 'platform_services.dart';

/// 總覽's reminder that no backup is on: the ledger is only on
/// this phone until Google Drive or a folder is chosen. A row as the
/// cards falling due have, a tap opening 備份與還原 ([onOpen]) and a cross
/// closing it for good; it goes by itself once either way is on. Not
/// shown where the app cannot back up (the preview).
///
/// Once a way is on, the same row says that it is late ([LateBackup]) and
/// why. That one has no cross: it goes as soon as a backup gets through.
class BackupNudge extends StatelessWidget {
  const BackupNudge({
    super.key,
    required this.overview,
    required this.onOpen,
    this.backup,
    this.drive,
    this.phone,
  });

  /// 總覽's reminder that no backup is on, of [services]; none where the
  /// app keeps no choices or cannot back up (the preview).
  static BackupNudge? of(
    PlatformServices services, {
    required VoidCallback onOpen,
  }) {
    final preferences = services.preferences;
    if (preferences == null) return null;
    if (services.drive == null && services.phone == null) return null;
    return BackupNudge(
      overview: preferences.overview,
      backup: preferences.backup,
      drive: services.drive,
      phone: services.phone,
      onOpen: onOpen,
    );
  }

  /// Where the reminder being closed is kept.
  final OverviewSettings overview;

  /// What the two ways keep, followed so the reminder goes as one is on.
  final BackupSettings? backup;
  final DriveSync? drive;
  final PhoneBackup? phone;
  final VoidCallback onOpen;

  /// Whether either way of backing up is on. Null where that cannot be
  /// told: the app cannot back up (the preview), or the backup settings'
  /// sealed part did not open ([unread]: the Keystore busy at the start),
  /// as the folder chosen is in it, and an unread one is not a folder
  /// never chosen.
  static bool? backupOn({
    DriveSync? drive,
    PhoneBackup? phone,
    bool unread = false,
  }) {
    if ((drive?.linked ?? false) || (phone?.on ?? false)) return true;
    return unread || (drive == null && phone == null) ? null : false;
  }

  /// What [backupOn] changes with.
  static Listenable changesOf({
    BackupSettings? backup,
    DriveSync? drive,
    PhoneBackup? phone,
  }) => Listenable.merge([
    ?backup?.watch(const {BackupTopic.phoneBackup, BackupTopic.driveBackup}),
    ?drive,
    ?phone,
  ]);

  /// Whether to remind: the app can back up, neither way is on, and the
  /// reminder was not closed. Not while that cannot be told ([backupOn]),
  /// so no one closes the reminder for good over it.
  static bool due({
    required bool closed,
    DriveSync? drive,
    PhoneBackup? phone,
    bool unread = false,
  }) =>
      !closed && backupOn(drive: drive, phone: phone, unread: unread) == false;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      overview.watch(const {OverviewTopic.backupNudge}),
      changesOf(backup: backup, drive: drive, phone: phone),
    ]),
    builder: (context, _) {
      if (!due(
        closed: overview.backupNudgeClosed,
        drive: drive,
        phone: phone,
        unread: backup?.privateUnread ?? false,
      )) {
        final standing = BackupStanding.of(
          drive: drive,
          phone: phone,
          now: AppClock.now(),
        );
        if (standing.late.isEmpty) return const SizedBox.shrink();
        return _board([
          for (final late in standing.late)
            _row(
              ValueKey('late-backup-${late.way}'),
              title: lateTitle(late),
              detail: late.why,
            ),
        ]);
      }
      return _board([
        _row(
          const ValueKey('backup-nudge'),
          title: BackupWords.nudgeTitle,
          detail: BackupWords.nudgeDetail,
          trailing: IconButton(
            tooltip: BackupWords.nudgeClose,
            icon: const GlyphIcon(Glyph.close, size: 18),
            onPressed: () => overview.update(backupNudgeClosed: true),
          ),
        ),
      ]);
    },
  );

  Widget _board(List<Widget> rows) => Padding(
    padding: const EdgeInsets.only(top: Space.s3),
    child: QuoteBoard(rows),
  );

  QuoteRow _row(
    Key key, {
    required String title,
    String? detail,
    Widget? trailing,
  }) => QuoteRow(
    key: key,
    lead: const SquareIcon(
      Glyph.safe,
      SettingsColors.warning,
      size: IconTile.row,
    ),
    title: title,
    detail: detail,
    onTap: onOpen,
    trailing: trailing,
  );
}
