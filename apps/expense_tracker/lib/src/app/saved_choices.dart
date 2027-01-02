import 'dart:async';
import 'dart:io';

import 'package:vault/backup_security.dart' show DeviceKeyWrapper;

import '../core/diagnostics/error_log.dart';
import '../core/diagnostics/error_steps.dart';
import '../core/platform/background_plan.dart';
import '../core/platform/board_asked.dart';
import '../core/platform/memory_keystore.dart';
import '../core/platform/preferences.dart';
import '../core/platform/saved_state.dart';
import '../core/platform/state_folder.dart';
import '../core/platform/holidays_kept.dart';
import '../features/accounts/model/account_settings.dart';
import '../features/backup/model/backup_settings.dart';
import '../features/captures/model/capture_settings.dart';
import '../features/captures/model/mail_settings.dart';
import '../features/lock/model/lock_settings.dart';
import '../features/lottery/model/lottery_numbers.dart';
import '../features/overview/model/overview_settings.dart';
import '../features/rates/model/rates_kept.dart';
import '../features/reminders/model/reminder_settings.dart';
import '../features/settings/model/update_settings.dart';

/// The person's choices on this phone, each part kept by the feature it
/// belongs to in files of its own (`StateFolder`), and what the
/// background jobs are handed of them (`BackgroundPlan`). Kept beside the
/// ledger, so they hold from the lock screen on; the preview keeps them in
/// memory.
final class SavedChoices {
  /// Kept in memory only, as in the preview and most tests.
  SavedChoices()
    : app = Preferences(),
      lock = LockSettings(),
      reminders = ReminderSettings(),
      backup = BackupSettings(),
      overview = OverviewSettings(),
      updates = UpdateSettings(),
      accounts = AccountSettings(),
      lottery = LotteryNumbers(),
      holidays = HolidaysKept(),
      boardAsked = BoardAsked(),
      rates = RatesKept(),
      mail = MailSettings(),
      captures = CaptureSettings();

  /// What the whole app keeps: its look, the first-start tour, the broker
  /// terms' copy.
  final Preferences app;

  /// 自動上鎖.
  final LockSettings lock;

  /// The reminders and budget notifications.
  final ReminderSettings reminders;

  /// Google Drive and the phone's folder.
  final BackupSettings backup;

  /// 總覽's blocks and the home-screen widget.
  final OverviewSettings overview;

  /// The look for a newer version.
  final UpdateSettings updates;

  /// How far apart the net worth's milestones are.
  final AccountSettings accounts;

  /// The winning numbers of the invoice lottery.
  final LotteryNumbers lottery;

  /// The exchange's days off of the years downloaded.
  final HolidaysKept holidays;

  /// The stocks the quote board answered for since the last session.
  final BoardAsked boardAsked;

  /// The latest rates of 匯率, and how that page was left.
  final RatesKept rates;

  /// Whether the person's Gmail is read.
  final MailSettings mail;

  /// Whether purchases heard of are booked by themselves.
  final CaptureSettings captures;

  /// Every part, the app's first.
  List<SavedState<Enum>> get _all => [
    app,
    lock,
    reminders,
    backup,
    overview,
    updates,
    accounts,
    lottery,
    holidays,
    boardAsked,
    rates,
    mail,
    captures,
  ];

  /// Every part's keys, as the one settings file of 0.22 had them: what
  /// moving it takes where.
  static const parts = [
    Preferences.savedAs,
    LockSettings.savedAs,
    ReminderSettings.savedAs,
    BackupSettings.savedAs,
    OverviewSettings.savedAs,
    UpdateSettings.savedAs,
    AccountSettings.savedAs,
    LotteryNumbers.savedAs,
    HolidaysKept.savedAs,
    BoardAsked.savedAs,
    RatesKept.savedAs,
    MailSettings.savedAs,
    CaptureSettings.savedAs,
  ];

  /// What the background jobs read; null in memory only.
  BackgroundPlan? _plan;

  /// The choices kept in [files], moving the one file of 0.22 there first
  /// (`StateFolder`), sealed with [keystore]; the defaults when there are
  /// none, and for a field that cannot be read.
  static Future<SavedChoices> open(
    Directory files, {
    DeviceKeyWrapper? keystore,
  }) async {
    final key = keystore ?? MemoryKeystore.instance;
    final folder = await StateFolder.open(files, parts: parts, keystore: key);
    final choices = SavedChoices();
    // The old file is moved first (`StateFolder.open`); after that each
    // part reads and writes only its own files, the old sealed file read
    // only, so the parts are read together: their file reads
    // and their waits on the Keystore's channel overlap. The Keystore's
    // own work still goes one at a time on Android (`OffMain.serial` in
    // KeystoreHandler.kt), so only the round trips are saved.
    final again = await _keptAll(folder, choices._all);
    // While the old file is read in memory, the jobs keep what it gave
    // them.
    if (!folder.keeps) return choices;
    final plan = choices._plan = BackgroundPlan(files, key, choices._handed);
    await plan.clearHalfWritten();
    if (again || await plan.missing()) plan.save();
    choices.backup
        .watch(const {BackupTopic.phoneBackup, BackupTopic.driveBackup})
        .addListener(plan.save);
    choices.updates
        .watch(const {
          UpdateTopic.updates,
          UpdateTopic.putOff,
          UpdateTopic.opening,
        })
        .addListener(plan.save);
    return choices;
  }

  /// Whether any of [parts], kept in [folder] together, was written
  /// again. A part that fails stops none of the others: once all have
  /// ended, every failure but the first, in the parts' order, is noted,
  /// and the first thrown, as one part failing threw before.
  static Future<bool> _keptAll(
    StateFolder folder,
    List<SavedState<Enum>> parts,
  ) async {
    final ended = await [
      for (final part in parts)
        folder
            .keep(part)
            .then<Object>(
              (again) => again,
              onError: (Object error, StackTrace stack) =>
                  // Exception to error data: the part's own error, held
                  // as it came until it is noted, nothing put into it.
                  AsyncError(error, stack),
            ),
    ].wait;
    if (ended.whereType<AsyncError>().toList() case [
      final first,
      ...final rest,
    ]) {
      for (final other in rest) {
        ErrorLog.instance.record(
          ErrorSteps.preferencesRead,
          other.error,
          other.stackTrace,
        );
      }
      Error.throwWithStackTrace(first.error, first.stackTrace);
    }
    return ended.contains(true);
  }

  BackgroundChoices _handed() => (
    updateChecks: updates.updateChecks,
    updateSkipped: updates.updateSkipped,
    updateLaterUntil: updates.updateLaterUntil,
    updateOpens: updates.updateOpens,
    drive: backup.handedDrive,
    phone: backup.handedPhone,
  );

  /// Done once every change so far is written (or could not be): before
  /// the app is left, so the background jobs read what was chosen.
  Future<void> get saved async {
    await Future.wait([for (final part in _all) part.saved]);
    await _plan?.saved;
  }
}
