import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:core/foundation_values.dart' show UtcInstant;
import 'package:core/app_core.dart' show FixedClock;
import 'package:design/theme.dart';
import 'package:design/design_system.dart';
import 'package:expense_tracker/src/core/messages/backup_messages.dart';
import 'package:expense_tracker/src/core/time/app_clock.dart';
import 'package:expense_tracker/src/features/backup/model/backup_settings.dart';
import 'package:expense_tracker/src/features/backup/model/backup_manager.dart';
import 'package:expense_tracker/src/features/backup/model/drive_backup.dart';
import 'package:expense_tracker/src/features/backup/model/drive_sync.dart';
import 'package:expense_tracker/src/features/backup/model/phone_backup.dart';
import 'package:expense_tracker/src/features/backup/ui/backup_hero.dart';
import 'package:expense_tracker/src/features/backup/ui/backup_section.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_drive.dart';
import '../../../support/fake_folder.dart';
import '../../../support/places.dart';

/// The ledger's keys, answering as told.
final class _Keys implements BackupManager {
  @override
  var hasPassword = false;
  @override
  var recoveryGiven = false;

  /// What exporting does: saved, cancelled, or this error.
  var saves = true;
  Exception? exportFails;
  Exception? restoreFails;
  var exports = 0;
  var restores = 0;

  @override
  DateTime? exportedAt;

  ({int count, int bytes})? own;
  var counted = 0;

  @override
  final BackupsChanged ownBackupsChanged = BackupsChanged();

  @override
  Future<({int count, int bytes})?> ownBackups() async {
    counted++;
    return own;
  }

  @override
  Future<bool> exportBackup() async {
    exports++;
    if (exportFails case final error?) throw error;
    if (saves) exportedAt = DateTime.now();
    return saves;
  }

  /// How many codes were made; each waits for [holdCode] when set, and
  /// is given once made, as `UnseenRecovery.rotate` marks it.
  var made = 0;
  Completer<void>? holdCode;

  @override
  Future<String> newRecoveryCode() async {
    made++;
    await holdCode?.future;
    recoveryGiven = true;
    return 'ABCD-EFGH-JKMN-PQRS';
  }

  /// How many times a new code was put away (存好了).
  var seen = 0;

  @override
  Future<void> recoverySeen(String code) async => seen++;

  @override
  Future<String> restoreAnother() async {
    restores++;
    if (restoreFails case final error?) throw error;
    return 'kept.etbk';
  }

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} is not used by 備份與還原');
}

/// A backup file held in memory, as Drive is sent it: its length and
/// bytes come back at once, with no file read, so the Drive tests step on
/// the fake clock alone and no load on the host can outrun them.
final class _MemoryBackup implements File {
  static final _bytes = Uint8List.fromList(const [0x78]);

  @override
  String get path => '記帳本.etbk';

  @override
  Uri get uri => Uri.file(path);

  @override
  Future<int> length() async => _bytes.length;

  @override
  Future<Uint8List> readAsBytes() async => _bytes;

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName} is not sent to Drive');
}

/// What the Drive tests back up: the file in memory.
Future<void> _toDrive(
  Future<void> Function(File file) use, {
  bool withPhotos = true,
}) => use(_MemoryBackup());

