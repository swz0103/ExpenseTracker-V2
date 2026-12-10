// UX-02: a new ledger has no backup, and 總覽 says so until one is set
// up or the reminder is closed; nothing promises a backup that is not on.
import 'dart:io';

import 'package:design/theme.dart';
import 'package:expense_tracker/src/app/backup_nudge.dart';
import 'package:expense_tracker/src/core/messages/backup_messages.dart';
import 'package:expense_tracker/src/core/messages/tour_messages.dart';
import 'package:expense_tracker/src/core/formatting/json_fields.dart';
import 'package:expense_tracker/src/core/platform/memory_keystore.dart';
import 'package:expense_tracker/src/core/platform/state_files.dart';
import 'package:expense_tracker/src/features/backup/model/backup_settings.dart';
import 'package:expense_tracker/src/features/backup/model/drive_backup.dart';
import 'package:expense_tracker/src/features/backup/model/drive_sync.dart';
import 'package:expense_tracker/src/features/backup/model/phone_backup.dart';
import 'package:expense_tracker/src/features/overview/model/overview_settings.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_test/flutter_test.dart';
import 'package:vault/backup_security.dart' show DeviceKeyWrapper;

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

  testWidgets('LOW-2 (review 120): a folder the Keystore could not open at '
      'the start is not taken for none chosen', (tester) async {
    final folder = Directory.systemTemp.createTempSync('nudge-');
    addTearDown(() => folder.deleteSync(recursive: true));
    final keystore = _Refusing();
    StateFiles Function(KeptState Function()) filesOf(BackupSettings b) =>
        (kept) => StateFiles(folder, BackupSettings.savedAs, keystore, kept);
    await tester.runAsync(() async {
      final first = BackupSettings();
      await first.keepIn(filesOf(first));
      first.phoneFolderSet('content://tree/backups', name: '備份');
      await first.saved;
      keystore.refuse = true;
      backup = BackupSettings();
      await backup.keepIn(filesOf(backup));
    });
    expect(backup.phoneFolder, isNull);
    expect(backup.privateUnread, isTrue);
    phone = PhoneBackup(
      FakeFolder(),
      backup,
      withBackup: (use) async {},
      revision: () => 1,
      ledger: 'L1',
    );
    await show(tester, with_: phone);
    expect(find.text(BackupWords.nudgeTitle), findsNothing);
    // Read again once the Keystore answers: the folder is there.
    keystore.refuse = false;
    final again = BackupSettings();
    await tester.runAsync(() => again.keepIn(filesOf(again)));
    expect(again.privateUnread, isFalse);
    expect(again.phoneFolder, 'content://tree/backups');
  });

  testWidgets('LOW-4 (review 124): a Keystore key gone for good does not '
      'hide the reminder: the folder is to be chosen again', (tester) async {
    final folder = Directory.systemTemp.createTempSync('nudge-gone-');
    addTearDown(() => folder.deleteSync(recursive: true));
    final keystore = _Refusing();
    StateFiles Function(KeptState Function()) filesOf(BackupSettings b) =>
        (kept) => StateFiles(folder, BackupSettings.savedAs, keystore, kept);
    await tester.runAsync(() async {
      final first = BackupSettings();
      await first.keepIn(filesOf(first));
      first.phoneFolderSet('content://tree/backups', name: '備份');
      await first.saved;
      keystore.gone = true;
      // Review 127 LOW-1: one start with the key gone keeps the file
      // aside and reads as one refused; the second gives it up.
      final first_ = BackupSettings();
      await first_.keepIn(filesOf(first_));
      expect(first_.privateUnread, isTrue);
      backup = BackupSettings();
      await backup.keepIn(filesOf(backup));
    });
    expect(backup.phoneFolder, isNull);
    expect(backup.privateUnread, isFalse);
    phone = PhoneBackup(
      FakeFolder(),
      backup,
      withBackup: (use) async {},
      revision: () => 1,
      ledger: 'L1',
    );
    await show(tester, with_: phone);
    expect(find.text(BackupWords.nudgeTitle), findsOneWidget);
    // Chosen again, it is sealed with the key there is now and read back.
    keystore.gone = false;
    await tester.runAsync(() async {
      backup.phoneFolderSet('content://tree/new', name: '新的');
      await backup.saved;
      final again = BackupSettings();
      await again.keepIn(filesOf(again));
      expect(again.privateUnread, isFalse);
      expect(again.phoneFolder, 'content://tree/new');
    });
  });

  test('LOW-4 (review 124): only the Keystore\'s key-invalidated is a key '
      'gone for good', () {
    expect(
      StateFiles.keyGone(PlatformException(code: 'key-invalidated')),
      isTrue,
    );
    expect(StateFiles.keyGone(PlatformException(code: 'keystore')), isFalse);
    expect(StateFiles.keyGone(StateError('keystore busy')), isFalse);
  });

  test('LOW-3 (review 120): the reminder says which backups are not set, '
      'not that there is none', () {
    expect(BackupWords.nudgeTitle, '還沒設定雲端硬碟或資料夾備份');
    expect(BackupWords.nudgeTitle, isNot(contains('任何')));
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

/// The phone's Keystore, refusing to open anything while [refuse]: one
/// busy at the start; while [gone], its key is gone for good, as
/// `KeystoreHandler.kt` says it.
final class _Refusing implements DeviceKeyWrapper {
  var refuse = false;
  var gone = false;

  @override
  Future<List<int>> wrap(List<int> secret, List<int> context) =>
      MemoryKeystore.instance.wrap(secret, context);

  @override
  Future<List<int>> unwrap(List<int> wrapped, List<int> context) {
    if (gone) throw PlatformException(code: 'key-invalidated');
    if (refuse) throw StateError('keystore busy');
    return MemoryKeystore.instance.unwrap(wrapped, context);
  }
}
