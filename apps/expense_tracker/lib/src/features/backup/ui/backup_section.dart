import 'package:flutter/material.dart';

import 'package:design/sizes.dart';
import 'package:design/display/amount.dart';

import '../model/drive_backup.dart';
import '../model/restore_sources.dart' show driveNote;
import '../model/drive_sync.dart';
import '../model/backup_manager.dart';
import '../model/phone_backup.dart';

import 'package:design/dialogs.dart';
import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:design/design_system.dart';

import '../model/backup_settings.dart';
import '../../../core/messages/problem_messages.dart';

import 'package:design/recovery_code.dart';

import '../../../core/messages/backup_messages.dart';

import 'package:design/settings_colors.dart';

import '../../../core/diagnostics/error_log.dart';
import '../../../core/diagnostics/error_steps.dart';

import 'package:design/display/date.dart';
import 'package:design/spacing.dart';

import '../../../core/time/app_clock.dart';

import 'package:shell/setting_topic.dart';
import 'package:design/words/words.dart';

import 'backup_section_manual.dart';
import 'backup_section_card_row.dart';

/// Keeps a backup of this ledger, then opens the lock screen on choosing
/// the backup to restore, from a file or Google Drive.
Future<void> restoreFromBackup(
  BuildContext context,
  BackupManager backupManager,
) async {
  final ok = await confirm(
    context,
    BackupWords.restoreAsk,
    BackupWords.restoreChoose,
    body: BackupWords.restoreAskBody,
  );
  if (!ok) return;
  try {
    await backupManager.restoreAnother();
  } on Object catch (error, stack) {
    ErrorLog.instance.record(Words.restore, error, stack);
    if (context.mounted) {
      showNote(context, problemNote('沒有開始還原', error));
    }
  }
}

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

  /// Saves a backup outside the app. Without a password, only a recovery
  /// code opens it on another phone, so a new one is made and shown.
  Future<void> _export(BackupManager backupManager) async {
    try {
      final code = await _codeFor(backupManager);
      final saved = await backupManager.exportBackup();
      if (!mounted) return;
      if (code != null) {
        // The code changed even if the save was cancelled: show it anyway.
        await showRecoveryCode(
          context,
          code,
          why: saved ? '在新手機還原這份備份時要輸入它' : '之前的救援碼不再適用',
        );
      } else if (saved) {
        showNote(
          context,
          backupManager.hasPassword ? '已匯出備份檔' : '已匯出備份檔，還原時輸入你抄下的救援碼',
        );
      }
      // The page says when the ledger was last backed up, this one too.
      if (saved) setState(() {});
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.backupExport, error, stack);
      if (mounted) showNote(context, problemNote('匯出失敗', error));
    }
  }

  /// A ledger without a password restores with its recovery code: one is
  /// made the first time a backup leaves the phone, and shown.
  Future<String?> _codeFor(BackupManager backupManager) async =>
      backupManager.hasPassword || backupManager.recoveryGiven
      ? null
      : await backupManager.newRecoveryCode();

  /// Signs in with Google and sends the first backup of the ledger.
  Future<void> _linkDrive(BackupManager backupManager, DriveSync drive) async {
    String? code;
    String note;
    try {
      code = await _codeFor(backupManager);
      note = await drive.link()
          ? '已把帳本備份到 Google 雲端硬碟，之後有變動就每天一次'
          : '沒有連結 Google 雲端硬碟';
    } on DriveException catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.driveBackup, error, stack);
      note = driveNote(error);
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.backup, error, stack);
      note = problemNote('備份失敗', error);
    }
    // The code changed even when the backup did not go up: shown anyway.
    if (code != null && mounted) {
      await showRecoveryCode(context, code, why: '在新手機還原雲端硬碟上的備份時要輸入它');
    }
    if (mounted) showNote(context, note);
  }

  /// Adds the receipt photos to the backups on Drive, sending one with
  /// them now, or leaves them out from the next.
  Future<void> _drivePhotos(DriveSync drive, bool on) async {
    try {
      await drive.setPhotos(on);
      if (mounted && on) showNote(context, '已連同收據照片備份到雲端硬碟');
    } on DriveException catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.driveBackup, error, stack);
      if (mounted) showNote(context, driveNote(error));
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.backup, error, stack);
      if (mounted) showNote(context, problemNote('備份失敗', error));
    }
  }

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
    if (mounted) showNote(context, '已停止雲端硬碟備份');
  }

  /// Says which folders Android lets the app keep, then opens the
  /// chooser at Documents and writes the first backup into the folder
  /// picked. A place Android will not keep is said plainly and the
  /// chooser opens again.
  Future<void> _choosePhone(PhoneBackup phone) async {
    var go = await _folderRules(
      '選一個已經有的資料夾，例如「文件（Documents）」或裡面的資料夾。'
          'Android 不讓 App 直接用「下載」或儲存空間最外層。備份檔會直接放在你選的資料夾裡。',
      '選資料夾',
    );
    while (go && mounted) {
      String? note;
      try {
        if (await phone.choose()) {
          note = '已備份到「${phone.folderName}」，之後${phone.daily ? '每天' : '每週'}自動備份';
        }
        go = false;
      } on FolderRejected {
        // The phone refused this place: said to the person.
        go = await _folderRules(
          'Android 不讓 App 存到這個位置（「下載」或儲存空間最外層都不行）。'
              '請進到「文件（Documents）」或其他資料夾裡，再按「使用這個資料夾」。',
          '重新選',
        );
      } on Object catch (error, stack) {
        ErrorLog.instance.record(ErrorSteps.phoneBackup, error, stack);
        note = problemNote('沒有備份到手機資料夾', error);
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
        title: '存到資料夾',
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
    if (mounted) showNote(context, '已停止備份到手機資料夾');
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
            const RuleHead('手動'),
            Row(
              children: [
                Expanded(
                  child: ManualBackup(
                    topic: BackupTopics.export,
                    glyph: Glyph.upload,
                    label: '匯出一份',
                    color: SettingsColors.csv,
                    onTap: () => _export(widget.backupManager),
                  ),
                ),
                const SizedBox(width: Space.s3),
                Expanded(
                  child: ManualBackup(
                    topic: BackupTopics.restore,
                    glyph: Glyph.download,
                    label: Words.restore,
                    color: SettingsColors.invoice,
                    onTap: () =>
                        restoreFromBackup(context, widget.backupManager),
                  ),
                ),
              ],
            ),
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
      label: linked || folder ? null : '沒有自動備份',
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
      title: 'Google 雲端硬碟',
      value: linked,
      onChanged: drive.busy
          ? null
          : (v) => v
                ? _linkDrive(widget.backupManager, drive)
                : _unlinkDrive(drive),
      rows: [
        if (linked) ...[
          if (drive.account case final account?)
            BackupCardRow(
              color: color,
              title: BackupWords.account,
              detail: account,
            ),
          BackupCardRow(
            color: color,
            title: '上次備份',
            value: drive.busy
                ? drive.stage?.label ?? '備份中…'
                : switch (drive.backedUp) {
                    final at? => _when(at),
                    null => '還沒有',
                  },
          ),
          BackupCardRow(
            color: color,
            title: '收據照片',
            detail: drive.photos
                ? drive.photosOnWifi
                      ? '連 Wi-Fi 時一起備份'
                      : BackupWords.photosAnyNetwork
                : null,
            trailing: TickSwitch(
              value: drive.photos,
              color: color,
              label: '收據照片',
              onChanged: drive.busy ? null : (v) => _drivePhotos(drive, v),
            ),
            onTap: drive.busy ? null : () => _drivePhotos(drive, !drive.photos),
          ),
          // Photos make a backup large: by default it waits for Wi-Fi
          // (AND-05), the person's choice.
          if (drive.photos)
            BackupCardRow(
              color: color,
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
      title: '存到資料夾',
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
            color: color,
            title: '多久一次',
            detail: phone.problem != null ? '上次沒有成功' : null,
            value: phone.daily ? '每天' : '每週',
            onTap: () => phone.setDaily(!phone.daily),
          ),
          BackupCardRow(
            color: color,
            title: '資料夾',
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
    final days = at == null
        ? null
        : AppClock.now().difference(at.toLocal()).inDays;
    final small = !on
        ? (at == null
              ? BackupWords.none
              : '上次 ${_BackupSectionState._when(at)}')
        : stale && days != null
        ? '上次 ${_BackupSectionState._when(at!)}'
        : '上次備份';
    final big =
        label ??
        (at == null
            ? BackupWords.none
            : stale && days != null
            ? '已經 ${countOf(days, CountUnit.days)}沒備份'
            : _BackupSectionState._when(at));
    return ColorCard(
      color: color,
      amount: 0.22,
      onTap: onTap,
      label: '$small，$big',
      padding: const EdgeInsets.fromLTRB(
        Space.s4,
        Space.s4,
        Space.s4,
        Space.s4,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SquareIcon(Glyph.safe, color, size: IconTile.hero),
              const SizedBox(width: Space.s4),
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
            const SizedBox(height: Space.s3),
            trailing!,
          ],
        ],
      ),
    );
  }
}
