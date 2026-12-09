// UX-02: a new ledger has no backup, and 總覽 says so until one is set
// up or the reminder is closed; nothing promises a backup that is not on.
import 'package:design/theme.dart';
import 'package:expense_tracker/src/app/backup_nudge.dart';
import 'package:expense_tracker/src/core/messages/backup_messages.dart';
import 'package:expense_tracker/src/core/messages/tour_messages.dart';
import 'package:expense_tracker/src/core/formatting/json_fields.dart';
import 'package:expense_tracker/src/features/backup/model/backup_settings.dart';
import 'package:expense_tracker/src/features/backup/model/drive_backup.dart';
import 'package:expense_tracker/src/features/backup/model/drive_sync.dart';
import 'package:expense_tracker/src/features/backup/model/phone_backup.dart';
import 'package:expense_tracker/src/features/overview/model/overview_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/fake_drive.dart';
import '../support/fake_folder.dart';
import '../support/places.dart';

void main() {
  late BackupSettings backup;
  late OverviewSettings overview;
  late PhoneBackup phone;
  late int opened;

  setUp(() {
    backup = BackupSettings();
    overview = OverviewSettings();
    phone = PhoneBackup(
      FakeFolder(),
      backup,
      withBackup: (use) async {},
      revision: () => 1,
      ledger: 'L1',
    );
    opened = 0;
  });

  Future<void> show(
    WidgetTester tester, {
    PhoneBackup? with_,
    DriveSync? drive,
  }) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: Scaffold(
          body: BackupNudge(
            overview: overview,
            backup: backup,
            phone: with_,
            drive: drive,
            onOpen: () => opened++,
          ),
        ),
      ),
    );
  }

  testWidgets('a ledger with no backup on is reminded, and a tap opens the '
      'backup settings', (tester) async {
    await show(tester, with_: phone);
    expect(find.text(BackupWords.nudgeTitle), findsOneWidget);
    await go(tester, [BackupWords.nudgeTitle]);
    expect(opened, 1);
  });

  testWidgets('the reminder goes once a folder is chosen', (tester) async {
    await show(tester, with_: phone);
    expect(find.text(BackupWords.nudgeTitle), findsOneWidget);
    backup.phoneFolderSet('content://tree/backups', name: '備份');
    await tester.pump();
    expect(find.text(BackupWords.nudgeTitle), findsNothing);
  });

  testWidgets('the reminder goes once Google Drive is linked', (tester) async {
    final drive = DriveSync(
      DriveBackup(
        FakeDrive(),
        token: ({required interactive}) async => 'token',
        forget: (_) async {},
      ),
      backup,
      withBackup: (use, {withPhotos = true}) async {},
      revision: () => 1,
      ledger: 'L1',
    );
    await show(tester, with_: phone, drive: drive);
    expect(find.text(BackupWords.nudgeTitle), findsOneWidget);
    backup.update(driveLinked: true);
    await tester.pump();
    expect(find.text(BackupWords.nudgeTitle), findsNothing);
  });

  testWidgets('closed, it stays closed and is kept', (tester) async {
    await show(tester, with_: phone);
    await tester.tap(find.byTooltip(BackupWords.nudgeClose));
    await tester.pump();
    expect(find.text(BackupWords.nudgeTitle), findsNothing);
    expect(overview.backupNudgeClosed, isTrue);
    expect(overview.plainFields['backupNudgeClosed'], isTrue);
  });

  testWidgets('nothing where the app cannot back up (the preview)', (
    tester,
  ) async {
    await show(tester);
    expect(find.text(BackupWords.nudgeTitle), findsNothing);
  });

  test('the tour of a new ledger does not promise a backup', () {
    for (final words in [TourWords.backupTitle, TourWords.backupDetail]) {
      expect(words, isNot(contains('自動備份')));
      expect(words, isNot(contains('每天')));
    }
    expect(TourWords.backupDetail, contains('備份與還原'));
  });

  test('the overview settings keep the reminder closed across launches', () {
    overview.update(backupNudgeClosed: true);
    final again = OverviewSettings()
      ..readPlain(JsonFields(overview.plainFields));
    expect(again.backupNudgeClosed, isTrue);
    expect(OverviewSettings.savedAs.keys, contains('backupNudgeClosed'));
  });
}
