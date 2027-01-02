import 'dart:async';
import 'dart:io';

import 'package:core/app_core.dart' show untilNextMidnight;
import 'package:flutter/material.dart';
import 'package:vault/backup_security.dart';
import 'package:vault/ledger_vault.dart';

import 'android/scanner_adapter.dart';
import 'app.dart';
import '../features/captures/model/self_booked.dart';
import 'inbox_told.dart';
import 'ledger_session.dart';
import 'lifecycle_services.dart';
import 'services_run.dart';
import 'load_failed_page.dart';
import 'quarantine_notices.dart';
import 'quiet_failures.dart';
import 'reconnected_notice.dart';
import 'recovery_hand_over.dart';
import 'upgrade_held_page.dart';
import '../features/backup/model/hand_over.dart';
import '../features/backup/model/outbox.dart';
import 'android/home_widget_adapter.dart' show androidPinWidget;
import '../core/ledger/persistence/quarantine.dart';

import 'package:design/design_system.dart';

import '../core/diagnostics/error_log.dart';
import '../core/messages/loading_messages.dart';
import '../features/backup/ui/restore_from_backup.dart';
import '../core/ledger/ledger.dart';
import '../features/recurring/ui/held_bookings.dart';
import '../core/platform/restore_sources.dart';
import '../features/lock/ui/lock_screen.dart';
import '../features/lock/ui/views/new_password_view.dart';
import '../features/lock/ui/views/opening.dart';
import '../core/messages/key_failures.dart' show lossOf;
import '../core/messages/key_messages.dart';
import '../core/diagnostics/error_steps.dart';

import 'package:design/dialogs.dart';

import '../core/platform/app_lifecycle.dart';
import '../core/platform/away_clock.dart';
import '../core/platform/errands.dart';
import '../core/navigation/nav.dart' show AppRoute;
import '../core/platform/lock_gate.dart';
import '../core/platform/quick_action.dart';
import '../core/widgets/diagnostics_export.dart';
import '../core/widgets/lock_cover.dart';

import 'shell.dart';
import 'platform.dart';
import '../core/platform/screen_privacy.dart';
import '../features/settings/ui/update_panel.dart';
import 'platform_services.dart';
import 'saved_choices.dart';
import '../core/platform/startup.dart';
import '../core/platform/startup_state.dart';
import '../core/time/app_clock.dart';
import '../core/platform/uptime.dart';

/// Follows [startup] through the one lock gate ([LockGate]): the lock
/// screen until a ledger is open, then the app on that ledger. Every
/// route, sheet and dialog lives in a navigator that belongs to one
/// opening of the ledger and is replaced when it ends, so nothing of a
/// closed ledger stays on screen or in the widget tree; while the gate
/// says the ledger may not be seen, a cover is drawn over everything.
class VaultRoot extends StatefulWidget {
  const VaultRoot({
    super.key,
    required this.startup,
    required this.preferences,
    this.privacy,
    this.quick,
    this.leave,
    this.awayClock,
  });

  final Startup startup;

  /// Hiding the screens from screenshots, on Android.
  final ScreenPrivacy? privacy;
  final SavedChoices preferences;

  /// What a shortcut, the widget or a notification asked for, as the
  /// phone hands it over; the gate takes it from here.
  final ValueNotifier<QuickAction?>? quick;

  /// Puts the app in the background without closing it: Android's back
  /// on the first screen.
  final Future<void> Function()? leave;

  /// How long the app was away; the phone's clocks unless given.
  final AwayClock? awayClock;

  @override
  State<VaultRoot> createState() => _VaultRootState();
}

class _VaultRootState extends State<VaultRoot> with WidgetsBindingObserver {
  late final _gate = LockGate<AppRoute>(
    widget.startup,
    autoLock: () => widget.preferences.lock.autoLock,
    clock: widget.awayClock,
  );

  /// The one owner of leaving and coming back: the gate first, then the
  /// open ledger's session.
  late final _lifecycle = AppLifecycle(_gate);

  /// The opening, begun by the lock screen and ended by the ledger.
  final _opening = OpeningRun();

  /// The navigator of the session now open; a new one for each.
  var _navigator = GlobalKey<NavigatorState>();

  /// The session that navigator belongs to.
  var _generation = 0;

  /// What the services keep for the run; notes said while open.
  late final _run = ServicesRun(
    QuietFailures(
      (note) async => widget.startup.state is Ready && await queueNote(note),
      book: () => widget.startup.bookChanges,
    ),
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _generation = _gate.generation;
    _gate.addListener(_follow);
    widget.quick?.addListener(_asked);
    _asked();
    _hideScreen();
  }

  @override
  void dispose() {
    widget.quick?.removeListener(_asked);
    WidgetsBinding.instance.removeObserver(this);
    _gate
      ..removeListener(_follow)
      ..dispose();
    super.dispose();
  }

