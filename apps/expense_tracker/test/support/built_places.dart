import 'dart:io';

import 'package:core/app_core.dart' show FixedClock;
import 'package:expense_tracker/src/app/first_screen.dart';
import 'package:expense_tracker/src/app/load_failed_page.dart';
import 'package:expense_tracker/src/app/quarantine_notices.dart';
import 'package:expense_tracker/src/app/upgrade_held_page.dart';
import 'package:design/keys.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/ledger/persistence/quarantine.dart';
import 'package:expense_tracker/src/features/entries/forms/compose_cards.dart';
import 'package:expense_tracker/src/core/ledger/persistence/upgrade_backup.dart';
import 'package:expense_tracker/src/features/lock/model/lock_settings.dart';
import 'package:expense_tracker/src/features/reminders/model/reminder_settings.dart';
import 'package:expense_tracker/src/core/platform/startup.dart';
import 'package:expense_tracker/src/core/time/app_clock.dart';
import 'package:expense_tracker/src/features/backup/model/drive_backup.dart';
import 'package:expense_tracker/src/features/backup/model/old_key_backups.dart';
import 'package:expense_tracker/src/features/backup/ui/old_key_backups_offer.dart';
import 'package:expense_tracker/src/features/lock/ui/lock_screen.dart';
import 'package:expense_tracker/src/features/lock/ui/security_section.dart';
import 'package:expense_tracker/src/features/lock/ui/views/new_password_view.dart';
import 'package:expense_tracker/src/features/reminders/model/calendar_sync.dart';
import 'package:expense_tracker/src/features/reminders/model/reminder_alerts.dart';
import 'package:expense_tracker/src/features/reminders/ui/reminders_section.dart';
import 'package:core/foundation_values.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_captures/ledger_captures.dart';
import 'package:ledger_captures/testing.dart';
import 'package:ledger_import_export/testing.dart';
import 'package:vault/backup_security.dart';
import 'package:vault/ledger_vault.dart';

import 'fake_calendar.dart';
import 'place.dart';
import 'refusing_mail.dart';
import 'review_book.dart';

/// The password of the ledgers below.
const _password = 'correct horse battery';

/// What the lock screen says of a password that does not open the ledger.
const _wrongPassword = '密碼不正確';

