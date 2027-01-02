import 'dart:math';
import 'dart:typed_data';

import 'package:core/money/amount_format.dart' show roundHalfAwayFromZero;
import 'package:domain/data_exchange.dart' show FileText;
import 'package:flutter/foundation.dart' show ChangeNotifier;
import 'package:flutter/services.dart' show PlatformException;
import 'package:ledger_captures/ledger_captures.dart'
    show
        BillFound,
        MailLock,
        CaptureSources,
        MailAccess,
        NoticeAccess,
        SelfBooking;

import '../../core/messages/preview_messages.dart';
import '../../core/platform/sync_job.dart';
import '../../core/ledger/ledger.dart';
import '../saved_choices.dart';
import 'seed_lottery.dart';
import 'seed_rates.dart';
import '../../features/rates/model/rate_feed.dart';
import '../../core/platform/screen_privacy.dart';
import '../../features/backup/model/backup_manager.dart';
import '../../features/reminders/model/reminder_alerts.dart';
import '../../core/time/app_clock.dart';

import 'package:core/time/utc_days.dart';

/// The web preview's stand-ins for the phone: notifications that go
/// nowhere, 讀刷卡通知 and 從 Gmail 帶入 turned on and off here, screen hiding kept in memory, made-up daily closes and keys
/// that keep nothing, so 通知與提醒, 安全, 備份與還原, their panels and
/// each holding's chart can be looked at; nothing leaves the browser. The
/// invoice lottery's numbers of 2026 are put among the [preferences], and
/// the rates are made up.
({
  Notifier notifier,
  ScreenPrivacy privacy,
  DemoPrices market,
  BackupManager backupManager,
  CaptureSources captures,
  RateFeed rates,
})
previewServices(SavedChoices preferences, {Ledger Function()? ledger}) {
  preferences.lottery.keep(demoNumbers());
  final book = ledger;
  final today = book == null ? AppClock.today : () => book().today;
  return (
    rates: RateFeed(
      preferences.rates,
      port: DemoRates(today: today),
      today: today,
    ),
    notifier: Notifier(const _NoNotifications(), preferences.reminders),
    privacy: ScreenPrivacy.inMemory(),
    market: DemoPrices(ledger),
    backupManager: DemoBackupManager(),
    captures: CaptureSources(
      notices: DemoNotices(),
      mail: DemoMail(),
      booking: DemoSelfBooking(),
    ),
  );
}

/// Keys and backups that keep nothing: every export ends in an error the
/// screens say as 網頁預覽不會產生檔案 (rather than seeming to do nothing),
/// the password is only remembered while the page is open.
final class DemoBackupManager implements KeepsNoFiles {
  var _password = false;

  static Never _keepsNoFiles() =>
      throw PlatformException(code: 'preview-keeps-no-files');

  @override
  Future<bool> exportBackup() async => _keepsNoFiles();

  @override
  Future<bool> exportFile(String name, String text) async => _keepsNoFiles();

  @override
  Future<bool> exportBytes(String name, List<int> bytes) async =>
      _keepsNoFiles();

  @override
  DateTime? get cloudCopyAt => null;

  @override
  Future<FileText?> readFile() async => null;

  @override
  Future<List<({String name, Uint8List bytes})>?> readFiles() async => null;

  @override
  bool get hasPassword => _password;

  @override
  final KeysChanged keysChanged = KeysChanged();

  @override
  Future<void> setPassword(String next) async {
    _password = true;
    keysChanged.changed();
  }

  @override
  Future<void> changePassword(String current, String next) async {}

  @override
  Future<String> newRecoveryCode() async => 'ABCD-EFGH-JKLM-NPQR';

  @override
  Future<void> recoverySeen(String code) async {}

  /// The preview has no phone to confirm a fingerprint.
  @override
  bool get canUseFingerprint => false;

  @override
  bool get fingerprintOn => false;

  @override
  Future<bool> turnFingerprint({required bool on}) async => false;

  @override
  bool get recoveryGiven => true;

  @override
  Future<void> lock() async {}

  @override
  Future<String> restoreAnother() async => '';

  @override
  DateTime? get exportedAt => null;

  @override
  Future<({int count, int bytes})?> ownBackups() async => null;

  /// None made in the preview: never told.
  @override
  final BackupsChanged ownBackupsChanged = BackupsChanged();

  @override
  bool get passwordBelowRule => false;

  /// The preview keeps no keys, so holds no password to any rule.
  @override
  String get passwordRule => '';

