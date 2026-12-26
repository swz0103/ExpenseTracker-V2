import 'package:flutter/material.dart';

import 'package:design/sizes.dart';
import 'package:design/display/amount.dart';

import '../model/drive_backup.dart';
import '../model/drive_sync.dart';
import '../model/backup_manager.dart';
import '../model/phone_backup.dart';

import 'package:design/dialogs.dart';
import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:design/design_system.dart';

import '../model/backup_settings.dart';
import '../../../core/messages/problem_messages.dart';

import '../../../core/messages/backup_messages.dart';

import 'package:design/settings_colors.dart';

import '../../../core/diagnostics/error_log.dart';
import '../../../core/diagnostics/error_steps.dart';

import 'package:design/display/date.dart';
import 'package:design/spacing.dart';

import '../../../core/time/app_clock.dart';

import 'package:design/setting_topic.dart';
import 'package:design/words/words.dart';

import 'backup_section_manual.dart';
import 'restore_from_backup.dart';
import 'backup_section_card_row.dart';
import '../../../core/widgets/new_recovery_code.dart';

/// 備份與還原: the main card says only when the ledger was last backed up
/// (gold when neither the Drive nor a folder is on); then two tinted
/// cards, each with its tick: Google 雲端硬碟 (linked, when it last went
/// up and whether the receipt photos go too) and 存到資料夾 (on, how often
/// and which folder); and 手動: 匯出一份 and 還原.
class BackupSection extends StatefulWidget {
  const BackupSection({
    super.key,
    required this.backupManager,
    this.drive,
    this.phone,
    this.preferences,
  });

  final BackupManager backupManager;

  /// Redraws the page when a setting changes.
  final BackupSettings? preferences;

  /// Backups on Google Drive, on Android.
  final DriveSync? drive;

  /// Backups to a folder on the phone, on Android.
  final PhoneBackup? phone;

  // What search finds here (N8): each topic marks its card.
  static const topics = [
    BackupTopics.drive_,
    BackupTopics.folder,
    BackupTopics.export,
    BackupTopics.restore,
  ];

  /// The [topics] whose cards the section shows with [drive] and [phone]
  /// (review 39 #4).
  static List<SettingTopic> offered({DriveSync? drive, PhoneBackup? phone}) => [
    if (drive != null) BackupTopics.drive_,
    if (phone != null) BackupTopics.folder,
    BackupTopics.export,
    BackupTopics.restore,
  ];

  @override
  State<BackupSection> createState() => _BackupSectionState();
}

class _BackupSectionState extends State<BackupSection> {
  @override
  void initState() {
    super.initState();
    // A folder whose permission was taken back is said on its card.
    widget.phone?.check().ignore();
  }

  /// A save outside the app, or a link to Drive, under way: either may
  /// make a new recovery code, so a second tap meanwhile does nothing,
  /// and two codes are never made, the one shown on top already replaced
  /// (review 147 LOW-1).
  var _handing = false;

  /// Runs [work] unless a save or a link is under way ([_handing]).
  Future<void> _once(Future<void> Function() work) async {
    if (_handing) return;
    _handing = true;
    try {
      await work();
    } finally {
      _handing = false;
    }
  }

