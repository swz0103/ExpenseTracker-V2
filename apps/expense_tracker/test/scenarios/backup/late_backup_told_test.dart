// A way of backing up that is on but has not got through for days is told
// wherever the backups are: on 設定's card, in 備份與還原 and on 總覽, by its
// name, how long it has been and why, also while the other way goes well.
import 'dart:io';

import 'package:core/app_core.dart' show FixedClock;
import 'package:core/foundation_values.dart' show UtcInstant;
import 'package:design/settings_colors.dart';
import 'package:design/components.dart' show ColorCard;
import 'package:design/theme.dart';
import 'package:expense_tracker/src/app/backup_nudge.dart';
import 'package:expense_tracker/src/app/demo/preview_services.dart';
import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/app/platform_services.dart';
import 'package:expense_tracker/src/app/saved_choices.dart';
import 'package:expense_tracker/src/app/settings_page.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart' show EntryType;
import 'package:expense_tracker/src/core/messages/backup_messages.dart';
import 'package:expense_tracker/src/core/navigation/nav.dart';
import 'package:expense_tracker/src/core/time/app_clock.dart';
import 'package:expense_tracker/src/features/backup/model/backup_settings.dart';
import 'package:expense_tracker/src/features/backup/model/drive_backup.dart';
import 'package:expense_tracker/src/features/backup/model/drive_sync.dart';
import 'package:expense_tracker/src/features/backup/model/phone_backup.dart';
import 'package:expense_tracker/src/features/backup/ui/backup_hero.dart';
import 'package:expense_tracker/src/features/backup/ui/backup_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/fake_drive.dart';
import '../../support/fake_folder.dart';

/// Nine in the morning of 2027-01-01, on the phone's clock.
final _today = DateTime(2027, 1, 1, 9);

