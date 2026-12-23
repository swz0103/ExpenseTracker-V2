import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:ledger_captures/ledger_captures.dart'
    show MailAccess, NoMail, NoNotices, NoticeAccess;
import 'package:market/market_adapters.dart';
import 'package:market/market_data.dart';
import 'package:vault/backup_security.dart';
import 'package:vault/ledger_backup.dart' show BackupHeader;
import 'package:vault/ledger_vault.dart';

import 'android/background_backup_adapter.dart';
import 'android/home_widget_adapter.dart';
import 'android/lottery_adapter.dart';
import 'android/mail_adapter.dart';
import 'android/notice_adapter.dart';
import 'lottery_mornings.dart';
import 'android/market_cache_adapter.dart';
import 'android/update_adapter.dart';
import 'platform.dart';
import 'quiet_failures.dart';
import '../core/diagnostics/error_log.dart';
import '../core/diagnostics/error_steps.dart';
import '../core/ledger/ledger.dart';
import '../core/ledger/persistence/sql_ledger_data_source.dart';
import '../core/ledger/persistence/upgrade_backup.dart';
import '../core/time/app_clock.dart';
import '../core/platform/distribution.dart';
import '../core/platform/one_at_a_time.dart';
import '../core/platform/startup.dart';
import '../core/messages/problem_messages.dart' show QuietStep;
import '../core/messages/update_messages.dart';
import '../features/backup/model/drive_backup.dart';
import '../features/backup/model/drive_sync.dart';
import '../features/backup/model/encrypted_backup_manager.dart';
import '../features/backup/model/file_cleanup.dart';
import '../features/backup/model/leaving_backups.dart';
import '../features/backup/model/outbox.dart';
import '../features/investments/model/price_months.dart';
import '../features/backup/model/phone_backup.dart';
import '../features/entries/forms/receipt_images.dart';
import '../features/investments/model/market_feed.dart';
import '../features/lottery/model/lottery_feed.dart';
import '../features/captures/model/mail_feed.dart';
import '../features/captures/model/notice_feed.dart';
import '../features/overview/model/home_widget.dart';
import '../features/overview/ui/overview.dart' show widgetBookOf;
import '../features/reminders/model/calendar_sync.dart';
import '../features/reminders/model/reminder_alerts.dart';
import '../features/reminders/ui/reminders_section.dart' show reminderBookOf;
import '../features/settings/model/app_update.dart';
import '../core/platform/app_files.dart';
import 'module_registry.dart';
import 'saved_choices.dart';
import '../core/messages/backup_messages.dart';

/// What runs beside an open ledger for as long as the app is: closing
/// prices, the calendar, notifications and the home-screen widget follow
/// it; backups are taken and left for the background job; newer versions
/// are looked for. Most of it is Android's; elsewhere only the ledger's
/// own backups and prices run. Locking after a while away is not here:
/// the lock gate decides it (core/platform/lock_gate.dart).
///
/// The screens are reached only through [say], [offerUpdate] and [run]'s
/// notes, so a test can run it without them. A new one is made for each
/// opening of the ledger; what it remembers for the whole run of the app
/// is in [run].
final class LifecycleServices {
  LifecycleServices({
    required this.startup,
    required this.vault,
    required this.preferences,
    required this.say,
    required this.offerUpdate,
    required this.run,
    this.still,
    this.android = false,
    MarketTransport? transport,
    this._lotteryPort = const MinistryLotteryPort(),
  }) : _transport = transport ?? const IoMarketTransport();

  /// Where closing prices and rates are asked for: the network, or a fake
  /// in tests.
  final MarketTransport _transport;

  /// Where the lottery's winning numbers are asked for: the ministry, or a
  /// fake in tests.
  final LotteryPort _lotteryPort;

  final Startup startup;
  final OpenVault vault;
  final SavedChoices preferences;

  /// Whether the phone's own services are there to use.
  final bool android;

  /// Tells the person something, briefly.
  final void Function(String note) say;

  /// Offers a newer version found.
  final Future<void> Function(AppUpdate update) offerUpdate;

  /// What this run of the app remembers across its openings of the
  /// ledger.
  final ServicesRun run;

