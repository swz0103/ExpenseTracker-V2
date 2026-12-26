import 'package:flutter/foundation.dart';
import 'package:ledger_captures/ledger_captures.dart' show CaptureSources;

import '../core/platform/sync_job.dart';
import '../features/settings/model/app_update.dart';
import '../features/backup/model/drive_sync.dart';
import '../features/backup/model/backup_manager.dart';
import '../features/backup/model/phone_backup.dart';
import '../features/reminders/model/calendar_sync.dart';
import '../features/entries/forms/receipt_images.dart';
import '../features/lottery/model/lottery_feed.dart';
import '../features/rates/model/rate_feed.dart';
import 'module_registry.dart';
import '../core/ledger/ledger.dart';
import '../core/messages/widget_messages.dart' show HomeWidgetKind;
import '../core/navigation/nav.dart' show AppRoute;
import '../features/reminders/model/reminder_alerts.dart';
import '../core/platform/quick_action.dart';
import '../core/platform/scan.dart';
import '../core/platform/screen_privacy.dart';
import 'saved_choices.dart';

/// What the phone and the open ledger offer the screens beyond the book:
/// keys and backups, the calendar for due dates, hiding the screens,
/// notifications, the person's preferences and the shortcuts that open
/// the composer. Each is absent in the preview but the preferences.
final class PlatformServices {
  const PlatformServices({
    this.backupManager,
    this.calendar,
    this.privacy,
    this.preferences,
    this.notifier,
    this.quick,
    this.sample,
    this.receipts,
    this.drive,
    this.phone,
    this.market,
    this.lottery,
    this.rates,
    this.captures = const CaptureSources(),
    this.update,
    this.scanQr,
    this.pinWidget,
    this.onPlace,
    this.takeReturn,
    this.leave,
    this.modules,
  });

  /// The modules as the app installed them once; null in a preview,
  /// which installs its own.
  final ModuleRegistry? modules;

  /// Told the page shown over the tabs each time it changes, so the lock
  /// gate knows where the person is.
  final ValueChanged<AppRoute?>? onPlace;

  /// The page to open on first, once: where the person was when they left
  /// for a restore they then gave up. Null otherwise.
  final AppRoute? Function()? takeReturn;

  /// Puts the app in the background without closing it, for back on the
  /// first screen; none where back closes the app (the preview).
  final Future<void> Function()? leave;

  final BackupManager? backupManager;
  final CalendarSync? calendar;
  final ScreenPrivacy? privacy;
  final SavedChoices? preferences;
  final Notifier? notifier;

  /// What a shortcut, the widget or a notification asked for, taken (set
  /// back to null) once acted on.
  final ValueNotifier<QuickAction?>? quick;

  /// The preview's made-up book, made afresh to start over from; none for
  /// a real ledger.
  final Ledger Function()? sample;

  /// The phone's receipt photos; none in the preview, which hides them.
  final ReceiptImages? receipts;

  /// Backups on Google Drive, on Android.
  final DriveSync? drive;

  /// Backups to a folder on the phone, on Android.
  final PhoneBackup? phone;

  /// Closing prices and rates; none in the preview.
  final SyncJob? market;

  /// The invoice lottery's winning numbers and their download; without it
  /// (the preview, a test) those of the preferences, none downloaded.
  final LotteryFeed? lottery;

  /// The rates 匯率 shows and their download; without it (a test) those of
  /// the preferences, none downloaded.
  final RateFeed? rates;

  /// Where 通知匣 hears of purchases from.
  final CaptureSources captures;

  /// Newer versions of the app, on Android.
  final AppUpdate? update;

  /// Reads a QR code, such as a paper e-invoice's, with the camera; none
  /// in the preview.
  final ScanQr? scanQr;

  /// Puts a home-screen widget on the home screen, asking the person;
  /// false when the phone cannot. None in the preview.
  final Future<bool> Function(HomeWidgetKind kind)? pinWidget;
}
