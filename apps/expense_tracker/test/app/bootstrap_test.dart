// Real encrypted files and key derivation: tagged so a quick loop may
// leave it out (`--exclude-tags timing,io`); CI runs it.
@Tags(['io'])
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:expense_tracker/src/app/bootstrap.dart';
import 'package:expense_tracker/src/app/load_failed_page.dart';
import 'package:expense_tracker/src/app/settings_page.dart';
import 'package:core/app_core.dart';
import 'package:core/foundation_values.dart';
import 'package:expense_tracker/src/app/shell.dart';
import 'package:expense_tracker/src/core/diagnostics/error_log.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/codec/record_json.dart';
import 'package:expense_tracker/src/core/messages/key_messages.dart';
import 'package:expense_tracker/src/core/time/app_clock.dart';
import 'package:design/feedback.dart';
import 'package:design/keys.dart';
import 'package:expense_tracker/src/core/navigation/nav.dart';
import 'package:expense_tracker/src/core/platform/away_clock.dart';
import 'package:expense_tracker/src/app/saved_choices.dart';
import 'package:expense_tracker/src/core/platform/preference_choices.dart';
import 'package:expense_tracker/src/core/platform/quick_action.dart';
import 'package:expense_tracker/src/core/platform/screen_privacy.dart';
import 'package:expense_tracker/src/core/platform/startup.dart';
import 'package:expense_tracker/src/core/platform/startup_state.dart';
import 'package:expense_tracker/src/features/entries/forms/composer.dart';
import 'package:expense_tracker/src/features/entries/forms/composer_state.dart';
import 'package:expense_tracker/src/features/lock/ui/lock_screen.dart';
import 'package:expense_tracker/src/features/lock/ui/views/opening.dart';
import 'package:flutter/material.dart';
import 'package:expense_tracker/src/core/ledger/persistence/book_migrations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault/backup_security.dart';
import 'package:vault/ledger_vault.dart';

import '../core/platform/startup_gate.dart' show PromptedKey;
import '../support/compose_sheet.dart' show pressPad;
import '../support/places.dart' show go;

const _password = 'correct horse battery';