  /// Whether this opening of the ledger is still the open one and not
  /// being closed (`OpenedLedger`): a code put away is let go only then.
  final bool Function()? still;

  /// What runs by itself and failed, told once a run (D84).
  QuietFailures get quiet => run.quiet;

  Directory get _directory => startup.directory;

  /// On Android, the day lists the background job keeps (`MarketWorker`),
  /// read before the network.
  late final _marketCache = android
      ? CachedMarketTransport(
          _transport,
          Directory('${_directory.path}/market'),
        )
      : null;

  /// The modules, installed once (review 62 #9), for the screens
  /// (PlatformServices.modules).
  final modules = ModuleRegistry();

  /// Where the book is kept, with the market's gateway.
  late final SqlLedgerDataSource dataSource = () {
    final source =
        SqlLedgerDataSource(
            vault.store,
            clock: AppClock.clock,
            market: MarketDataGateway(
              transport: _marketCache ?? _transport,
              // The exchanges' snapshots are a few MiB of JSON.
              decodeJson: (body) => Isolate.run(() => jsonDecode(body)),
            ),
            // A book an earlier version kept is copied before it is brought
            // up, and not brought up while the copy cannot be kept (D19).
            beforeUpgrade: () =>
                keepUpgradeBackup(backupManager.keepBeforeUpgrade),
          )
          // Damage found in the tables of a journal an earlier version
          // kept, as it is let go, has the book made again from its
          // records (D102).
          ..journalDamage.tell = startup.journalDamaged;
    return source;
  }();

  Ledger? _ledger;

  late final backupManager = EncryptedBackupManager(
    startup,
    vault,
    beforeLock: () async => _ledger?.settled,
    export: android ? androidExportFile : null,
    pick: android ? androidPickImportFile : null,
    still: still,
  );

  /// The phone's calendar for due dates.
  late final calendar = android
      ? CalendarSync(
          const AndroidCalendar(),
          _directory,
          failed: () => quiet.failed(QuietStep.calendarSync),
        )
      : null;

  /// The phone's notifications.
  late final notifier = android
      ? Notifier(
          const AndroidNotifications(),
          preferences.reminders,
          notes: lotteryMornings(preferences.lottery),
        )
      : null;

  /// Backups on Google Drive.
  late final drive = android
      ? DriveSync(
          androidDrive(),
          preferences.backup,
          withBackup: backupManager.withBackup<void>,
          revision: () => backupManager.revision,
          ledger: backupManager.ledgerId,
          epoch: () => backupManager.backupEpoch,
          unmetered: androidUnmetered,
          facts: EncryptedBackupManager.facts,
          leaveShared: () => mail.on,
        )
      : null;

  /// Backups to a folder on the phone.
  late final phone = android
      ? PhoneBackup(
          const AndroidFolder(),
          preferences.backup,
          withBackup: backupManager.withBackup<void>,
          revision: () => backupManager.revision,
          ledger: backupManager.ledgerId,
          facts: EncryptedBackupManager.facts,
        )
      : null;

  /// Backups left on leaving the app, delivered by a background job.
  late final _outbox = android
      ? Outbox(
          _directory,
          preferences.backup,
          write: backupManager.writeInto,
          revision: () => backupManager.revision,
          ledger: backupManager.ledgerId,
          readable: [...BackupHeader.readable]..sort(),
          schedule: androidBackgroundBackups,
          facts: EncryptedBackupManager.facts,
        )
      : null;

  /// The figures the home-screen widget 本月概況 shows.
  late final _homeWidget = android
      ? HomeWidget(
          File('${_directory.path}/${AppFiles.widget}'),
          preferences.overview,
          refresh: androidRefreshWidgets,
          listsUsual: androidListsUsual,
        )
      : null;

  /// The invoice lottery's winning numbers and their download.
  late final lottery = LotteryFeed(preferences.lottery, port: _lotteryPort);

  /// Whether the phone lets its notices be read (自動帶入).
  late final NoticeAccess notices = _notices ?? const NoNotices();
  late final _notices = android ? NoticeFeed(const AndroidNoticePort()) : null;