/// The screens the shell never shows, and the panels over them, each
/// built where it stands (a lock screen on a ledger in a folder of its
/// own, a dialog opened from a button): the pages before the ledger is
/// open, what is told as it opens, and the cards of 安全 and 通知與提醒
/// with a password, a fingerprint, a phone short of what is allowed and a
/// calendar to link. Not reached by taps from the tabs, so places.dart's
/// paths cannot name them.
final builtPlaces = <Place>[
  // The pages before the ledger is open.
  for (final (name, page) in <(String, Widget Function())>[
    (
      'ledger load failed',
      () => LoadFailedPage(onRetry: () {}, onRestore: () {}, onExport: () {}),
    ),
    (
      'ledger load failed, no restore',
      () => LoadFailedPage(onRetry: () {}, onRestore: null, onExport: () {}),
    ),
    ('ledger damaged', () => DamagedBookPage(onRetry: () {}, onRestore: () {})),
    (
      'upgrade held, no space',
      () => UpgradeHeldPage(
        failure: UpgradeBackupFailed(
          UpgradeBackupProblem.noSpace,
          StateError('x'),
        ),
        onRetry: () {},
        onExport: () {},
        onWithoutBackup: () {},
      ),
    ),
    (
      'upgrade held, other',
      () => UpgradeHeldPage(
        failure: UpgradeBackupFailed(
          UpgradeBackupProblem.other,
          StateError('x'),
        ),
        onRetry: () {},
        onExport: () {},
        onWithoutBackup: () {},
      ),
    ),
    (
      'new password',
      () => Scaffold(
        body: NewPasswordView(onSet: (_) async {}, onNoPassword: () async {}),
      ),
    ),
  ])
    Place(name, (tester, look) => showScene(tester, look, page(), height: 800)),

  Place(
    'start failed',
    (tester, look) => _standalone(tester, look, StartFailedApp(retry: () {})),
  ),

  // The lock screens, on a ledger with a password.
  Place('welcome', (tester, look) async {
    final startup = Startup(_vault());
    await showScene(tester, look, LockScreen(startup: startup), height: 800);
  }),
  Place('restore form', (tester, look) async {
    final startup = Startup(_vault());
    await showScene(tester, look, LockScreen(startup: startup), height: 800);
    await tester.tap(find.byKey(Keys.restore));
    await tester.pump(const Duration(seconds: 2));
  }),
  Place('unlock', (tester, look) async {
    final startup = await _locked(tester);
    await showScene(tester, look, LockScreen(startup: startup), height: 800);
  }),
  Place('unlock, wrong password', (tester, look) async {
    final startup = await _locked(tester);
    await showScene(tester, look, LockScreen(startup: startup), height: 800);
    await tester.enterText(find.byType(TextField), 'not the password');
    await tester.testTextInput.receiveAction(TextInputAction.go);
    // The key is tried in real time, a step a frame: waited for until the
    // screen says the password is wrong (3 s at most), not a fixed 3 s
    // each time the place is opened; then the 3 s of
    // frames the words come in with, as before.
    final waited = Stopwatch()..start();
    while (find.text(_wrongPassword).evaluate().isEmpty &&
        waited.elapsed < const Duration(seconds: 3)) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump();
    }
    expect(
      find.text(_wrongPassword),
      findsOneWidget,
      reason: 'unlock, wrong password: the screen says so',
    );
    for (var i = 0; i < 30; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }),
  Place('unlock, waiting', (tester, look) async {
    AppClock.use(FixedClock(UtcInstant(DateTime.utc(2026, 11, 23, 9))));
    addTearDown(AppClock.reset);
    final startup = await _locked(tester);
    await tester.runAsync(() async {
      for (var i = 0; i < 5; i++) {
        try {
          await startup.unlockWithPassword('wrong $i');
        } on KeyringException {
          // Refused, and counted.
        }
      }
    });
    await showScene(tester, look, LockScreen(startup: startup), height: 800);
  }),
  Place('recovery code', (tester, look) async {
    final startup = await _locked(tester);
    await showScene(tester, look, LockScreen(startup: startup), height: 800);
    await tester.tap(find.byKey(Keys.forgot));
    await tester.pump(const Duration(seconds: 2));
  }),

  // What is told as the book opens.
  for (final (name, rows) in <(String, List<QuarantinedRow>)>[
    (
      'quarantine notice',
      [
        QuarantinedRow('entry', 'a', QuarantineReason.unreadable),
        QuarantinedRow('entry', 'b', QuarantineReason.unreadable),
      ],
    ),
    (
      'quarantine notice, newer',
      [QuarantinedRow('entry', 'a', QuarantineReason.newer, version: 9)],
    ),
  ])
    Place(name, (tester, look) async {
      await showScene(
        tester,
        look,
        _opener(
          (context) => showQuarantineNotice(context, rows, onExport: () {}),
        ),
        height: 800,
      );
      await tester.tap(find.byKey(_openKey));
      await tester.pumpAndSettle();
    }),
  Place('old key backups', (tester, look) async {
    final old = OldKeyBackups(
      renew: (_) async => true,
      epoch: 2,
      localBackups: () async => [],
      driveFiles: () async => [
        DriveFile('a', 'a.etbk', DateTime(2026, 11, 20, 12), 1, epoch: '1'),
        DriveFile('b', 'b.etbk', DateTime(2026, 11, 13, 12), 1),
      ],
      trashOnDrive: (_) async {},
    );
    await showScene(
      tester,
      look,
      _opener((context) => offerToRemoveOldKeyBackups(context, old)),
      height: 800,
    );
    await tester.tap(find.byKey(_openKey));
    await tester.pumpAndSettle();
  }),
  Place('upgrade held, go on without a backup', (tester, look) async {
    await showScene(
      tester,
      look,
      UpgradeHeldPage(
        failure: UpgradeBackupFailed(
          UpgradeBackupProblem.noSpace,
          StateError('x'),
        ),
        onRetry: () {},
        onExport: () {},
        onWithoutBackup: () {},
      ),
      height: 800,
    );
    final skip = find.byKey(Keys.upgradeHeld('skip'));
    await tester.ensureVisible(skip);
    await tester.tap(skip);
    await tester.pumpAndSettle();
  }),

  // A split's bar, three parts of very different shares, the narrowest
  // still in sight.
  Place(
    'split bar',
    (tester, look) => showScene(
      tester,
      look,
      Scaffold(
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            SplitBar(
              parts: [
                (Category('飲食日常', 'food', 0xFFE8A33D), 12500),
                (Category('家庭醫療保健', 'other', 0xFF5B8DB8), 1250),
                (Category('交通', 'car', 0xFF6BA368), 30),
              ],
            ),
          ],
        ),
      ),
      height: 800,
    ),
  ),

  // The import's question of a name of two accounts, asked and answered:
  // shown only once a file is read, so built here.
  for (final answered in [false, true])
    Place(
      answered ? 'import account answered' : 'import account question',
      (tester, look) => showScene(
        tester,
        look,
        Scaffold(
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              ImportAccountChoices(
                asking: [_question],
                chosen: answered ? {_question.key: 'w2'} : const {},
                accounts: _accounts,
                hidden: look.hidden,
                onChoose: (_, _) {},
              ),
            ],
          ),
        ),
        height: 800,
      ),
    ),

  // A password that opened none of the mails it is for, said where it is
  // typed again: the card's bills, and the broker's statements with all
  // that may be done instead.
  for (final (name, sheet, mail) in [
    ('bill, wrong password', CaptureWords.bill, RefusingMail.new),
    (
      'statements, wrong password',
      CaptureWords.statements,
      () => RefusingMail(billsOpen: true),
    ),
  ])
    Place(name, (tester, look) async {
      await showScene(
        tester,
        look,
        Scaffold(
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [MailCard(mail: mail())],
          ),
        ),
        height: 800,
      );
      for (final row in [CaptureWords.mail, sheet]) {
        final shown = find.text(row).last;
        await tester.ensureVisible(shown);
        await tester.tap(shown);
        await tester.pumpAndSettle();
      }
      await tester.enterText(find.byType(TextField), 'not the password');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      // By the field, and on the row under the sheet that led to it.
      expect(find.text(CaptureWords.billWrong), findsNWidgets(2), reason: name);
    }),

  // 通知與提醒: the phone allowing everything, short of the battery
  // setting, short of notifications; with a calendar to link.
  for (final (name, status) in <(String, ReminderStatus)>[
    (
      'reminders, all allowed',
      (notifications: true, exact: true, battery: true),
    ),
    ('reminders, battery', (notifications: true, exact: true, battery: false)),
    (
      'reminders, no notifications',
      (notifications: false, exact: true, battery: true),
    ),
  ])
    Place(name, (tester, look) async {
      final preferences = ReminderSettings()
        ..update(
          dueAlerts: true,
          budgetAlerts: true,
          dailyNudge: true,
          exactReminders: true,
        );
      final dir = Directory.systemTemp.createTempSync('places-');
      addTearDown(() => dir.deleteSync(recursive: true));
      await showScene(
        tester,
        look,
        Scaffold(
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              ListenableBuilder(
                listenable: preferences.watch(const {ReminderTopic.reminders}),
                builder: (context, _) => RemindersSection(
                  ledger: look.on(reviewLedger()),
                  notifier: Notifier(ReviewPhone(status), preferences),
                  calendar: CalendarSync(FakeCalendars(), dir),
                  onBudgets: () {},
                ),
              ),
            ],
          ),
        ),
      );
    }),

  // 安全 of a ledger with a password and a fingerprint, and its panels.
  Place('security', (tester, look) => _security(tester, look)),
  Place(
    'security, auto-lock',
    (tester, look) => _security(tester, look, panel: Keys.autoLock),
  ),
  Place(
    'security, new password',
    (tester, look) => _security(tester, look, panel: Keys.password),
  ),
];