  /// Saves a backup outside the app. Without a password, only a recovery
  /// code opens it on another phone, so a new one is made and shown.
  Future<void> _export(BackupManager backupManager) => _once(() async {
    try {
      final code = await _codeFor(backupManager);
      final saved = await backupManager.exportBackup();
      if (!mounted) return;
      if (code != null) {
        // The code changed even if the save was cancelled: show it anyway.
        await showNewRecoveryCode(
          context,
          code,
          seen: backupManager.recoverySeen,
          why: saved ? BackupWords.codeForExport : BackupWords.codeReplaced,
        );
      } else if (saved) {
        showNote(
          context,
          backupManager.hasPassword
              ? BackupWords.exported
              : BackupWords.exportedUseCode,
        );
      }
      // The page says when the ledger was last backed up, this one too.
      if (saved) setState(() {});
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.backupExport, error, stack);
      if (mounted) {
        showNote(context, problemNote(BackupWords.exportFailed, error));
      }
    }
  });

  /// A ledger without a password restores with its recovery code: one is
  /// made the first time a backup leaves the phone, and shown.
  Future<String?> _codeFor(BackupManager backupManager) async =>
      backupManager.hasPassword || backupManager.recoveryGiven
      ? null
      : await backupManager.newRecoveryCode();

  /// Signs in with Google and sends the first backup of the ledger.
  Future<void> _linkDrive(BackupManager backupManager, DriveSync drive) =>
      _once(() async {
        String? code;
        String note;
        try {
          code = await _codeFor(backupManager);
          note = await drive.link()
              ? BackupWords.driveLinked
              : BackupWords.driveNotLinked;
        } on DriveException catch (error, stack) {
          ErrorLog.instance.record(ErrorSteps.driveBackup, error, stack);
          note = driveNote(error);
        } on Object catch (error, stack) {
          ErrorLog.instance.record(ErrorSteps.backup, error, stack);
          note = problemNote(BackupWords.backupFailed, error);
        }
        // The code changed even when the backup did not go up: shown anyway.
        if (code != null && mounted) {
          await showNewRecoveryCode(
            context,
            code,
            seen: backupManager.recoverySeen,
            why: BackupWords.codeForDrive,
          );
        }
        if (mounted) showNote(context, note);
      });

  /// Runs [send], which sends a backup to Drive, and says the words it
  /// answers with, or why none went.
  Future<void> _sending(Future<String?> Function() send) async {
    String? note;
    try {
      note = await send();
    } on DriveException catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.driveBackup, error, stack);
      note = driveNote(error);
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.backup, error, stack);
      note = problemNote(BackupWords.backupFailed, error);
    }
    if (mounted && note != null) showNote(context, note);
  }

  /// Adds the receipt photos to the backups on Drive, sending one with
  /// them now, or leaves them out from the next.
  Future<void> _drivePhotos(DriveSync drive, bool on) => _sending(
    () async => switch (await drive.setPhotos(on)) {
      PhotosTurnedOn.sent => BackupWords.photosAdded,
      PhotosTurnedOn.waiting => BackupWords.photosWaitWifi,
      PhotosTurnedOn.later => null,
    },
  );

  /// Sends a backup to Drive now, not waiting for the day's own (A56,
  /// G05).
  Future<void> _driveNow(DriveSync drive) => _sending(() async {
    await drive.backUpNow();
    return BackupWords.driveSent;
  });

  Future<void> _unlinkDrive(DriveSync drive) async {
    final ok = await confirm(
      context,
      BackupWords.driveStopAsk,
      BackupWords.stop,
      danger: true,
      body: BackupWords.driveStopBody,
    );
    if (!ok) return;
    await drive.unlink();
    if (mounted) showNote(context, BackupWords.driveStopped);
  }

  /// Says which folders Android lets the app keep, then opens the
  /// chooser at Documents and writes the first backup into the folder
  /// picked. A place Android will not keep is said plainly and the
  /// chooser opens again.
  Future<void> _choosePhone(PhoneBackup phone) async {
    var go = await _folderRules(
      BackupWords.folderRules,
      BackupWords.chooseFolder,
    );
    while (go && mounted) {
      String? note;
      try {
        if (await phone.choose()) {
          note = BackupWords.folderBackedUp(
            phone.folderName,
            daily: phone.daily,
          );
        }
        go = false;
      } on FolderRejected {
        // The phone refused this place: said to the person.
        go = await _folderRules(
          BackupWords.folderRefused,
          BackupWords.chooseAgain,
        );
      } on Object catch (error, stack) {
        ErrorLog.instance.record(ErrorSteps.phoneBackup, error, stack);
        note = problemNote(BackupWords.folderFailed, error);
        go = false;
      }
      if (mounted && note != null) showNote(context, note);
    }
  }

  /// The panel before the folder chooser: [rules], 取消 and [action].
  Future<bool> _folderRules(String rules, String action) async {
    final go = await showPanel<bool>(
      context,
      (context) => CenterPanel(
        glyph: Glyph.records,
        color: SettingsColors.folder,
        title: BackupWords.toFolder,
        body: Text(
          rules,
          style: const TextStyle(fontSize: TextSize.body, height: 1.5),
        ),
        actions: [
          PanelButton(
            Words.cancel,
            onTap: () => Navigator.of(context).pop(false),
          ),
          PanelButton(
            action,
            color: SettingsColors.folder,
            onTap: () => Navigator.of(context).pop(true),
          ),
        ],
      ),
    );
    return go ?? false;
  }

  Future<void> _stopPhone(PhoneBackup phone) async {
    final ok = await confirm(
      context,
      BackupWords.folderStopAsk,
      BackupWords.stop,
      danger: true,
      body: BackupWords.folderStopBody,
    );
    if (!ok) return;
    await phone.stop();
    if (mounted) showNote(context, BackupWords.folderStopped);
  }

  /// 今天 21:03, 昨天 08:14, or 11/2 08:14.
  static String _when(DateTime at) {
    return formatWhen(at.toLocal(), today: AppClock.today());
  }

  static DateTime? _latest(Iterable<DateTime?> times) {
    DateTime? latest;
    for (final at in times) {
      if (at != null && (latest == null || at.isAfter(latest))) latest = at;
    }
    return latest;
  }

  @override
  Widget build(BuildContext context) {
    final drive = widget.drive;
    final phone = widget.phone;
    final preferences = widget.preferences;
    return ListenableBuilder(
      // What the cards show of the folder and Drive is kept in the
      // settings: those two parts of them.
      listenable: Listenable.merge([
        ?drive,
        ?phone,
        ?preferences?.watch(const {
          BackupTopic.phoneBackup,
          BackupTopic.driveBackup,
        }),
      ]),
      builder: (context, _) {
        final folder = phone?.on ?? false;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _status(folder: folder),
            if (drive != null) ...[
              const SizedBox(height: Space.s3),
              _driveCard(drive),
            ],
            if (phone != null) ...[
              const SizedBox(height: Space.s3),
              _folderCard(phone),
            ],
            const RuleHead(BackupWords.byHand),
            CardGrid([
              ManualBackup(
                topic: BackupTopics.export,
                glyph: Glyph.upload,
                label: BackupWords.exportOne,
                color: SettingsColors.csv,
                onTap: () => _export(widget.backupManager),
              ),
              ManualBackup(
                topic: BackupTopics.restore,
                glyph: Glyph.download,
                label: Words.restore,
                color: SettingsColors.invoice,
                onTap: () => restoreFromBackup(context, widget.backupManager),
              ),
            ], gap: 10),
            OwnBackupsNote(widget.backupManager),
          ],
        );
      },
    );
  }

  /// The latest backup to the Drive or the folder, whichever is on.
  /// Android's own backup of the ledger, for a new phone, goes on as it
  /// did but is not shown: no one can see it or make it happen.
  Widget _status({required bool folder}) {
    final drive = widget.drive;
    final phone = widget.phone;
    final linked = drive?.linked ?? false;
    final latest = _latest([
      if (linked) drive?.backedUp,
      if (folder) phone?.backedUp,
      widget.backupManager.exportedAt,
    ]);
    return BackupHero(
      at: latest,
      on: linked || folder,
      label: linked || folder ? null : BackupWords.noAutoBackup,
    );
  }

  /// Google Drive: its tick links or unlinks it; linked, when it last
  /// went up and whether the receipt photos go too.
  Widget _driveCard(DriveSync drive) {
    const color = SettingsColors.backup;
    final linked = drive.linked;
    return BackupCard(
      topic: BackupTopics.drive_,
      glyph: Glyph.upload,
      color: color,
      title: BackupWords.drive,
      value: linked,
      onChanged: drive.busy
          ? null
          : (v) => v
                ? _linkDrive(widget.backupManager, drive)
                : _unlinkDrive(drive),
      rows: [
        if (linked) ...[
          if (drive.account case final account?)
            BackupCardRow(title: BackupWords.account, detail: account),
          BackupCardRow(
            key: Keys.backUpNow,
            title: BackupWords.backUpNow,
            detail: drive.busy
                ? drive.stage?.label ?? BackupWords.backingUp
                : BackupWords.driveDaily(switch (drive.backedUp) {
                    final at? => _when(at),
                    null => null,
                  }),
            onTap: drive.busy ? null : () => _driveNow(drive),
          ),
          BackupCardRow(
            title: BackupWords.photos,
            detail: drive.photos
                ? drive.photosOnWifi
                      ? BackupWords.photosOnWifiOnly
                      : BackupWords.photosAnyNetwork
                : null,
            trailing: TickSwitch(
              value: drive.photos,
              color: color,
              label: BackupWords.photos,
              onChanged: drive.busy ? null : (v) => _drivePhotos(drive, v),
            ),
            onTap: drive.busy ? null : () => _drivePhotos(drive, !drive.photos),
          ),
          // Photos make a backup large: by default it waits for Wi-Fi
          // (AND-05), the person's choice.
          if (drive.photos)
            BackupCardRow(
              title: BackupWords.photosOnWifi,
              detail: BackupWords.photosOnWifiOff,
              trailing: TickSwitch(
                key: Keys.photosOnWifi,
                value: drive.photosOnWifi,
                color: color,
                label: BackupWords.photosOnWifi,
                onChanged: (v) => drive.setPhotosOnWifi(v),
              ),
              onTap: () => drive.setPhotosOnWifi(!drive.photosOnWifi),
            ),
        ],
      ],
    );
  }

  Widget _folderCard(PhoneBackup phone) {
    const color = SettingsColors.folder;
    final on = phone.on;
    return BackupCard(
      topic: BackupTopics.folder,
      glyph: Glyph.records,
      color: color,
      title: BackupWords.toFolder,
      value: on,
      onChanged: phone.busy
          ? null
          : (next) => next ? _choosePhone(phone) : _stopPhone(phone),
      rows: [
        if (on) ...[
          if (phone.denied)
            FolderDeniedRow(
              color: color,
              onChoose: phone.busy ? null : () => _choosePhone(phone),
            ),
          BackupCardRow(
            title: BackupWords.howOften,
            detail: phone.problem != null ? BackupWords.lastFailed : null,
            value: phone.daily ? BackupWords.everyDay : BackupWords.everyWeek,
            onTap: () => pickFolderRhythm(context, phone),
          ),
          BackupCardRow(
            title: BackupWords.folderShort,
            value: phone.folderName,
            onTap: phone.busy ? null : () => _choosePhone(phone),
          ),
        ],
      ],
    );
  }
}