  /// The person's Gmail (自動帶入): theirs alone to read, so not in the
  /// build that Google Play gives to others (D213).
  late final MailAccess mail = _mail ?? const NoMail();
  late final _mail = android && canSelfUpdate
      ? MailFeed(
          preferences.mail,
          androidMailBox(),
          ledger: () => _ledger,
          leaveShared: () => preferences.backup.driveLinked,
        )
      : null;

  /// Closing prices and rates, once started.
  MarketFeed? get market => _market;
  MarketFeed? _market;

  /// Newer versions of the app, once started on Android.
  AppUpdate? get update => _update;
  AppUpdate? _update;

  /// The phone's receipt photos, sealed with the ledger's key.
  ReceiptImages? get receipts => _receipts;
  ReceiptImages? _receipts;

  /// Starts everything that follows [ledger]. The weekly backup and the
  /// look for a newer version go on after this returns.
  Future<void> start(Ledger ledger) async {
    _ledger = ledger;
    // 隱藏金額 as last chosen on this phone (SEC-03), before anything
    // writes a notification or the widget.
    final overview = preferences.overview;
    ledger.amounts.keepIn(
      hidden: overview.amountsHidden,
      keep: (hidden) => overview.update(amountsHidden: hidden),
    );
    if (android) {
      // Photos no entry keeps any more: replaced, taken away, or taken
      // for an entry never saved. Done before a photo can be taken, so
      // none is swept as it is saved.
      try {
        await sweepReceipts(_directory, ledger.attachmentCommands.receiptFiles);
      } on Object catch (error, stack) {
        ErrorLog.instance.record(ErrorSteps.receiptSweep, error, stack);
        quiet.failed(QuietStep.receiptSweep);
      }
      _receipts = AndroidReceipts(
        _directory,
        await FileBox.derive(vault.keys, FileBox.receipts),
        failed: quiet.failed,
      );
    }
    // The chart's months, sealed with the ledger's key; one another key
    // sealed (a restore, a reset) or plain from an older version goes.
    final box = await FileBox.derive(vault.keys, FileBox.prices);
    final prices = PriceMonths(_directory, seal: box.seal, open: box.open);
    unawaited(prices.settle());
    _market = MarketFeed(
      dataSource,
      changes: ledger,
      holdings: ledger.holdings,
      commands: ledger.holdingCommands,
      today: () => ledger.today,
      ratesWanted: () => marketWanted(ledger).rates,
      kept: prices,
    );
    _beside(refreshMarket());
    _beside(refreshLottery());
    _beside(refreshCaptures());
    _beside(_followMarket());
    _beside(weeklyBackup());
    if (android && canSelfUpdate) {
      try {
        _update = AppUpdate(
          const AndroidUpdatePort(),
          preferences.updates,
          cache: await androidCacheDirectory(),
        );
        _beside(checkUpdate());
      } on Object catch (error, stack) {
        ErrorLog.instance.record(UpdateMessages.checkStep, error, stack);
      }
    }
    calendar?.follow(reminderBookOf(ledger));
    notifier?.follow(reminderBookOf(ledger));
    _homeWidget?.follow(widgetBookOf(ledger));
  }

  /// What [start] and [resumed] left running (the weekly backup, the
  /// prices, the look for a newer version, the phone's folder): done when
  /// all of it is. Each records its own failures; one it let through
  /// fails this too.
  Future<void> get settled async {
    while (_running.isNotEmpty) {
      await Future.wait(List.of(_running));
    }
  }

  /// What is running now: each piece leaves the list as it ends, so a
  /// long run of resumes keeps nothing (review 27).
  final _running = <Future<void>>[];

  /// How many pieces of [settled] are still running.
  int get running => _running.length;

  /// Runs [work] beside the app, without waiting for it, kept for
  /// [settled] until it ends. A failure it lets through still reaches
  /// the zone, as an unawaited one did.
  void _beside(Future<void> work) {
    _running.add(work);
    unawaited(work.whenComplete(() => _running.remove(work)));
  }