  @override
  String? refusePassword(String password) => null;

  @override
  String get passphraseRule => '';

  @override
  String? refusePassphrase(String passphrase) => null;

  var _passphrase = false;

  @override
  bool get hasBackupPassphrase => _passphrase;

  @override
  Future<void> setBackupPassphrase(String passphrase) async =>
      _passphrase = true;

  @override
  Future<void> removeBackupPassphrase() async => _passphrase = false;

  @override
  Future<void> resetKeys(String? currentPassword) async {}
}

/// Made-up daily closes for the demo's holdings: a walk of its own for
/// each code, the same each time, ending on the price the ledger holds.
final class DemoPrices extends SyncJob implements PriceHistory {
  DemoPrices(this._ledger) : super(PreviewWords.closes);

  final Ledger Function()? _ledger;

  @override
  Future<void> refresh({bool force = false}) async {}

  @override
  Future<PriceLine> history(
    String code,
    DateTime from, {
    void Function(PriceLine closes)? onPartial,
  }) async {
    final ledger = _ledger?.call();
    final today = ledger?.today ?? AppClock.today();
    final end = ledger?.holding(code)?.price ?? 100;
    final days = <DateTime>[
      for (
        var d = dayOf(from);
        !d.isAfter(today);
        d = d.add(const Duration(days: 1))
      )
        if (d.weekday <= DateTime.friday) d,
    ];
    if (days.isEmpty) return PriceLine.none;
    // Walked from a fixed start back to front, rising on the whole.
    final random = Random(code.codeUnits.fold<int>(7, (a, b) => a * 31 + b));
    final walk = <double>[1];
    for (var i = 1; i < days.length; i++) {
      walk.add(walk.last * (1 + (random.nextDouble() - 0.47) * 0.024));
    }
    final scale = end / walk.last;
    return PriceLine([
      for (final (i, day) in days.indexed)
        (day, roundHalfAwayFromZero(walk[i] * scale, 2) / 100),
    ]);
  }
}

/// 讀刷卡通知 with no phone's settings to open: opening them is the turning
/// on or off itself. On, as the made-up book holds what was read.
final class DemoNotices extends ChangeNotifier implements NoticeAccess {
  var _on = true;

  @override
  bool get offered => true;

  @override
  bool get on => _on;

  @override
  Future<void> openSettings() async {
    _on = !_on;
    notifyListeners();
  }
}

/// 從 Gmail 帶入 with no Google to ask: turned on and off at once, and
/// nothing read. Off, as it is until the person turns it on.
final class DemoMail extends ChangeNotifier implements MailAccess {
  var _on = false;

  @override
  bool get offered => true;

  @override
  bool get on => _on;

  @override
  bool get busy => false;

  @override
  String? get problem => null;

  @override
  bool get stuck => false;

  @override
  MailLock get bill => _bill;
  var _bill = MailLock.shut;

  @override
  BillFound? get billFound => null;

  @override
  Future<void> openBills(String? password) async {
    _bill = password == null ? MailLock.shut : MailLock.open;
    notifyListeners();
  }

  @override
  bool get tradesOn => _trades != MailLock.shut;

  @override
  MailLock get trades => _trades;
  var _trades = MailLock.shut;

  @override
  int? get tradesFound => null;

  @override
  Future<void> openTrades(String? password) async {
    _trades = password == null ? MailLock.shut : MailLock.open;
    notifyListeners();
  }

  @override
  Future<void> openTradesAsBills() => openTrades('');

  Future<void> _turn({required bool on}) async {
    _on = on;
    _bill = MailLock.shut;
    _trades = MailLock.shut;
    notifyListeners();
  }

  @override
  Future<void> connect() => _turn(on: true);

  @override
  Future<void> disconnect() => _turn(on: false);
}

/// 刷卡自動入帳, turned on and off here with nothing new to book.
final class DemoSelfBooking extends ChangeNotifier implements SelfBooking {
  var _on = false;

  @override
  bool get on => _on;

  @override
  void turn({required bool on}) {
    _on = on;
    notifyListeners();
  }
}

final class _NoNotifications implements NotifyPort {
  const _NoNotifications();

  @override
  Future<bool> access() async => true;

  @override
  Future<void> schedule(ReminderPlan plan) async {}

  @override
  Future<void> test({required bool exact}) async {}

  @override
  Future<ReminderStatus> status() async =>
      (notifications: true, exact: true, battery: true);

  @override
  Future<void> openExactSettings() async {}

  @override
  Future<void> openBatterySettings() async {}
}