  /// A session ended or began: every route of the one before goes.
  void _follow() {
    if (_gate.generation != _generation) {
      _generation = _gate.generation;
      _navigator = GlobalKey<NavigatorState>();
      // A note of the session before (it may name an amount) lives above
      // the navigator, in the app's one messenger: it goes too.
      appMessenger.currentState?.clearSnackBars();
      _run.quiet.dropWaiting();
      _hideScreen();
    }
    setState(() {});
    // The cover is drawn even though the app has just left the screen
    // and frames have stopped: so the last picture the phone holds of
    // the app is the cover, not the ledger.
    if (_gate.covered) WidgetsBinding.instance.scheduleForcedFrame();
  }

  /// Hands the gate what the phone asked for.
  void _asked() {
    final quick = widget.quick;
    final action = quick?.value;
    if (quick == null || action == null) return;
    quick.value = null;
    _gate.ask(action);
  }

  /// Screenshots are kept off whatever is shown while no ledger is open.
  void _hideScreen() {
    final privacy = widget.privacy;
    if (privacy == null) return;
    void kept(Object e, StackTrace s) =>
        ErrorLog.instance.record(ErrorSteps.screenPrivacy, e, s);
    privacy.showing(locked: widget.startup.state is! Ready).catchError(kept);
  }

  /// Leaving and coming back go through [AppLifecycle] only: the gate
  /// covers or locks the ledger before a frame is drawn, then its session.
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) =>
      _lifecycle.changed(state);

  /// What a restore goes on from above: every revision a backup of
  /// this phone's ledger is known delivered or waiting at.
  int _deliveredRevision() =>
      Outbox.deliveredRevision(_files, widget.preferences.backup);
  Directory get _files => widget.startup.directory;

  @override
  Widget build(BuildContext context) {
    final startup = widget.startup;
    return ExpenseApp(
      preferences: widget.preferences.app,
      cover: Platform.isAndroid,
      systemHides: Platform.isAndroid ? androidHidesRecents : null,
      navigatorKey: _navigator,
      frame: (context, child) => LockCover(
        covered: _gate.covered,
        // A lock waits for a reset of the keys under way.
        note: _gate.closing && startup.resettingKeys
            ? KeyWords.resettingKeys
            : null,
        child: child ?? const SizedBox.shrink(),
      ),
      home: ListenableBuilder(
        listenable: startup,
        builder: (context, _) => switch (startup.state) {
          Ready(:final vault) => OpenedLedger(
            key: ObjectKey(vault),
            startup: startup,
            vault: vault,
            privacy: widget.privacy,
            preferences: widget.preferences,
            gate: _gate,
            lifecycle: _lifecycle,
            run: _run,
            opening: _opening,
            leave: widget.leave,
          ),
          Damaged() => DamagedBookPage.of(startup),
          final state => LockScreen(
            key: ValueKey(state.runtimeType),
            startup: startup,
            opening: _opening,
            sources: Platform.isAndroid
                ? RestoreSources(
                    pickFile: androidPickBackup,
                    drive: androidDrive,
                    cacheDirectory: androidCacheDirectory,
                    deliveredRevision: _deliveredRevision,
                  )
                : RestoreSources(deliveredRevision: _deliveredRevision),
            diagnostics: Platform.isAndroid
                ? textHandOver(startup.directory, androidExportFile)
                : null,
          ),
        },
      ),
    );
  }
}

/// The app on an unlocked [vault]: it loads the book, then shows it. A
/// ledger just created shows its recovery code first.
class OpenedLedger extends StatefulWidget {
  const OpenedLedger({
    super.key,
    required this.startup,
    required this.vault,
    required this.preferences,
    required this.gate,
    required this.lifecycle,
    required this.run,
    required this.opening,
    this.privacy,
    this.leave,
  });

  final Startup startup;
  final OpenVault vault;
  final ScreenPrivacy? privacy;
  final SavedChoices preferences;

  /// The lock gate this opening of the ledger sits behind.
  final LockGate<AppRoute> gate;

  /// Tells this opening of the ledger when the app leaves and comes back.
  final AppLifecycle lifecycle;

  /// What the services remember for the whole run of the app.
  final ServicesRun run;

  /// Played to its end before the book is shown or anything is told.
  final OpeningRun opening;

  /// Puts the app in the background without closing it.
  final Future<void> Function()? leave;

  @override
  State<OpenedLedger> createState() => _OpenedLedgerState();
}