  /// Fetches closing prices and rates; a run that brought nothing back is
  /// told once, when the ledger needs them (shares held, or an account in
  /// another currency).
  Future<void> refreshMarket() async {
    final market = _market;
    final ledger = _ledger;
    if (market == null || ledger == null) return;
    await market.refresh();
    final wanted = marketWanted(ledger);
    if (market.failed && (wanted.stocks || wanted.rates)) {
      quiet.failed(QuietStep.marketRefresh);
    }
  }

  /// Looks for the winning numbers of the last draw while the book holds an
  /// invoice for it and they are not here yet; one that fails is told on
  /// 發票對獎, where it can be asked for again.
  Future<void> refreshLottery() async {
    final ledger = _ledger;
    if (ledger == null) return;
    if (lottery.wanted(ledger.entries, ledger.today)) await lottery.refresh();
  }

  /// Asks the phone again whether its notices are read, which only its own
  /// settings change, away from the app; and reads the mails that came.
  Future<void> refreshCaptures() async {
    await _notices?.refresh();
    await _mail?.refresh();
  }

  /// What the market's background job fetches while the app is closed:
  /// the exchanges' lists while shares are held, the bank's rates while an
  /// account is kept in another currency (AND-05).
  static ({bool stocks, bool rates}) marketWanted(Ledger ledger) => (
    stocks: ledger.holdings.all.any((h) => h.shares > 0),
    rates: ledger.accounts.all.any((a) => a.foreign),
  );