void main() {
  late Directory directory;
  late _Keys keys;
  late BackupSettings preferences;

  setUp(() {
    directory = Directory.systemTemp.createTempSync('backup-section-');
    keys = _Keys();
    preferences = BackupSettings();
  });
  tearDown(() => directory.deleteSync(recursive: true));

  /// A backup file to send, as the ledger writes one.
  Future<void> withBackup(
    Future<void> Function(File file) use, {
    bool withPhotos = true,
  }) async {
    final file = File('${directory.path}/記帳本.etbk')..writeAsStringSync('x');
    await use(file);
  }

  DriveSync drive({bool allowed = true}) => DriveSync(
    DriveBackup(
      FakeDrive(),
      token: ({required interactive}) async => allowed ? 'token' : null,
      forget: (_) async {},
    ),
    preferences,
    withBackup: _toDrive,
    revision: () => 1,
    ledger: 'L1',
  );

  PhoneBackup phone(FakeFolder folder) => PhoneBackup(
    folder,
    preferences,
    withBackup: (use) => withBackup(use),
    revision: () => 1,
    ledger: 'L1',
  );

  Future<void> open(
    WidgetTester tester, {
    DriveSync? drive,
    PhoneBackup? phone,
  }) async {
    tester.view.physicalSize = const Size(400, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: Scaffold(
          body: SingleChildScrollView(
            child: BackupSection(
              backupManager: keys,
              drive: drive,
              phone: phone,
              preferences: preferences,
            ),
          ),
        ),
      ),
    );
    // The backups the app keeps, counted away from the build.
    await tester.pump();
  }

  /// Lets the files a backup reads and writes finish, then the screen.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 5; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pumpAndSettle();
    }
  }

  /// The Drive tests' steps: every port is a fake that answers at once,
  /// so the screen settles on the fake clock alone, with no real wait.
  Future<void> step(WidgetTester tester) => tester.pumpAndSettle();

  /// The tick that turns a way of backing up on or off.
  Finder tick(String title) =>
      find.byWidgetPredicate((w) => w is TickSwitch && w.label == title);

  /// Presses what a screen reader calls [words], the last one when a
  /// sheet repeats a page's words.
  Future<void> tap(WidgetTester tester, String words) async {
    await go(tester, ['^$words']);
    await settle(tester);
  }

  group('匯出一份', () {
    testWidgets('without a password, the first time shows a recovery code', (
      tester,
    ) async {
      await open(tester);
      expect(find.text('沒有自動備份'), findsOneWidget);
      await tap(tester, '匯出一份');
      expect(find.text('新的救援碼'), findsOneWidget);
      expect(find.textContaining('在新手機還原這份備份時要輸入它'), findsOneWidget);
      // Kept sealed until put away (review 141 MED-1).
      expect(keys.seen, 0);
      await tap(tester, '存好了');
      expect(keys.seen, 1);
      expect(keys.exports, 1);

      // Given once: the next export keeps it.
      await tap(tester, '匯出一份');
      expect(find.text('新的救援碼'), findsNothing);
      expect(find.text('已匯出備份檔，還原時輸入你抄下的救援碼'), findsOneWidget);
    });

    testWidgets('review 147 LOW-1: tapped twice while the code is made, '
        'one code, one panel', (tester) async {
      final hold = keys.holdCode = Completer<void>();
      await open(tester);
      await go(tester, ['^匯出一份']);
      await go(tester, ['^匯出一份']);
      hold.complete();
      await settle(tester);
      expect(keys.made, 1);
      expect(keys.exports, 1);
      expect(find.text('新的救援碼'), findsOneWidget);
      await tap(tester, '存好了');
      // Free again once done.
      await tap(tester, '匯出一份');
      expect(keys.exports, 2);
      expect(keys.made, 1);
    });

    testWidgets('cancelled, the new code is shown all the same', (
      tester,
    ) async {
      keys.saves = false;
      await open(tester);
      await tap(tester, '匯出一份');
      expect(find.textContaining('之前的救援碼不再適用'), findsOneWidget);
    });

    testWidgets('review 134 #5: says how many backups the app keeps on the '
        'phone', (tester) async {
      await open(tester);
      expect(find.textContaining('手機裡還自動留著'), findsNothing);
      keys.own = (count: 20, bytes: 3 * 1024 * 1024 ~/ 2);
      await tester.pumpWidget(const SizedBox());
      await open(tester);
      expect(find.textContaining('手機裡還自動留著 20 份（1.5 MB）'), findsOneWidget);
    });

    testWidgets('review 137 #5: the count is made away from the build, '
        'counted again once a backup is made, and none shown when it '
        'cannot be counted', (tester) async {
      keys
        ..hasPassword = true
        ..own = (count: 2, bytes: 1024 * 1024);
      await open(tester);
      expect(find.textContaining('留著 2 份（'), findsOneWidget);
      keys.own = (count: 3, bytes: 2 * 1024 * 1024);
      await tap(tester, '匯出一份');
      expect(find.textContaining('留著 3 份（2.0 MB）'), findsOneWidget);
      keys.own = null;
      await tester.pumpWidget(const SizedBox());
      await open(tester);
      expect(find.textContaining('手機裡還自動留著'), findsNothing);
    });

    testWidgets('review 139 LOW-5, 142 LOW-7: counted again once the '
        'manager tells its backups changed, even after the app came back '
        'to the front; not each time the section is drawn anew, nor on '
        'coming back alone', (tester) async {
      keys.own = (count: 2, bytes: 1024 * 1024);
      await open(tester);
      expect(keys.counted, 1);
      // Drawn anew, nothing made: not counted again.
      await open(tester);
      expect(keys.counted, 1);
      // Back to the front while the weekly backup is still written: the
      // count then would be the old one, and is not taken.
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.paused);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(keys.counted, 1);
      // The backup written: counted again.
      keys.own = (count: 3, bytes: 2 * 1024 * 1024);
      keys.ownBackupsChanged.changed();
      await tester.pump();
      await tester.pump();
      expect(keys.counted, 2);
      expect(find.textContaining('留著 3 份（2.0 MB）'), findsOneWidget);
    });

    testWidgets('with a password, no code', (tester) async {
      keys.hasPassword = true;
      await open(tester);
      await tap(tester, '匯出一份');
      expect(find.text('新的救援碼'), findsNothing);
      expect(find.text('已匯出備份檔'), findsOneWidget);
    });

    testWidgets('after an export the page no longer says 還沒有備份 (F46)', (
      tester,
    ) async {
      keys.hasPassword = true;
      await open(tester);
      expect(find.text('還沒有備份'), findsOneWidget);
      await tap(tester, '匯出一份');
      expect(find.text('還沒有備份'), findsNothing);
      expect(find.textContaining('上次 今天 '), findsOneWidget);
      // No automatic backup is on, which it still says.
      expect(find.text('沒有自動備份'), findsOneWidget);
    });

    testWidgets('a failure is said', (tester) async {
      keys
        ..hasPassword = true
        ..exportFails = const FileSystemException('disk full');
      await open(tester);
      await tap(tester, '匯出一份');
      expect(find.text('匯出失敗，可在診斷匯出詳細資料'), findsOneWidget);
    });
  });

  group('還原', () {
    testWidgets('asks first, and nothing happens on 取消', (tester) async {
      await open(tester);
      await tap(tester, '還原');
      expect(find.textContaining('目前的帳本會先留一份備份'), findsOneWidget);
      await tap(tester, '取消');
      expect(keys.restores, 0);
      await tap(tester, '還原');
      await tap(tester, '選擇備份');
      expect(keys.restores, 1);
    });

    testWidgets('a restore that cannot start says why', (tester) async {
      keys.restoreFails = const FileSystemException('no room');
      await open(tester);
      await tap(tester, '還原');
      await tap(tester, '選擇備份');
      expect(find.text('沒有開始還原，可在診斷匯出詳細資料'), findsOneWidget);
    });
  });

  group('Google 雲端硬碟', () {
    testWidgets('linking a ledger without a password shows the code made '
        'for it, put away only by 存好了 (review 141 MED-1)', (tester) async {
      final sync = drive();
      addTearDown(sync.dispose);
      await open(tester, drive: sync);
      await tester.tap(tick('Google 雲端硬碟'));
      await step(tester);
      expect(find.text('新的救援碼'), findsOneWidget);
      expect(keys.seen, 0);
      await tap(tester, '存好了');
      expect(keys.seen, 1);
    });

    testWidgets('review 147 LOW-1: the tick tapped twice while the code is '
        'made makes one', (tester) async {
      final hold = keys.holdCode = Completer<void>();
      final sync = drive();
      addTearDown(sync.dispose);
      await open(tester, drive: sync);
      await tester.tap(tick('Google 雲端硬碟'));
      await tester.pump();
      await tester.tap(tick('Google 雲端硬碟'));
      await tester.pump();
      hold.complete();
      await step(tester);
      expect(keys.made, 1);
      expect(find.text('新的救援碼'), findsOneWidget);
    });

    testWidgets('linking sends the first backup and says when', (tester) async {
      keys.hasPassword = true;
      final sync = drive();
      addTearDown(sync.dispose);
      await open(tester, drive: sync);
      await tester.tap(tick('Google 雲端硬碟'));
      await step(tester);
      expect(sync.linked, isTrue);
      expect(find.text('已備份到雲端硬碟，之後有變動每天一次'), findsOneWidget);
      expect(find.text('上次備份'), findsWidgets);
      expect(find.textContaining('今天'), findsWidgets);
      expect(find.text('沒有自動備份'), findsNothing);
      // Which Google account it goes to (F90).
      expect(find.text('帳號'), findsOneWidget);
      expect(find.text('me@example.com'), findsOneWidget);

      // One more at once, and when they go by themselves (A56, G05): one
      // button to a screen reader, without its › (G26).
      expect(find.textContaining('· 每天自動一次'), findsOneWidget);
      expect(find.bySemanticsLabel(RegExp(r'^現在備份，.*每天自動一次$')), findsOneWidget);
      expect(find.bySemanticsLabel('收據照片'), findsOneWidget);
      await tester.tap(find.byKey(Keys.backUpNow));
      await step(tester);
      expect(find.text('已備份到雲端硬碟'), findsOneWidget);

      // Stopping asks first, and leaves what is on Drive.
      await tester.tap(tick('Google 雲端硬碟'));
      await step(tester);
      await go(tester, ['^停止']);
      await step(tester);
      expect(sync.linked, isFalse);
      expect(find.text('已停止雲端硬碟備份'), findsOneWidget);
      expect(find.text('沒有自動備份'), findsOneWidget);
    });

    testWidgets('with the photos, backups wait for Wi-Fi unless the person '
        'turns that off (AND-05)', (tester) async {
      preferences.update(driveLinked: true, drivePhotos: true);
      var onWifi = false;
      var sent = 0;
      final sync = DriveSync(
        DriveBackup(
          FakeDrive(),
          token: ({required interactive}) async => 'token',
          forget: (_) async {},
        ),
        preferences,
        withBackup: (use, {withPhotos = true}) async {
          sent++;
          await _toDrive(use);
        },
        revision: () => 1,
        ledger: 'L1',
        unmetered: () async => onWifi,
      );
      addTearDown(sync.dispose);
      await open(tester, drive: sync);
      expect(find.text('連 Wi-Fi 時一起備份'), findsOneWidget);
      // On mobile data: waits.
      expect(await sync.backUpIfDue(), isFalse);
      expect(sent, 0);

      await tester.tap(find.byKey(Keys.photosOnWifi));
      await tester.pump();
      expect(preferences.photosOnWifi, isFalse);
      expect(find.text('任何網路都一起備份'), findsOneWidget);
      // Now it goes on mobile data too.
      expect(await sync.backUpIfDue(), isTrue);
      expect(sent, 1);
    });

    testWidgets('a sign-in turned down links nothing', (tester) async {
      keys.hasPassword = true;
      final sync = drive(allowed: false);
      addTearDown(sync.dispose);
      await open(tester, drive: sync);
      await tester.tap(tick('Google 雲端硬碟'));
      await step(tester);
      expect(sync.linked, isFalse);
      expect(find.text('沒有連結 Google 雲端硬碟'), findsOneWidget);
    });
  });

  group('存到資料夾', () {
    testWidgets('says which folders Android allows, then backs up into one', (
      tester,
    ) async {
      final folder = FakeFolder();
      final backup = phone(folder);
      addTearDown(backup.dispose);
      await open(tester, phone: backup);
      await tester.tap(tick('存到資料夾'));
      await settle(tester);
      expect(find.textContaining('「下載」和最外層不能選'), findsOneWidget);
      await tap(tester, '選資料夾');
      expect(find.text('已備份到「備份」，之後每週自動備份'), findsOneWidget);
      expect(folder.files, hasLength(1));
      expect(backup.daily, isFalse);
      // A choice, not a change at once (A56, F94).
      await tap(tester, '多久一次');
      expect(backup.daily, isFalse);
      await tap(tester, '每天');
      expect(backup.daily, isTrue);
      expect(find.textContaining('每天'), findsWidgets);

      await tester.tap(tick('存到資料夾'));
      await settle(tester);
      await tap(tester, '停止');
      expect(backup.on, isFalse);
      expect(find.text('已停止備份到手機資料夾'), findsOneWidget);
    });

    testWidgets('a folder Android will not keep asks to choose again', (
      tester,
    ) async {
      final folder = FakeFolder()..rejects = true;
      final backup = phone(folder);
      addTearDown(backup.dispose);
      await open(tester, phone: backup);
      await tester.tap(tick('存到資料夾'));
      await settle(tester);
      await tap(tester, '選資料夾');
      expect(find.textContaining('這個位置不能用'), findsOneWidget);
      folder.rejects = false;
      await tap(tester, '重新選');
      expect(backup.on, isTrue);
      expect(find.textContaining('已備份到「備份」'), findsOneWidget);
    });

    testWidgets('R37: a folder that refuses is said on its card with '
        '重新選擇; choosing a folder takes it away', (tester) async {
      final folder = FakeFolder();
      final backup = phone(folder);
      addTearDown(backup.dispose);
      await tester.runAsync(backup.choose);
      folder.allowedNow = false;
      await open(tester, phone: backup);
      await settle(tester);
      expect(find.text('沒有這個資料夾的存取權，請重新選擇'), findsOneWidget);
      expect(find.text('重新選擇'), findsOneWidget);
      folder.allowedNow = true;
      await tester.tap(find.byKey(Keys.chooseFolderAgain));
      await settle(tester);
      await tap(tester, '選資料夾');
      expect(find.text('已備份到「備份」，之後每週自動備份'), findsOneWidget);
      expect(find.text('沒有這個資料夾的存取權，請重新選擇'), findsNothing);
      expect(backup.denied, isFalse);
    });

    testWidgets('取消 at the rules opens no chooser', (tester) async {
      final backup = phone(FakeFolder());
      addTearDown(backup.dispose);
      await open(tester, phone: backup);
      await tester.tap(tick('存到資料夾'));
      await settle(tester);
      await tap(tester, '取消');
      expect(backup.on, isFalse);
    });
  });

  group('上次備份', () {
    // Noon, 2026-11-23, on the phone's clock.
    final now = DateTime(2026, 11, 23, 12);
    Future<void> hero(WidgetTester tester, DateTime at) async {
      AppClock.use(FixedClock(UtcInstant(now.toUtc())));
      addTearDown(AppClock.reset);
      await tester.pumpWidget(
        MaterialApp(
          theme: appTheme(),
          home: Scaffold(body: BackupHero(at: at, on: true, stale: true)),
        ),
      );
    }

    testWidgets('five days without a backup says so', (tester) async {
      await hero(tester, now.subtract(const Duration(days: 5)));
      expect(find.text('已經 5 天沒備份'), findsOneWidget);
    });

    for (final (ahead, name) in [
      (const Duration(hours: 3), 'hours'),
      (const Duration(days: 2), 'days'),
    ]) {
      testWidgets('review 159 R159-10: a backup noted $name after the '
          "phone's clock (COR-02) asks to check the time, with no count of "
          'days', (tester) async {
        await hero(tester, now.add(ahead));
        expect(find.textContaining('沒備份'), findsNothing);
        expect(find.text(BackupWords.checkClock), findsOneWidget);
        expect(find.textContaining('上次 '), findsOneWidget);
      });
    }
  });
}