/// A ledger with a password, opened and locked again, to be unlocked.
Future<Startup> _locked(WidgetTester tester) async {
  final startup = Startup(_vault());
  await tester.runAsync(() => startup.setUp(_password));
  startup.lock();
  return startup;
}

/// A ledger folder of its own, removed after the test.
LedgerVault _vault() {
  final dir = Directory.systemTemp.createTempSync('places-');
  addTearDown(() => dir.deleteSync(recursive: true));
  return LedgerVault(
    dir,
    codec: KeyringCodec(kdf: PasswordKdf.insecureForTests),
  );
}

Future<void> _security(WidgetTester tester, Look look, {Key? panel}) async {
  await showScene(
    tester,
    look,
    Scaffold(
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          SecuritySection(
            keys: ReviewKeys(),
            preferences: LockSettings(),
            privacy: null,
          ),
        ],
      ),
    ),
    height: 1800,
  );
  if (panel != null) {
    await tester.tap(find.byKey(panel));
    await tester.pumpAndSettle();
  }
}

/// [home] drawn as the app itself, with no theme of the page's own, as
/// before the ledger is open.
Future<void> _standalone(WidgetTester tester, Look look, Widget home) async {
  tester.view.physicalSize = Size(look.width, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MediaQuery(
      data: MediaQueryData(
        size: Size(look.width, 800),
        textScaler: look.scaler ?? TextScaler.linear(look.text),
        disableAnimations: look.still,
      ),
      child: home,
    ),
  );
  await tester.pumpAndSettle();
}

const _openKey = ValueKey('places:open');

/// A page with a button that runs [open], for a panel in the middle of
/// the screen.
Widget _opener(Future<void> Function(BuildContext context) open) => Scaffold(
  body: Builder(
    builder: (context) => Center(
      child: TextButton(
        key: _openKey,
        onPressed: () => open(context),
        child: const Text('open'),
      ),
    ),
  ),
);

/// Two accounts of one name, and one archived, for the import's question.
final _accounts = [
  Account('w1', '日常銀行', AccountKind.bank, 0),
  Account('w2', '日常銀行', AccountKind.bank, 0, currency: 'USD'),
  Account('w3', '日常銀行', AccountKind.bank, 0, archived: true),
];

/// What the import asks of 日常銀行, named in two lines of the file.
final AccountQuestion _question = (
  key: (name: '日常銀行', currency: null, fileId: null),
  among: _accounts,
  lines: 2,
  examples: const [
    (day: '2026-10-01', amount: '1,250,000', what: '家庭醫療保健與保險費用'),
    (day: '2026-10-02', amount: '500', what: '飲食日常'),
  ],
  several: true,
  latest: const {'w1': (day: '2026-09-30', amount: '12,500', what: '飲食日常')},
  adding: const <String>{},
  renamed: null,
  archived: false,
  learned: false,
  shared: false,
  lost: false,
  joins: false,
);