  /// Tells the market's background job what the ledger needs now, and
  /// stops it when it needs nothing. Done at start and on each leave.
  Future<void> _followMarket() async {
    final cache = _marketCache;
    final ledger = _ledger;
    if (cache == null || ledger == null) return;
    final wanted = marketWanted(ledger);
    try {
      final any = await cache.writeList(
        stocks: wanted.stocks,
        rates: wanted.rates,
      );
      await androidMarketJob(on: any);
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.marketCache, error, stack);
    }
  }

  /// The app was left (AppLifecycle calls this once a leave): the copy
  /// for Android's own backup is kept and the backup left for the
  /// background job. One at a time: a leave while these run starts them
  /// once more after, not beside them, so two never write at once and
  /// the change made in between is still kept. Done when the last is.
  Future<void> left() => _leaving.run();

  late final _leaving = OneAtATime(_prepareOutbox);

  /// Done when the backups kept on leaving are ([left]): a lock while the
  /// app is away waits for them (SEC-08). At most [leavingAtMost], so a
  /// step that never answers (a platform call) cannot keep the ledger open
  /// and the app covered for good (review 133 LOW-1); a backup being
  /// written then is still waited for, by `backupManager.lock` (it is in
  /// that queue), and one started after the lock fails on the closed
  /// store, is noted, and is left again at the next leave.
  Future<void> get leaving async {
    if (await _leaving.doneWithin(leavingAtMost)) return;
    ErrorLog.instance.record(
      ErrorSteps.lock,
      TimeoutException('leaving', leavingAtMost),
      StackTrace.current,
    );
  }

  /// How long a lock waits for the backups kept on leaving ([leaving]).
  static const leavingAtMost = Duration(seconds: 15);

  /// The app came back and the ledger stays open: prices and versions are
  /// looked for again, and what the background job did is noted.
  void resumed() {
    refreshMarket().ignore();
    _beside(refreshLottery());
    _beside(refreshCaptures());
    _beside(checkUpdate());
    if (_ledger != null) {
      collectOutbox();
      _beside(phoneBackup());
      if (_homeWidget case final widget?) _beside(widget.update(again: true));
    }
  }

  /// Takes the weekly backup, then sends one to Google Drive when linked;
  /// a failure is said, not kept quiet. Drive out of reach is tried again
  /// at the next start.
  Future<void> weeklyBackup() async {
    try {
      await backupManager.backUpIfDue();
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.weeklyBackup, error, stack);
      say(BackupWords.weeklyFailed);
    }
    collectOutbox();
    await phoneBackup();
    final drive = this.drive;
    if (drive == null) return;
    try {
      await drive.backUpIfDue();
    } on DriveException catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.driveBackup, error, stack);
      if (error.problem != DriveProblem.offline) {
        say(BackupWords.driveFailed);
      }
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.driveBackup, error, stack);
    }
  }

  /// Writes the backup to the phone's folder when one is due. A failure
  /// is said once a run, not at each return to the app nor at each
  /// unlock; the settings page keeps showing it.
  Future<void> phoneBackup() async {
    final phone = this.phone;
    if (phone == null || await phone.backUpIfDue()) return;
    final problem = phone.problem;
    if (problem == null || run.phoneWarned) return;
    run.phoneWarned = true;
    ErrorLog.instance.record(ErrorSteps.phoneBackup, problem);
    say(BackupWords.phoneFailed);
  }

  /// Looks for a newer version, and offers it at once, with what it
  /// changes; offered once a run, after which it waits in 設定 › 關於.
  Future<void> checkUpdate() async {
    final update = _update;
    final newer = await update?.checkIfDue();
    if (update == null || newer == null) return;
    if (run.offered == newer.build || !update.mayOffer(newer)) return;
    run.offered = newer.build;
    await offerUpdate(update);
  }

  /// When the app is left with changes not in a backup yet, keeps the copy
  /// Android takes to the person's Google account by itself, and leaves
  /// the backup for the background job, so it reaches the phone's folder
  /// and Drive without the app being opened again.
  Future<void> _prepareOutbox() async {
    final ledger = _ledger;
    if (ledger == null) return;
    await _followMarket();
    var settled = true;
    try {
      await ledger.settled;
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.cloudCopy, error, stack);
      run.backupFailed = true;
      settled = false;
    }
    // Android's own backup takes the copy, so a new phone can restore the
    // ledger from the welcome page; it is written with the outbox's
    // backups, from one read of the book (review 144 R144-2).
    final failed = await keepOnLeaving(
      backupManager,
      cloud: android && settled,
      outbox: _outbox,
      // The settings the job is handed are written before it is started.
      beforeOutbox: () => preferences.saved,
    );
    if (failed) run.backupFailed = true;
  }

  /// After a reset of the keys: the backup waiting for the background
  /// job was sealed with the old ones, and goes ([Outbox.empty]); one
  /// written with the new keys since stays.
  Future<void> emptyOutbox() async {
    try {
      await _outbox?.empty(
        current: (file) => sealedWith(
          EncryptedBackupManager.head,
          backupManager.backupEpoch,
          file,
          step: ErrorSteps.outboxEmpty,
        ),
      );
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.outboxEmpty, error, stack);
    }
  }

  /// Notes what the background job delivered while the app was closed.
  void collectOutbox() {
    var failed = run.backupFailed;
    run.backupFailed = false;
    try {
      for (final problem in _outbox?.collect() ?? const <DeliveryFailed>[]) {
        ErrorLog.instance.record(problem.step, problem);
        failed = true;
      }
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.backgroundBackup, error, stack);
      failed = true;
    }
    if (failed) quiet.failed(QuietStep.backgroundBackup);
  }

  void dispose() {
    calendar?.stop();
    notifier?.stop();
    _homeWidget?.stop();
    drive?.dispose();
    phone?.dispose();
    _market?.dispose();
    lottery.dispose();
    _notices?.dispose();
    _mail?.dispose();
    _update?.dispose();
  }
}

/// What [LifecycleServices] remembers for the whole run of the app, not
/// one opening of the ledger: held above every opening (VaultRoot), so a
/// lock after a while away and the unlock that follows start none of it
/// again (review 31). Each of these is meant per run: none is per unlock.
final class ServicesRun {
  ServicesRun(this.quiet);

  /// What ran by itself and failed, told once a run (D84).
  final QuietFailures quiet;

  /// The phone's folder could not be backed up to, and that was said: not
  /// again this run ([LifecycleServices.phoneBackup]).
  var phoneWarned = false;

  /// The newer build offered this run, offered once; then it waits in
  /// 設定 › 關於 ([LifecycleServices.checkUpdate]).
  int? offered;

  /// A backup left on leaving failed: told when the app is back
  /// ([LifecycleServices.collectOutbox]), not while it is away, even when
  /// it locked meanwhile and the ledger was opened again.
  var backupFailed = false;
}