/// 上次備份 and when, on a card in the interface colour; gold with
/// [label] when no automatic backup is on.
class BackupHero extends StatelessWidget {
  const BackupHero({
    super.key,
    required this.at,
    required this.on,
    this.label,
    this.trailing,
    this.onTap,
    this.stale = false,
  });

  final DateTime? at;

  /// Whether any automatic backup is on.
  final bool on;

  /// Said in place of the time, such as 沒有自動備份.
  final String? label;

  /// Under the time, such as the two ways that are on.
  final Widget? trailing;
  final VoidCallback? onTap;

  /// No backup for more than three days: gold.
  final bool stale;

  @override
  Widget build(BuildContext context) {
    final warn = !on || stale;
    final color = warn ? SettingsColors.warning : SettingsColors.backup;
    final at = this.at;
    final now = AppClock.now();
    final days = at == null ? null : now.difference(at.toLocal()).inDays;
    // Noted after the phone's clock (COR-02): stale, but how long ago is
    // not known, so no count of days (review 159, R159-10).
    final ahead = at != null && at.isAfter(now);
    final small = !on
        ? (at == null
              ? BackupWords.none
              : BackupWords.lastAt(_BackupSectionState._when(at)))
        : stale && days != null
        ? BackupWords.lastAt(_BackupSectionState._when(at!))
        : BackupWords.lastBackup;
    final big =
        label ??
        (at == null
            ? BackupWords.none
            : stale && ahead
            ? BackupWords.checkClock
            : stale && days != null
            ? BackupWords.daysWithout(countOf(days, CountUnit.days))
            : _BackupSectionState._when(at));
    return ColorCard(
      color: color,
      amount: 0.22,
      onTap: onTap,
      label: BackupWords.heroLabel(small, big),
      padding: const EdgeInsets.fromLTRB(
        Space.s4,
        Space.s3,
        Space.s4,
        Space.s3,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SquareIcon(Glyph.safe, color, size: IconTile.large),
              const SizedBox(width: Space.s3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    OneLine(
                      small,
                      style: TextStyle(
                        fontSize: TextSize.small,
                        fontWeight: FontWeight.w700,
                        color: deepOf(color),
                      ),
                    ),
                    OneLine(
                      big,
                      // Whole on a small phone at 130% too: 沒有自… says
                      // nothing.
                      least: FigureScale.least,
                      style: const TextStyle(
                        fontSize: TextSize.figure,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              if (onTap != null)
                const GlyphIcon(Glyph.next, size: 18, color: AppColors.muted),
            ],
          ),
          if (trailing != null) ...[
            const SizedBox(height: Space.s2),
            trailing!,
          ],
        ],
      ),
    );
  }
}