class _OpenedLedgerState extends State<OpenedLedger>
    implements LifecycleSession {
  /// A ledger just started on this phone: the app shows its tour.
  late final _fresh = widget.startup.takeFresh();

  /// What runs beside the ledger: prices, backups, the calendar,
  /// notifications, the widget, updates and the lock when away.
  late final _services = LifecycleServices(
    startup: widget.startup,
    vault: widget.vault,
    preferences: widget.preferences,
    android: Platform.isAndroid,
    say: (note) {
      if (mounted) showNote(context, note);
    },
    tellBooked: _tellSelfBooked,
    offerUpdate: (update) async {
      if (mounted) await showUpdatePanel(context, update);
    },
    run: widget.run,
    still: () => _writable,
  );

  /// Opening the book: load, inbox, health check, what is due.
  late final _session = LedgerSession.over(
    _services.dataSource,
    failed: (step) => _services.quiet.failed(step),
    take: _services.captures.take,
    inbox: Platform.isAndroid
        ? () async {
            final inbox = await LedgerInbox.open(
              widget.startup.directory,
              widget.vault.keys,
            );
            return (read: inbox.read, remove: inbox.remove);
          }
        : null,
  );

  late Future<Ledger> _ledger = _open();

  /// Holds the opening while the copy before an upgrade cannot be kept;
  /// its page shows meanwhile.
  late final _hold = UpgradeHold()
    ..addListener(() {
      if (mounted) setState(() {});
    });

  Future<Ledger> _open() async {
    final start = await widget.startup.readingBook(
      _hold.prepare(_session.prepare).then((_) => _session.open()),
    );
    await _services.start(start.ledger);
    // Rows set aside are told: newer ones once a set, others always.
    final tell = await QuarantineNotices(widget.startup.folder.quarantineTold)
        .toTell(start.quarantined);
    _afterFrame(() {
      if (start.inbox case final inbox?) {
        tellInbox(context, start.ledger, inbox);
      }
      _tellBooked(start.ledger, start.booked, start.held);
      _tellSelfBooked(start.selfBooked);
      unawaited(tellReconnected(context, start.ledger, start.reconnected));
      if (tell.isNotEmpty) {
        unawaited(_tellQuarantined(tell, all: start.quarantined));
      }
    });
    return start.ledger;
  }

  /// Opens the book again, after it could not be opened.
  void _retry() => setState(() => _ledger = _open());

  /// Hands the person the diagnostics of this opening: the rows set
  /// aside, or what kept the book shut, with no amount, note or name.
  Future<void> _exportReport({
    List<QuarantinedRow> rows = const [],
    Object? failure,
  }) => exportDiagnostics(
    context,
    _services.backupManager.exportFile,
    rows: rows,
    failure: failure,
  );

  /// Tells how many rows were set aside ([rows]), with a way to report
  /// them (every row set aside, [all]), to restore a backup, or to go on
  /// with the rest of the book.
  Future<void> _tellQuarantined(
    List<QuarantinedRow> rows, {
    required List<QuarantinedRow> all,
  }) async {
    final restore = await showQuarantineNotice(
      context,
      rows,
      onExport: () => unawaited(_exportReport(rows: all)),
    );
    if (restore && mounted) {
      await restoreFromBackup(context, _services.backupManager);
    }
  }

  /// From a book that could not be opened, to the lock screen's restore:
  /// a copy of this ledger is kept first when it can be, and the restore
  /// is offered all the same when it cannot.
  Future<void> _restoreAfterFailure() async {
    try {
      // Exception to undo rule: no book opened; the lock screen asks.
      await _services.backupManager.restoreAnother();
    } on Object catch (error, stack) {
      ErrorLog.instance.record(loadFailedRestore, error, stack);
      widget.startup.lockToRestore();
    }
  }

  /// Fires at the next local midnight, so a screen left open moves on to
  /// the new day and what falls due on it is booked, as on coming back;
  /// set again each time it fires and when the app
  /// returns.
  Timer? _midnight;

  void _watchMidnight(Ledger ledger) {
    _midnight?.cancel();
    _midnight = Timer(untilNextMidnight(AppClock.now()), () {
      // As on coming back: the day turns and what falls due is booked.
      if (mounted) returned();
    });
  }

  /// Runs [then] after a frame, and after the opening: a dialog is not
  /// laid over it.
  void _afterFrame(VoidCallback then) => widget.opening.whenPlayed(
    () => WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) then();
    }),
  );

  /// What the automatic booking did and left, told once.
  late final _held = HeldBookings(notice: _notice);
  void _tellBooked(Ledger l, int booked, List<HeldBooking> held) => unawaited(
    _held.tell(context, l.recurringCommands, booked, held, today: l.today),
  );

  /// What 刷卡自動入帳 booked, of the inbox or the mail.
  void _tellSelfBooked(SelfBooked? booked) {
    if (booked != null && mounted) tellSelfBooked(context, booked);
  }

  Future<void> _notice(String title, String text) => tell(context, title, text);

  /// How the gate locks this opening: the backups kept on leaving, then
  /// what is being written, are kept first.
  Future<void> _lock() async {
    await _services.leaving;
    await _services.backupManager.lock();
  }

  @override
  void initState() {
    super.initState();
    widget.lifecycle.attach(this);
    widget.gate.attach(_lock);
    _ledger.then((ledger) {
      if (mounted) _watchMidnight(ledger);
    }).ignore();
    final code = widget.startup.takeRecoveryCode();
    final reset = widget.startup.takeKeysReset();
    // A reset of the keys the ledger locked during, that failed: the
    // screen that asked is gone, so it is said here.
    final undone = widget.startup.takeResetUndone();
    // Of a backup restored, what was damaged.
    final loss = widget.startup.takeRestoreLoss();
    _afterFrame(() {
      if (loss != null) {
        unawaited(_notice(KeyWords.restoredInPart, lossOf(loss)));
      }
      if (undone) unawaited(_notice(KeyWords.reset, KeyWords.resetUndone));
      if (code == null) return;
      unawaited(
        giveRecoveryCode(
          context,
          code: code,
          reset: reset,
          startup: widget.startup,
          services: _services,
          still: () => _writable,
        ),
      );
    });
  }

  @override
  void dispose() {
    _midnight?.cancel();
    widget.gate.detach(_lock);
    widget.lifecycle.detach(this);
    _services.dispose();
    super.dispose();
  }

  /// Whether this opening of the ledger is still the open one and not
  /// being closed: only then is anything written to it. Nor while its
  /// keys are reset: the book is being copied into the one that goes on,
  /// which a booking now would miss, and its store refuses it;
  /// the new book books what fell due as it opens.
  bool get _writable =>
      mounted &&
      !widget.gate.closing &&
      !widget.startup.resettingKeys &&
      widget.startup.isOpen(widget.vault);

  /// Going away leaves the backups (AppLifecycle calls this once a leave).
  @override
  void leave() => unawaited(_services.left());

  /// Back with the ledger still open (the gate decided first): once the
  /// book is open, and only while it stays open, applies what was
  /// confirmed on a notification, books what fell due meanwhile and looks
  /// for prices and versions again; the phone's uptime read first, as it
  /// may have slept (the trash's days).
  @override
  void returned() {
    _ledger.then((ledger) async {
      await AppUptime.read();
      if (!_writable) return;
      ledger.checkDay();
      _watchMidnight(ledger);
      final back = await _session.resume(ledger);
      if (back.inbox case final inbox? when mounted) {
        tellInbox(context, ledger, inbox);
      }
      if (mounted) _tellBooked(ledger, back.booked, back.held);
      _tellSelfBooked(back.selfBooked);
      if (_writable) _services.resumed();
    }).ignore();
  }

  @override
  Widget build(BuildContext context) {
    final startup = widget.startup;
    // Opened by the recovery code: a new password before anything else.
    if (startup.needsNewPassword) {
      return NewPasswordView(
        onSet: startup.setNewPassword,
        onNoPassword: startup.openWithoutPassword,
      );
    }
    return AfterOpening(run: widget.opening, builder: _book);
  }

  Widget _book(BuildContext context) => FutureBuilder(
    future: _ledger,
    builder: (context, snapshot) {
      final ledger = snapshot.data;
      if (_hold.held case final held? when ledger == null) {
        return UpgradeHeldPage(
          failure: held,
          onRetry: () => _hold.choose(withoutBackup: false),
          onExport: () => _exportReport(failure: held.error),
          onWithoutBackup: () => _hold.choose(withoutBackup: true),
        );
      }
      if (snapshot.hasError) {
        final error = snapshot.error!;
        return LoadFailedPage(
          onRetry: _retry,
          onRestore: _restoreAfterFailure,
          onExport: () => _exportReport(failure: error),
        );
      }
      if (ledger == null) {
        return const Scaffold(body: LoadingState());
      }
      return AppShell(
        ledger: ledger,
        tour: _fresh,
        services: PlatformServices(
          modules: _services.modules,
          backupManager: _services.backupManager,
          calendar: _services.calendar,
          privacy: widget.privacy,
          preferences: widget.preferences,
          notifier: _services.notifier,
          // Through the gate: an action reaches the screens only while
          // the ledger is open and in front.
          quick: widget.gate.quick,
          receipts: _services.receipts,
          drive: _services.drive,
          phone: _services.phone,
          market: _services.market,
          lottery: _services.lottery,
          rates: _services.rates,
          captures: _services.captures.sources,
          update: _services.update,
          // The camera is a trip the app sends the person on.
          scanQr: Platform.isAndroid
              ? ({preparing}) =>
                    Errands.run(() => androidScanQr(preparing: preparing))
              : null,
          pinWidget: Platform.isAndroid ? androidPinWidget : null,
          onPlace: (page) => widget.gate.place = page,
          takeReturn: widget.gate.takeReturn,
          leave: widget.leave,
        ),
      );
    },
  );
}