void main() {
  late SavedChoices choices;
  late BackupSettings backup;
  late FakeFolder folder;
  late int revision;
  late bool signedIn;

  setUp(() {
    AppClock.use(FixedClock(UtcInstant(_today.toUtc())));
    choices = SavedChoices();
    backup = choices.backup;
    folder = FakeFolder();
    revision = 9;
    signedIn = true;
  });
  tearDown(AppClock.reset);

  DateTime daysAgo(int days) => _today.subtract(Duration(days: days));

  /// Drive, on a phone that is never on Wi-Fi.
  DriveSync drive() {
    final sync = DriveSync(
      DriveBackup(
        FakeDrive(),
        token: ({required interactive}) async => signedIn ? 'token' : null,
        forget: (_) async {},
      ),
      backup,
      withBackup: (use, {withPhotos = true}) => use(File('unused.etbk')),
      revision: () => revision,
      ledger: 'L1',
      unmetered: () async => false,
    );
    addTearDown(sync.dispose);
    return sync;
  }

  PhoneBackup phone() {
    final backups = PhoneBackup(
      folder,
      backup,
      withBackup: (use) => use(File('unused.etbk')),
      revision: () => revision,
      ledger: 'L1',
    );
    addTearDown(backups.dispose);
    return backups;
  }

  /// The three screens that say how the backups stand.
  final screens = <String, Widget Function(DriveSync?, PhoneBackup?)>{
    "設定's card": (drive, phone) => SettingsPage(
      ledger: demoLedger(),
      nav: Nav(
        open: (_) {},
        back: () {},
        compose: ({type = EntryType.expense, entry, draft}) async {},
        showEntry: (_) {},
      ),
      services: PlatformServices(
        backupManager: DemoBackupManager(),
        preferences: choices,
        drive: drive,
        phone: phone,
      ),
    ),
    '備份與還原': (drive, phone) => SingleChildScrollView(
      child: BackupSection(
        backupManager: DemoBackupManager(),
        drive: drive,
        phone: phone,
        preferences: backup,
      ),
    ),
    '總覽': (drive, phone) => BackupNudge(
      overview: choices.overview,
      backup: backup,
      drive: drive,
      phone: phone,
      onOpen: () {},
    ),
  };

  Future<void> show(
    WidgetTester tester,
    String screen, {
    DriveSync? drive,
    PhoneBackup? phone,
    double width = 400,
    double scale = 1,
  }) async {
    tester.view.physicalSize = Size(width, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: MediaQuery(
          data: MediaQueryData(
            size: Size(width, 1600),
            textScaler: TextScaler.linear(scale),
          ),
          child: Scaffold(body: screens[screen]!(drive, phone)),
        ),
      ),
    );
    await tester.pump();
  }

  /// Whether the card of the last backup is gold; null on a screen with
  /// none.
  bool? gold(WidgetTester tester) {
    final card = find.descendant(
      of: find.byType(BackupHero),
      matching: find.byType(ColorCard),
    );
    if (card.evaluate().isEmpty) return null;
    return tester.widget<ColorCard>(card).color == SettingsColors.warning;
  }

  for (final screen in screens.keys) {
    final hasCard = screen != '總覽';
    group(screen, () {
      testWidgets('says that Google Drive waits for Wi-Fi with the photos, '
          'and for how long', (tester) async {
        backup
          ..driveLink(daysAgo(60))
          ..driveBackup(daysAgo(40), 1)
          ..update(drivePhotos: true);
        final sync = drive();
        expect(await sync.backUpIfDue(), isFalse);
        await show(tester, screen, drive: sync);
        expect(find.textContaining('已經 40 天沒備份'), findsOneWidget);
        expect(find.textContaining('收據照片在等 Wi-Fi'), findsOneWidget);
        if (hasCard) expect(gold(tester), isTrue);
        // Gone once one went up.
        backup.driveBackup(_today, 9);
        await tester.pump();
        expect(find.textContaining('天沒備份'), findsNothing);
        expect(find.textContaining('收據照片在等 Wi-Fi'), findsNothing);
        if (hasCard) expect(gold(tester), isFalse);
      });

      testWidgets('says that Google Drive has to be signed in to again while '
          'the folder goes well', (tester) async {
        backup
          ..driveLink(daysAgo(60))
          ..driveBackup(daysAgo(40), 1)
          ..phoneFolderSet('content://tree/backups', name: '備份')
          ..phoneBackup(_today, 9);
        signedIn = false;
        final sync = drive();
        await expectLater(sync.backUpIfDue(), throwsA(isA<DriveException>()));
        await show(tester, screen, drive: sync, phone: phone());
        expect(find.textContaining('雲端硬碟已經 40 天沒備份'), findsOneWidget);
        expect(
          find.textContaining(BackupWords.driveNotAllowed),
          findsOneWidget,
        );
        if (hasCard) {
          expect(gold(tester), isTrue);
          // When the folder's went stays said.
          expect(find.text('今天 09:00'), findsOneWidget);
        }
      });

      testWidgets('says that the folder gets none while Google Drive goes '
          'well', (tester) async {
        backup
          ..driveLink(daysAgo(60))
          ..driveBackup(_today, 9)
          ..phoneFolderSet('content://tree/backups', name: '備份')
          ..phoneBackup(daysAgo(12), 1);
        folder.allowedNow = false;
        final backups = phone();
        await tester.runAsync(backups.backUpIfDue);
        await show(tester, screen, drive: drive(), phone: backups);
        expect(find.textContaining('資料夾已經 12 天沒備份'), findsOneWidget);
        expect(find.textContaining('雲端硬碟已經'), findsNothing);
        if (hasCard) expect(gold(tester), isTrue);
      });

      testWidgets('says both ways late, whole on a small phone with large '
          'text', (tester) async {
        backup
          ..driveLink(daysAgo(60))
          ..driveBackup(daysAgo(40), 1)
          ..update(drivePhotos: true)
          ..phoneFolderSet('content://tree/backups', name: '備份')
          ..phoneBackup(daysAgo(12), 1);
        folder.allowedNow = false;
        final sync = drive();
        await sync.backUpIfDue();
        final backups = phone();
        await tester.runAsync(backups.backUpIfDue);
        await show(
          tester,
          screen,
          drive: sync,
          phone: backups,
          width: 320,
          scale: 2,
        );
        // Anything that does not fit fails the test by itself.
        expect(find.textContaining('雲端硬碟已經 40 天沒備份'), findsOneWidget);
        expect(find.textContaining('資料夾已經 12 天沒備份'), findsOneWidget);
        if (hasCard) expect(find.text('已經 12 天沒備份'), findsOneWidget);
      });

      testWidgets('says nothing of a book that has not changed since its last '
          'backup', (tester) async {
        revision = 1;
        backup
          ..driveLink(daysAgo(60))
          ..driveBackup(daysAgo(40), 1);
        final sync = drive();
        expect(await sync.backUpIfDue(), isFalse);
        await show(tester, screen, drive: sync);
        expect(find.textContaining('天沒備份'), findsNothing);
        if (hasCard) expect(gold(tester), isFalse);
      });
    });
  }
}
