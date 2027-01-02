// When a way of backing up counts as late, and what it says of it: only one
// that is on, had something to back up and was tried.
import 'dart:async';
import 'dart:io';

import 'package:core/app_core.dart' show FixedClock;
import 'package:core/foundation_values.dart' show UtcInstant;
import 'package:expense_tracker/src/core/messages/backup_messages.dart';
import 'package:expense_tracker/src/core/time/app_clock.dart';
import 'package:expense_tracker/src/features/backup/model/backup_settings.dart';
import 'package:expense_tracker/src/features/backup/model/backup_standing.dart';
import 'package:expense_tracker/src/features/backup/model/drive_backup.dart';
import 'package:expense_tracker/src/features/backup/model/drive_sync.dart';
import 'package:expense_tracker/src/features/backup/model/phone_backup.dart';
import 'package:expense_tracker/src/features/backup/ui/backup_hero.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_drive.dart';
import '../../../support/fake_folder.dart';

final _now = DateTime(2027, 1, 1, 9);

void main() {
  late BackupSettings settings;
  late FakeFolder folder;
  late bool signedIn;
  late bool wifi;

  setUp(() {
    AppClock.use(FixedClock(UtcInstant(_now.toUtc())));
    settings = BackupSettings();
    folder = FakeFolder();
    signedIn = true;
    wifi = false;
  });
  tearDown(AppClock.reset);

  DateTime daysAgo(int days) => _now.subtract(Duration(days: days));

  DriveSync drive({Future<String?> Function()? token, bool open = true}) {
    final sync = DriveSync(
      DriveBackup(
        FakeDrive(),
        token: ({required interactive}) async =>
            token == null ? (signedIn ? 'token' : null) : await token(),
        forget: (_) async {},
      ),
      settings,
      withBackup: (use, {withPhotos = true}) => use(File('unused.etbk')),
      revision: () => 9,
      ledger: 'L1',
      unmetered: () async => wifi,
    );
    if (open) addTearDown(sync.dispose);
    return sync;
  }

  PhoneBackup phone() {
    final backups = PhoneBackup(
      folder,
      settings,
      withBackup: (use) => use(File('unused.etbk')),
      revision: () => 9,
      ledger: 'L1',
    );
    addTearDown(backups.dispose);
    return backups;
  }

  /// What is said of [late], and why.
  (String, String?)? said(LateBackup? late) =>
      late == null ? null : (lateTitle(late), late.why);

  /// Drive linked, its photos waiting for Wi-Fi, last sent at [last].
  void waiting(DateTime last) => settings
    ..driveLink(daysAgo(60))
    ..driveBackup(last, 1)
    ..update(drivePhotos: true);

  group('Google Drive', () {
    test('is late from the fourth day on', () async {
      for (final (days, late) in [
        (3, null),
        (4, ('雲端硬碟已經 4 天沒備份', '收據照片在等 Wi-Fi')),
      ]) {
        waiting(daysAgo(days));
        final sync = drive();
        await sync.backUpIfDue();
        expect(said(sync.lateAt(_now)), late, reason: '$days days');
      }
    });

    test(
      "is not late before this opening's own try, nor while one goes up",
      () async {
        settings
          ..driveLink(daysAgo(60))
          ..driveBackup(daysAgo(40), 1);
        final answer = Completer<String?>();
        final sync = drive(token: () => answer.future);
        expect(sync.lateAt(_now), isNull);
        final sending = expectLater(
          sync.backUpIfDue(),
          throwsA(isA<DriveException>()),
        );
        await pumpEventQueue();
        expect(sync.busy, isTrue);
        expect(sync.lateAt(_now), isNull);
        answer.complete(null);
        await sending;
        expect(said(sync.lateAt(_now)), (
          '雲端硬碟已經 40 天沒備份',
          BackupWords.driveNotAllowed,
        ));
      },
    );

    test('no longer says it waits for Wi-Fi once the photos may go on any '
        'network, or stay out', () async {
      for (final let in <void Function(DriveSync)>[
        (sync) => sync.setPhotosOnWifi(false),
        (sync) => settings.update(drivePhotos: false),
      ]) {
        settings.update(photosOnWifi: true);
        waiting(daysAgo(40));
        final sync = drive();
        await sync.backUpIfDue();
        expect(said(sync.lateAt(_now))?.$2, '收據照片在等 Wi-Fi');
        let(sync);
        expect(said(sync.lateAt(_now)), ('雲端硬碟已經 40 天沒備份', null));
      }
    });

    test('linked, but none got through yet: said once a try failed', () async {
      settings.driveLink(daysAgo(1));
      signedIn = false;
      final sync = drive();
      expect(sync.lateAt(_now), isNull);
      await expectLater(sync.backUpIfDue(), throwsA(isA<DriveException>()));
      expect(said(sync.lateAt(_now)), (
        '雲端硬碟還沒有備份',
        BackupWords.driveNotAllowed,
      ));
    });

    test("one noted after the phone's clock asks to check the time", () async {
      waiting(_now.add(const Duration(days: 2)));
      final sync = drive();
      await sync.backUpIfDue();
      expect(said(sync.lateAt(_now)), ('雲端硬碟：請檢查手機時間', '收據照片在等 Wi-Fi'));
    });

    test('asked of a book locked meanwhile, it ends without a word', () async {
      // The ledger at revision 1 waits for Wi-Fi, at 9 is backed up.
      for (final revision in [1, 9]) {
        waiting(daysAgo(40));
        settings.driveBackup(daysAgo(40), revision);
        final sync = drive(open: false)..dispose();
        expect(await sync.backUpIfDue(), isFalse, reason: '$revision');
      }
    });

    test('unlinked, nothing is said of it', () async {
      waiting(daysAgo(40));
      final sync = drive();
      await sync.backUpIfDue();
      await sync.unlink();
      expect(sync.lateAt(_now), isNull);
    });
  });

  test('the folder is late by its own rhythm: weekly from the tenth day on, '
      'daily from the fourth', () async {
    for (final (daily, days, late) in [
      (false, 9, null),
      (false, 10, '資料夾已經 10 天沒備份'),
      (true, 3, null),
      (true, 4, '資料夾已經 4 天沒備份'),
    ]) {
      settings
        ..phoneFolderSet('content://tree/backups', name: '備份')
        ..update(phoneDaily: daily)
        ..phoneBackup(daysAgo(days), 1);
      folder.allowedNow = false;
      final backups = phone();
      expect(backups.lateAt(_now), isNull);
      expect(await backups.backUpIfDue(), isFalse);
      expect(
        said(backups.lateAt(_now)),
        late == null ? null : (late, BackupWords.folderDenied),
        reason: '$days days, daily: $daily',
      );
    }
  });

  test('the last backup counts as late only when every way is, and none was '
      'taken out by hand since', () async {
    waiting(daysAgo(40));
    final sync = drive();
    await sync.backUpIfDue();
    BackupStanding at({PhoneBackup? phone, DateTime? byHand}) =>
        BackupStanding.of(drive: sync, phone: phone, now: _now, byHand: byHand);
    expect(at().latest, daysAgo(40));
    expect(at().stale, isTrue);
    expect(lateLines(at()), ['收據照片在等 Wi-Fi']);

    final exported = at(byHand: daysAgo(1));
    expect(exported.latest, daysAgo(1));
    expect(exported.stale, isFalse);
    expect(lateLines(exported), ['雲端硬碟已經 40 天沒備份，收據照片在等 Wi-Fi']);

    settings
      ..phoneFolderSet('content://tree/backups', name: '備份')
      ..phoneBackup(_now, 9);
    final beside = at(phone: phone());
    expect(beside.latest, _now);
    expect(beside.stale, isFalse);
    expect(lateLines(beside), ['雲端硬碟已經 40 天沒備份，收據照片在等 Wi-Fi']);
  });

  test('with no way on, nothing is late', () {
    final standing = BackupStanding.of(
      drive: drive(),
      phone: phone(),
      now: _now,
    );
    expect(standing.on, isFalse);
    expect(standing.stale, isFalse);
    expect(standing.late, isEmpty);
  });
}