/// The whole app behind its one lock gate, on a real encrypted ledger:
/// what is on screen when the ledger locks, the path
/// a shortcut, the widget or a notification takes, the cover while away,
/// screenshots, and a restore given up.
void main() {
  late Directory directory;
  late Startup startup;
  late SavedChoices preferences;

  /// Time that only runs forward, as the away clock reads it.
  late Duration running;

  /// The app started on what [directory] holds.
  void startAgain({DeviceUnlock? device}) => startup = Startup(
    LedgerVault(
      directory,
      codec: KeyringCodec(kdf: PasswordKdf.insecureForTests),
    ),
    device: device,
  );

  setUp(() {
    directory = Directory.systemTemp.createTempSync('gate-');
    startAgain();
    preferences = SavedChoices();
    running = Duration.zero;
  });

  tearDown(() {
    if (startup.state is Ready) startup.lock();
    directory.deleteSync(recursive: true);
  });

  /// Lets real work (files, key derivation, the book loading) finish:
  /// polled until [done] holds and no longer, then the
  /// screen given its moment to draw what came of it. The made-up clock
  /// moves on a millisecond at each poll: a lock as the app leaves runs
  /// on a timer of it, which a poll that never moved it left waiting the
  /// whole 4 s, its condition never met.
  ///
  /// What is waited for must come: after 30 s of real time the test fails
  /// saying so, rather than going on as if it had.
  Future<void> until(WidgetTester tester, bool Function() done) async {
    final waited = Stopwatch()..start();
    while (!done()) {
      if (waited.elapsed > const Duration(seconds: 30)) {
        fail('waited ${waited.elapsed} for what never came');
      }
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump(const Duration(milliseconds: 1));
    }
    await tester.pump(const Duration(milliseconds: 300));
  }

  bool shown(Finder finder) => finder.evaluate().isNotEmpty;

  /// Until the open ledger runs no write of its own on a worker (the
  /// opening's work, finished by pumping): a reset of the keys started
  /// on the real event loop would wait for it there, where nothing pumps.
  Future<void> untilStoreFree(WidgetTester tester) =>
      until(tester, () => !(startup.state as Ready).vault.store.busyApart);

  Future<void> untilBook(WidgetTester tester) =>
      until(tester, () => shown(find.byType(AppShell)));

  Future<void> root(
    WidgetTester tester, {
    ValueNotifier<QuickAction?>? quick,
    ScreenPrivacy? privacy,
    Future<void> Function()? leave,
    bool opening = false,
  }) async {
    // Played already, but where it is looked at: the made-up clock hardly
    // moves while real work is waited for, and the opening with it.
    if (!opening) startup.takeOpening();
    tester.view.physicalSize = const Size(400, 2600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      VaultRoot(
        startup: startup,
        preferences: preferences,
        quick: quick,
        privacy: privacy,
        leave: leave,
        awayClock: AwayClock(running: () => running),
      ),
    );
    await tester.pump();
  }

  /// A ledger with a password, open; its recovery code already seen, so
  /// no dialog of it is in the way.
  Future<void> setUpLedger(WidgetTester tester) async {
    final code = (await tester.runAsync(() => startup.setUp(_password)))!;
    startup.takeRecoveryCode();
    await tester.runAsync(() => startup.recoverySeen(code));
  }

  Future<void> unlock(WidgetTester tester) async {
    await tester.runAsync(() => startup.unlockWithPassword(_password));
    await untilBook(tester);
  }

  void lifecycle(WidgetTester tester, AppLifecycleState state) =>
      tester.binding.handleAppLifecycleStateChanged(state);

  /// Leaves the app as the phone does, stays away [time], and comes back.
  Future<void> awayFor(WidgetTester tester, Duration time) async {
    lifecycle(tester, AppLifecycleState.inactive);
    lifecycle(tester, AppLifecycleState.hidden);
    lifecycle(tester, AppLifecycleState.paused);
    await tester.pump();
    running += time;
    lifecycle(tester, AppLifecycleState.hidden);
    lifecycle(tester, AppLifecycleState.inactive);
    lifecycle(tester, AppLifecycleState.resumed);
    await tester.pump();
  }

  const sheetWords = '帳務內容：台新銀行 385,400';
  const pageWords = '全螢幕頁：郵局儲蓄 320,000';
  const dialogWords = '對話框：停車場 40';
  const noteWords = '提示：已記下 7-ELEVEN 45';

  /// How much of the opening is drawn.
  double drawn(WidgetTester tester) =>
      tester.widget<OpeningMark>(find.byType(OpeningMark)).t;

  testWidgets('a ledger open before the opening ends waits for it: it plays '
      'on from where it was, and then the book comes', (tester) async {
    await tester.runAsync(startup.setUpWithoutPassword);
    startup.lock();
    startAgain();
    await root(tester, opening: true);
    await tester.pump(const Duration(milliseconds: 500));
    expect(drawn(tester), closeTo(500 / 1400, 0.02));
    await until(tester, () => startup.state is Ready);
    // The recovery code's dialog, and the book, are not laid over it.
    final before = drawn(tester);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 500)),
    );
    await tester.pump(const Duration(milliseconds: 100));
    expect(before, inInclusiveRange(0.5, 0.9));
    expect(drawn(tester), closeTo(before + 100 / 1400, 0.02));
    expect(find.byType(AppShell), findsNothing);
    expect(find.byType(Dialog), findsNothing);
    await tester.pump(const Duration(milliseconds: 1400));
    expect(drawn(tester), 1);
    await untilBook(tester);
    await tester.pumpAndSettle();
    expect(find.byType(OpeningMark), findsNothing);
    expect(find.byType(AppShell), findsOneWidget);
  });

  testWidgets('an opening cut short by a lock is not gone on with after it', (
    tester,
  ) async {
    await setUpLedger(tester);
    startup.lock();
    startAgain();
    await root(tester, opening: true);
    await tester.runAsync(() => startup.unlockWithPassword(_password));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(drawn(tester), greaterThan(0));
    startup.lock();
    await tester.pump();
    expect(find.byType(OpeningMark), findsNothing);
    expect(find.text('忘記密碼？'), findsOneWidget);
    await tester.runAsync(() => startup.unlockWithPassword(_password));
    await tester.pump();
    expect(find.byType(OpeningMark), findsNothing);
    await untilBook(tester);
  });

  testWidgets('locking leaves nothing of the ledger on screen or in the '
      'tree: a sheet, a pushed page, a dialog and a note all go', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await setUpLedger(tester);
    await root(tester);
    await untilBook(tester);
    final context = tester.element(find.byType(AppShell));
    unawaited(
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => const Scaffold(body: Text(pageWords)),
        ),
      ),
    );
    await tester.pumpAndSettle();
    final over = tester.element(find.text(pageWords));
    unawaited(showSheet<void>(over, (_) => const Text(sheetWords)));
    await tester.pumpAndSettle();
    unawaited(
      showDialog<void>(
        context: tester.element(find.text(sheetWords)),
        builder: (_) => const AlertDialog(content: Text(dialogWords)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(pageWords, skipOffstage: false), findsOneWidget);
    expect(find.text(sheetWords), findsOneWidget);
    expect(find.text(dialogWords), findsOneWidget);
    expect(showNoteAnywhere(noteWords), isTrue);
    await tester.pump();
    expect(find.text(noteWords), findsOneWidget);

    startup.lock();
    await tester.pump();
    for (final words in [pageWords, sheetWords, dialogWords, noteWords]) {
      expect(find.text(words, skipOffstage: false), findsNothing);
      expect(find.semantics.byLabel(words), findsNothing);
    }
    expect(find.byType(AppShell, skipOffstage: false), findsNothing);
    expect(find.byType(LockScreen), findsOneWidget);
    // And still nothing once every animation has run out.
    await tester.pumpAndSettle();
    expect(find.text(sheetWords, skipOffstage: false), findsNothing);
    expect(find.text(noteWords, skipOffstage: false), findsNothing);
    expect(find.byType(AppShell, skipOffstage: false), findsNothing);
    semantics.dispose();
  });

  testWidgets('the lock screen can still open sheets of its own, and '
      'unlocking takes them away', (tester) async {
    await setUpLedger(tester);
    startup.lock();
    await root(tester);
    final context = tester.element(find.byType(LockScreen));
    unawaited(showSheet<void>(context, (_) => const Text(sheetWords)));
    await tester.pumpAndSettle();
    expect(find.text(sheetWords), findsOneWidget);
    await unlock(tester);
    expect(find.text(sheetWords, skipOffstage: false), findsNothing);
    expect(find.byType(AppShell), findsOneWidget);
  });

  group('ways in', () {
    testWidgets('a widget or notification tap on a locked ledger shows the '
        'lock screen only; after unlocking, the form asked for opens', (
      tester,
    ) async {
      await setUpLedger(tester);
      startup.lock();
      final quick = ValueNotifier<QuickAction?>(QuickAction.expense);
      addTearDown(quick.dispose);
      await root(tester, quick: quick);
      await tester.pump(const Duration(seconds: 1));
      expect(quick.value, isNull, reason: 'the gate took it');
      expect(find.byType(LockScreen), findsOneWidget);
      expect(find.byKey(Keys.save), findsNothing, reason: 'no composer');
      expect(find.byType(AppShell), findsNothing, reason: 'no balances');

      await unlock(tester);
      await tester.pumpAndSettle();
      expect(find.byKey(Keys.save), findsOneWidget, reason: 'not lost');
    });

    testWidgets('a tap that arrives as the app comes back too late opens '
        'nothing over the lock, and the form opens after unlocking', (
      tester,
    ) async {
      await setUpLedger(tester);
      final quick = ValueNotifier<QuickAction?>(null);
      addTearDown(quick.dispose);
      await root(tester, quick: quick);
      await untilBook(tester);

      lifecycle(tester, AppLifecycleState.inactive);
      lifecycle(tester, AppLifecycleState.hidden);
      lifecycle(tester, AppLifecycleState.paused);
      await tester.pump();
      running += const Duration(minutes: 5);
      // The phone hands the action over before the app is in front.
      quick.value = QuickAction.income;
      await tester.pump();
      expect(find.byKey(Keys.save), findsNothing);
      lifecycle(tester, AppLifecycleState.hidden);
      lifecycle(tester, AppLifecycleState.inactive);
      lifecycle(tester, AppLifecycleState.resumed);
      await tester.pump();
      expect(find.byKey(Keys.save), findsNothing);
      await until(tester, () => startup.state is Locked);
      expect(find.byType(LockScreen), findsOneWidget);
      expect(find.byKey(Keys.save), findsNothing);
      expect(find.byType(AppShell, skipOffstage: false), findsNothing);

      await unlock(tester);
      await tester.pumpAndSettle();
      expect(find.byKey(Keys.save), findsOneWidget);
    });

    testWidgets('with the ledger open and in front the form opens at once', (
      tester,
    ) async {
      await setUpLedger(tester);
      final quick = ValueNotifier<QuickAction?>(null);
      addTearDown(quick.dispose);
      await root(tester, quick: quick);
      await untilBook(tester);
      quick.value = QuickAction.expense;
      await tester.pumpAndSettle();
      expect(find.byKey(Keys.save), findsOneWidget);
    });
  });

  group('a screen left open over midnight', () {
    // 2026-10-31 23:59 UTC (this clock stands in UTC): two minutes on is
    // 11-01, another month.
    late FixedClock clock;
    setUp(() {
      clock = FixedClock(UtcInstant(DateTime.utc(2026, 10, 31, 23, 59)));
      AppClock.use(clock);
    });
    tearDown(AppClock.reset);

    testWidgets('moves on to the new day by itself: the month it shows is '
        'then named, no longer 本月', (tester) async {
      await setUpLedger(tester);
      await root(tester);
      await untilBook(tester);
      final ledger = tester.widget<AppShell>(find.byType(AppShell)).ledger;
      expect(ledger.today, DateTime.utc(2026, 10, 31));
      expect(find.text('本月結餘'), findsOneWidget);
      clock.advance(const Duration(minutes: 2));
      await tester.pump(const Duration(minutes: 2));
      await tester.pump();
      expect(ledger.today, DateTime.utc(2026, 11, 1));
      expect(find.text('10 月結餘'), findsOneWidget);
      expect(find.text('本月結餘'), findsNothing);
    });
  });

  group('coming back with an item due', () {
    // 2026-11-04 23:58 UTC (this clock stands in UTC); three minutes away
    // makes it 11-05 00:01, the day the item falls due.
    late FixedClock clock;
    setUp(() {
      clock = FixedClock(UtcInstant(DateTime.utc(2026, 11, 4, 23, 58)));
      AppClock.use(clock);
    });
    tearDown(AppClock.reset);

    /// The open book, given an item that books itself on the 5th from
    /// 2026-11-05.
    Ledger bookWithRent(WidgetTester tester) {
      final ledger = tester.widget<AppShell>(find.byType(AppShell)).ledger;
      ledger.recurringCommands.saveRecurring(
        Recurring(
          id: 'rent',
          name: '房租',
          amount: 500,
          day: 5,
          account: ledger.accounts.all.first.id,
          category: '居家生活',
          auto: true,
          start: DateTime.utc(2026, 11, 5),
        ),
      );
      return ledger;
    }

    int booked(Ledger ledger) =>
        ledger.entries.all.where((e) => e.recurring == 'rent').length;

    testWidgets('back within the time, what fell due meanwhile is booked '
        'once', (tester) async {
      await setUpLedger(tester);
      await root(tester);
      await untilBook(tester);
      final ledger = bookWithRent(tester);
      expect(booked(ledger), 0);
      clock.advance(const Duration(minutes: 3));
      await awayFor(tester, const Duration(minutes: 3));
      await until(tester, () => booked(ledger) > 0);
      expect(startup.state, isA<Ready>());
      expect(booked(ledger), 1);
    });

    testWidgets('left open over midnight, the day due is '
        'booked by itself', (tester) async {
      await setUpLedger(tester);
      await root(tester);
      await untilBook(tester);
      final ledger = bookWithRent(tester);
      expect(booked(ledger), 0);
      // Midnight comes two minutes on, with the app in front all along.
      clock.advance(const Duration(minutes: 3));
      await tester.pump(const Duration(minutes: 3));
      await until(tester, () => booked(ledger) > 0);
      expect(ledger.today, DateTime.utc(2026, 11, 5));
      expect(startup.state, isA<Ready>());
      expect(booked(ledger), 1);
    });

    testWidgets('a lock that is done before the app is resumed never lets '
        'it be written to the closed ledger', (tester) async {
      await setUpLedger(tester);
      await root(tester);
      await untilBook(tester);
      bookWithRent(tester);
      await tester.runAsync(() => pumpEventQueue());
      final before = ErrorLog.instance.entries.length;
      lifecycle(tester, AppLifecycleState.inactive);
      lifecycle(tester, AppLifecycleState.hidden);
      lifecycle(tester, AppLifecycleState.paused);
      await tester.pump();
      running += const Duration(minutes: 5);
      clock.advance(const Duration(minutes: 5));
      lifecycle(tester, AppLifecycleState.hidden);
      lifecycle(tester, AppLifecycleState.inactive);
      // The lock finishes between inactive and resumed, before a frame:
      // the ledger's screens are still in the tree, its store closed.
      final waited = Stopwatch()..start();
      while (startup.state is! Locked &&
          waited.elapsed < const Duration(seconds: 30)) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
      }
      expect(startup.state, isA<Locked>());
      lifecycle(tester, AppLifecycleState.resumed);
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 200)),
      );
      await tester.pump();
      // Before the fix: 寫入帳本: DataSourceException(Bad state: Store is
      // closed.), the booking kept only in memory.
      expect(
        ErrorLog.instance.entries.take(
          ErrorLog.instance.entries.length - before,
        ),
        isEmpty,
      );
      expect(find.byType(LockScreen), findsOneWidget);

      // Unlocked again, the item is booked once, on the open ledger.
      await unlock(tester);
      final ledger = tester.widget<AppShell>(find.byType(AppShell)).ledger;
      expect(booked(ledger), 1);
    });

    // What was booked on the book being copied for new
    // keys, after the copy read it, was lost with the old store; with
    // it, a confirmation the inbox let go.
    for (final midnight in [false, true]) {
      testWidgets(
        'while the keys are reset, ${midnight ? 'midnight' : 'coming '
                  'back'} books nothing on the book being copied; the new book '
        'books it once',
        (tester) async {
          await setUpLedger(tester);
          await root(tester);
          await untilBook(tester);
          final old = bookWithRent(tester);
          // The book's own backup at opening done first: it reads the
          // store the reset closes.
          final backups = Directory('${directory.path}/backups');
          await until(
            tester,
            () => backups.existsSync() && backups.listSync().isNotEmpty,
          );
          await untilStoreFree(tester);
          final before = ErrorLog.instance.entries.length;
          // Started on the real event loop, which runs only within
          // runAsync: held there meanwhile.
          late Future<void> resetting;
          await tester.runAsync(() async {
            resetting = startup.resetKeys(password: _password);
          });
          expect(startup.resettingKeys, isTrue);
          clock.advance(const Duration(minutes: 3));
          if (midnight) {
            await tester.pump(const Duration(minutes: 3));
          } else {
            await awayFor(tester, const Duration(minutes: 3));
          }
          for (var i = 0; i < 5; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          expect(startup.resettingKeys, isTrue);
          expect(booked(old), 0);

          await tester.runAsync(() => resetting);
          startup.takeRecoveryCode();
          await untilBook(tester);
          // The new book loads on workers: given time for it.
          for (var i = 0; i < 3 && !shown(find.byType(AppShell)); i++) {
            await untilBook(tester);
          }
          final ledger = tester.widget<AppShell>(find.byType(AppShell)).ledger;
          expect(ledger, isNot(same(old)));
          await until(tester, () => booked(ledger) > 0);
          expect(booked(ledger), 1);
          expect(
            ErrorLog.instance.entries.take(
              ErrorLog.instance.entries.length - before,
            ),
            isEmpty,
          );
        },
      );
    }
  });

  group('away', () {
    testWidgets('off the screen the ledger is covered at once; back within '
        'the time it shows again as it was', (tester) async {
      await setUpLedger(tester);
      await root(tester);
      await untilBook(tester);
      await tester.tap(find.byKey(Keys.tab('帳戶')));
      await tester.pumpAndSettle();
      final shell = tester.state(find.byType(AppShell));

      lifecycle(tester, AppLifecycleState.inactive);
      await tester.pump();
      expect(
        find.byKey(Keys.lockCover),
        findsNothing,
        reason: 'still in front',
      );
      lifecycle(tester, AppLifecycleState.hidden);
      await tester.pump();
      expect(find.byKey(Keys.lockCover), findsOneWidget);
      lifecycle(tester, AppLifecycleState.paused);
      running += const Duration(minutes: 4, seconds: 59);
      lifecycle(tester, AppLifecycleState.hidden);
      lifecycle(tester, AppLifecycleState.inactive);
      await tester.pump();
      expect(find.byKey(Keys.lockCover), findsNothing);
      lifecycle(tester, AppLifecycleState.resumed);
      await tester.pump();
      expect(startup.state, isA<Ready>());
      expect(tester.state(find.byType(AppShell)), same(shell));
    });

    testWidgets('back after the time, the ledger is never drawn again: the '
        'cover stays until the lock screen takes its place', (tester) async {
      await setUpLedger(tester);
      await root(tester);
      await untilBook(tester);
      lifecycle(tester, AppLifecycleState.inactive);
      lifecycle(tester, AppLifecycleState.hidden);
      lifecycle(tester, AppLifecycleState.paused);
      await tester.pump();
      running += const Duration(minutes: 5);
      lifecycle(tester, AppLifecycleState.hidden);
      lifecycle(tester, AppLifecycleState.inactive);
      // Decided as the app comes back, before a frame is drawn.
      await tester.pump();
      expect(
        shown(find.byKey(Keys.lockCover)) || shown(find.byType(LockScreen)),
        isTrue,
      );
      lifecycle(tester, AppLifecycleState.resumed);
      await until(tester, () => startup.state is Locked);
      expect(find.byType(LockScreen), findsOneWidget);
      expect(find.byKey(Keys.lockCover), findsNothing);
      expect(find.byType(AppShell, skipOffstage: false), findsNothing);
    });

    testWidgets('the time is the person\'s choice: with 立即 any trip away '
        'locks, with 不自動上鎖 none does', (tester) async {
      await setUpLedger(tester);
      await root(tester);
      await untilBook(tester);
      preferences.lock.update(autoLock: AutoLock.never);
      await awayFor(tester, const Duration(days: 2));
      expect(startup.state, isA<Ready>());
      expect(find.byType(AppShell), findsOneWidget);

      preferences.lock.update(autoLock: AutoLock.immediately);
      await awayFor(tester, Duration.zero);
      await until(tester, () => startup.state is Locked);
      expect(startup.state, isA<Locked>());
      expect(find.byType(LockScreen), findsOneWidget);
    });

    testWidgets('with 立即 the ledger closes as the app leaves, while it is '
        'still away, and nothing goes wrong on the way', (tester) async {
      await setUpLedger(tester);
      await root(tester);
      await untilBook(tester);
      preferences.lock.update(autoLock: AutoLock.immediately);
      final before = ErrorLog.instance.entries.length;
      lifecycle(tester, AppLifecycleState.inactive);
      lifecycle(tester, AppLifecycleState.hidden);
      lifecycle(tester, AppLifecycleState.paused);
      // Never back: before the fix the key stayed in memory until then.
      await until(tester, () => startup.state is Locked);
      expect(startup.state, isA<Locked>());
      expect(
        ErrorLog.instance.entries.take(
          ErrorLog.instance.entries.length - before,
        ),
        isEmpty,
      );
      lifecycle(tester, AppLifecycleState.hidden);
      lifecycle(tester, AppLifecycleState.inactive);
      lifecycle(tester, AppLifecycleState.resumed);
      await tester.pump();
      expect(find.byType(LockScreen), findsOneWidget);
    });

    testWidgets('locked while away, the fingerprint is asked for once the '
        'app is back, not before, and opens the ledger', (tester) async {
      final key = PromptedKey();
      startAgain(device: DeviceUnlock('phone', key));
      await setUpLedger(tester);
      await root(tester);
      await untilBook(tester);
      preferences.lock.update(autoLock: AutoLock.oneMinute);
      final prompts = key.prompts;
      lifecycle(tester, AppLifecycleState.inactive);
      lifecycle(tester, AppLifecycleState.hidden);
      lifecycle(tester, AppLifecycleState.paused);
      await tester.pump(const Duration(seconds: 61));
      await until(tester, () => startup.state is Locked);
      // Drawn while away, as on a phone, where the cover's own frame comes
      // only once the ledger has closed.
      tester.binding.scheduleForcedFrame();
      await tester.pump();
      expect(shown(find.byType(LockScreen)), isTrue);
      // Time enough for a prompt asked for now to show, files read first.
      for (var i = 0; i < 10; i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      expect(key.prompts, prompts, reason: 'the phone would never answer');
      lifecycle(tester, AppLifecycleState.hidden);
      lifecycle(tester, AppLifecycleState.inactive);
      expect(key.prompts, prompts);
      lifecycle(tester, AppLifecycleState.resumed);
      await untilBook(tester);
      expect(key.prompts, prompts + 1);
      expect(startup.state, isA<Ready>());
    });

    for (final (how, whileAway) in [
      ('by its timer, still away', true),
      ('only as it comes back, the phone having held it still', false),
    ]) {
      testWidgets('what is half written in 記一筆 is there again after the '
          'ledger locked $how', (tester) async {
        await setUpLedger(tester);
        await root(tester);
        await untilBook(tester);
        await tester.tap(find.byTooltip('記一筆'));
        await tester.pumpAndSettle();
        await pressPad(tester, '7 7');
        final before = ErrorLog.instance.entries.length;
        lifecycle(tester, AppLifecycleState.inactive);
        lifecycle(tester, AppLifecycleState.hidden);
        lifecycle(tester, AppLifecycleState.paused);
        await tester.pump();
        if (whileAway) {
          await tester.pump(const Duration(minutes: 6));
          await until(tester, () => startup.state is Locked);
        }
        running += const Duration(minutes: 6);
        lifecycle(tester, AppLifecycleState.hidden);
        lifecycle(tester, AppLifecycleState.inactive);
        lifecycle(tester, AppLifecycleState.resumed);
        await until(tester, () => startup.state is Locked);
        await tester.pump();
        // Nothing of it on the lock screen, and nothing written to the
        // ledger once closed.
        expect(find.textContaining('77', skipOffstage: false), findsNothing);
        expect(ErrorLog.instance.entries.length, before);
        await unlock(tester);
        await tester.tap(find.byTooltip('記一筆'));
        await tester.pumpAndSettle();
        expect(
          tester.state<ComposerState>(find.byType(Composer)).form.amount,
          77,
        );
      });
    }
  });

  testWidgets('screenshots are kept off whatever shows while no ledger is '
      'open, and allowed over the open ledger unless 禁止截圖 is on', (
    tester,
  ) async {
    final told = <bool>[];
    final privacy = ScreenPrivacy(directory, (on) async => told.add(on));
    await root(tester, privacy: privacy);
    expect(told, [true], reason: 'the welcome');
    await setUpLedger(tester);
    await untilBook(tester);
    expect(told, [true, false]);
    startup.lock();
    await tester.pump();
    expect(told, [true, false, true]);
    await tester.runAsync(() => privacy.turn(on: true));
    await unlock(tester);
    expect(told, [true, false, true, true, true]);
  });

  testWidgets('a restore from settings given up reopens the ledger on the '
      'page it was started from, with no unlocking', (tester) async {
    await setUpLedger(tester);
    await root(tester);
    await untilBook(tester);
    await go(tester, ['更多', '設定', '安全']);
    final page = find.byWidgetPredicate(
      (w) => w is SettingsPage && w.part == SettingsDestination.security,
    );
    expect(page, findsOneWidget);

    startup.lockToRestore();
    await tester.pump();
    expect(find.byType(LockScreen), findsOneWidget);
    expect(find.byKey(Keys.restoreGo), findsOneWidget);
    await tester.tap(find.byKey(Keys.back));
    await untilBook(tester);
    await tester.pumpAndSettle();
    expect(startup.state, isA<Ready>());
    expect(find.byType(LockScreen), findsNothing);
    expect(page, findsOneWidget);
  });

  testWidgets('a category an earlier version renamed is told of as the book '
      'opens, until it is read; then kept, and told no more', (tester) async {
    await setUpLedger(tester);
    final store = (startup.state as Ready).vault.store;
    final accounts = starterAccounts();
    final categories = [
      for (final c in starterCategories())
        c.name == feeCategory ? c.copyWith(name: '雜項') : c,
    ];
    final renamed = categories.firstWhere((c) => c.name == '雜項').id;
    store.write((w) {
      markCurrent(w);
      for (final a in accounts) {
        w.put('account', a.id, jsonEncode(accountToJson(a)));
      }
      for (final c in categories) {
        w.put('category', c.id, jsonEncode(categoryToJson(c)));
      }
      w.put(
        'entry',
        'stray',
        jsonEncode(
          entryToJson(
            Entry(
              id: 'stray',
              date: DateTime.utc(2026, 1, 1),
              type: EntryType.expense,
              amount: 75,
              account: accounts.first.id,
              category: feeCategory,
            ),
          ),
        ),
      );
    });
    Object? kept() => (jsonDecode(
      (startup.state as Ready).vault.store.row('category', renamed)!.body,
    ) as Map)['standsFor'];
    final told = find.text('改名的分類已接回');

    await root(tester);
    await untilBook(tester);
    await until(tester, () => shown(told));
    expect(
      find.text(
        '「其他支出」已改名為「雜項」，還記在「其他支出」的 1 筆紀錄，現在算在「雜項」\n'
        '過去月份的分類金額會跟著變，紀錄的金額和日期都沒有改',
      ),
      findsOneWidget,
    );
    // Locked with it unread: nothing kept, and it is told again.
    await untilStoreFree(tester);
    expect(kept(), isNull);
    startup.lock();
    await tester.pump();
    await unlock(tester);
    await until(tester, () => shown(told));
    await tester.tap(find.byKey(Keys.confirm));
    await tester.pumpAndSettle();
    await until(tester, () => kept() != null);
    expect(kept(), ['其他支出']);

    await untilStoreFree(tester);
    startup.lock();
    await tester.pump();
    await unlock(tester);
    for (var i = 0; i < 4; i++) {
      await tester.pump(const Duration(milliseconds: 500));
      expect(told, findsNothing);
    }
  });

  testWidgets('a book that fails its check is told once a book: not again '
      'at an unlock, again once new keys put another book in place', (
    tester,
  ) async {
    const note = '帳本健檢沒有通過，可在診斷匯出詳細資料';
    await setUpLedger(tester);
    // An entry paid from an account the book does not have, in a book
    // at this version: book step 9 would move it to 找不到的帳戶.
    (startup.state as Ready).vault.store.write((w) {
      markCurrent(w);
      w.put(
        'entry',
        'orphan',
        jsonEncode(
          entryToJson(
            Entry(
              id: 'orphan',
              date: DateTime.utc(2026, 1, 1),
              type: EntryType.expense,
              amount: 100,
              account: 'gone',
            ),
          ),
        ),
      );
    });
    await root(tester);
    await untilBook(tester);
    expect(find.text(note), findsOneWidget);
    // Read to the end.
    await tester.pump(const Duration(seconds: 4));
    await tester.pumpAndSettle();
    expect(find.text(note), findsNothing);

    // The book's own work at opening (its backup) done first.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    startup.lock();
    await tester.pump();
    await unlock(tester);
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(seconds: 2));
      expect(find.text(note), findsNothing);
    }

    await untilStoreFree(tester);
    await tester.runAsync(() => startup.resetKeys(password: _password));
    final code = startup.takeRecoveryCode()!;
    startup.takeKeysReset();
    await tester.runAsync(() => startup.recoverySeen(code));
    await tester.pump();
    await untilBook(tester);
    // Its turn may come behind another note (the backup the lock cut).
    for (var i = 0; i < 6 && !shown(find.text(note)); i++) {
      await tester.pump(const Duration(seconds: 2));
    }
    expect(find.text(note), findsOneWidget);
  });

  group('a new recovery code', () {
    File unseen() => File('${directory.path}/recovery-unseen');

    testWidgets('a lock before 存好了 keeps it for the next unlock; put '
        'away, it is gone', (tester) async {
      await tester.runAsync(() => startup.setUp(_password));
      await root(tester);
      await until(tester, () => shown(find.text('存好了')));
      expect(find.text('存好了'), findsOneWidget);
      startup.lock();
      await until(tester, () => shown(find.byType(LockScreen)));
      expect(find.text('存好了'), findsNothing);
      expect(unseen().existsSync(), isTrue);

      await tester.runAsync(() => startup.unlockWithPassword(_password));
      await until(tester, () => shown(find.text('存好了')));
      await go(tester, ['存好了']);
      await until(tester, () => !unseen().existsSync());
      expect(unseen().existsSync(), isFalse);

      startup.lock();
      await tester.pump();
      await unlock(tester);
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('存好了'), findsNothing);
    });

    testWidgets('keys reset, then locked before the code was shown: the '
        'next unlock shows it as a reset and looks for old-key backups', (
      tester,
    ) async {
      await setUpLedger(tester);
      await root(tester);
      await untilBook(tester);
      // The book's own backup at opening, sealed with the keys to go.
      final backups = Directory('${directory.path}/backups');
      await until(
        tester,
        () => backups.existsSync() && backups.listSync().isNotEmpty,
      );
      await untilStoreFree(tester);
      await tester.runAsync(() async {
        await startup.resetKeys(password: _password);
        startup.lock();
      });
      await until(tester, () => shown(find.byType(LockScreen)));
      expect(unseen().existsSync(), isTrue);
      await tester.runAsync(() => startup.unlockWithPassword(_password));
      await until(tester, () => shown(find.text(KeyWords.resetDone)));
      expect(find.text(KeyWords.resetDone), findsOneWidget);
      await go(tester, ['存好了']);
      await until(tester, () => !unseen().existsSync());
      expect(unseen().existsSync(), isFalse);
      // Then the backups sealed with the old keys are offered to go: the
      // one the ledger kept as it opened, before the reset.
      await until(tester, () => shown(find.text(KeyWords.oldBackupsTitle)));
      expect(find.text(KeyWords.oldBackupsTitle), findsOneWidget);
    });

    testWidgets('a lock that waits for a reset of the keys says so on the '
        'cover', (tester) async {
      await setUpLedger(tester);
      await root(tester);
      await untilBook(tester);
      preferences.lock.update(autoLock: AutoLock.immediately);
      await untilStoreFree(tester);
      // Started on the real event loop, which runs only within runAsync:
      // held there meanwhile.
      late Future<void> resetting;
      await tester.runAsync(() async {
        resetting = startup.resetKeys(password: _password);
      });
      expect(startup.resettingKeys, isTrue);
      await awayFor(tester, const Duration(minutes: 1));
      await tester.pump();
      expect(find.byKey(Keys.lockCover), findsOneWidget);
      expect(find.text(KeyWords.resettingKeys), findsOneWidget);
      await tester.runAsync(() => resetting);
      await until(tester, () => shown(find.byType(LockScreen)));
      expect(startup.resettingKeys, isFalse);
      expect(find.text(KeyWords.resettingKeys), findsNothing);
    });

    testWidgets('a reset of the keys the ledger locked during that failed is '
        'said at the next unlock', (tester) async {
      await setUpLedger(tester);
      await root(tester);
      await untilBook(tester);
      await tester.runAsync(() async {
        final resetting = startup.resetKeys(password: 'not it');
        startup.lock();
        await expectLater(
          resetting,
          throwsA(const KeyringException(KeyringError.wrongSecret)),
        );
      });
      await until(tester, () => shown(find.byType(LockScreen)));
      await unlock(tester);
      await until(tester, () => shown(find.text(KeyWords.resetUndone)));
      expect(find.text(KeyWords.resetUndone), findsOneWidget);
    });
  });

  testWidgets('back on the first screen puts the app behind, and the '
      'ledger stays open', (tester) async {
    var left = 0;
    await setUpLedger(tester);
    await root(tester, leave: () async => left++);
    await untilBook(tester);
    await tester.binding.handlePopRoute();
    await tester.pump();
    expect(left, 1);
    expect(startup.state, isA<Ready>());
    expect(find.byType(AppShell), findsOneWidget);
  });

  group('a damaged ledger file', () {
    testWidgets('found as it opens: the damaged page, then the backup form', (
      tester,
    ) async {
      await setUpLedger(tester);
      // As the book's first opening writes its first records.
      (startup.state as Ready).vault.store.write(
        (w) => w.put('account', 'a', '{}'),
      );
      startup.lock();
      final vault = File('${directory.path}/ledger.db');
      vault.writeAsBytesSync(const []);
      await root(tester);
      await tester.runAsync(() async {
        try {
          await startup.unlockWithPassword(_password);
        } on Object {
          // Shown on the page below.
        }
      });
      await tester.pump();
      expect(find.byType(DamagedBookPage), findsOneWidget);
      expect(vault.existsSync(), isFalse, reason: 'set aside');
      await tester.tap(find.byKey(Keys.loadFailed('restore')));
      await tester.pump();
      expect(find.byType(LockScreen), findsOneWidget);
      expect(find.byKey(Keys.restoreGo), findsOneWidget);
    });

    testWidgets('found as the book is read where its records still read '
        'whole: made again from them, and opened', (tester) async {
      await setUpLedger(tester);
      final open = (startup.state as Ready).vault;
      open.store.write((w) {
        for (var i = 0; i < 1200; i++) {
          w.put('gone', 'entry/e$i', '{"at":${i + 1}}');
        }
      });
      startup.lock();
      final file = File('${directory.path}/ledger.db');
      final bytes = file.readAsBytesSync();
      // Just past page 20 (1,200 rows make about 26 pages; 3,000 made 64
      // and took the test 10 s).
      expect(bytes.length ~/ 4096, greaterThan(22), reason: 'too few rows');
      // Page 20 of the file, all zeros: not one the records are read
      // from (the first page still opens; the rows read whole).
      bytes.fillRange(4096 * 20, 4096 * 21, 0);
      file.writeAsBytesSync(bytes);
      await root(tester);
      await tester.runAsync(() => startup.unlockWithPassword(_password));
      await untilBook(tester);
      expect(find.byType(DamagedBookPage), findsNothing);
      final again = (startup.state as Ready).vault;
      expect(again.store.isOpen, isTrue);
      // The old file set aside once, to send for a look.
      expect(
        directory.listSync().where(
          (f) => f.path.endsWith('.db') && f.path.contains('ledger-damaged'),
        ),
        hasLength(1),
      );
      expect(file.existsSync(), isTrue);
    });
  });
}
