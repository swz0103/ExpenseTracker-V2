import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:expense_tracker/src/app/demo/seed_lottery.dart';
import 'package:expense_tracker/src/app/saved_choices.dart';
import 'package:expense_tracker/src/core/diagnostics/error_log.dart';
import 'package:expense_tracker/src/core/platform/background_plan.dart';
import 'package:expense_tracker/src/core/platform/memory_keystore.dart';
import 'package:expense_tracker/src/core/platform/preference_choices.dart';
import 'package:expense_tracker/src/core/platform/preferences.dart';
import 'package:expense_tracker/src/features/backup/model/backup_settings.dart';
import 'package:expense_tracker/src/features/accounts/model/account_settings.dart';
import 'package:expense_tracker/src/features/lock/model/lock_settings.dart';
import 'package:expense_tracker/src/features/captures/model/capture_settings.dart';
import 'package:expense_tracker/src/features/captures/model/mail_settings.dart';
import 'package:expense_tracker/src/features/lottery/model/lottery_numbers.dart';
import 'package:expense_tracker/src/features/overview/model/overview_settings.dart';
import 'package:expense_tracker/src/features/rates/model/rates_kept.dart';
import 'package:expense_tracker/src/features/reminders/model/reminder_settings.dart';
import 'package:expense_tracker/src/features/settings/model/update_settings.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault/backup_security.dart' show DeviceKeyWrapper;

import '../support/keystores.dart';

/// The person's choices as the app opens them at its start: each part in
/// its feature's files, the private ones sealed, what the background jobs
/// are handed, and who is told of a change.
void main() {
  late Directory directory;
  setUp(() => directory = Directory.systemTemp.createTempSync('choices-'));
  tearDown(() => directory.deleteSync(recursive: true));

  /// The choices in [directory], as the app opens them at its start.
  /// Whatever opening writes is written before they are used.
  Future<SavedChoices> open({DeviceKeyWrapper? keystore}) async {
    final choices = await SavedChoices.open(directory, keystore: keystore);
    await choices.saved;
    return choices;
  }

  /// Makes [change] to the choices in [directory], and waits until it is
  /// written.
  Future<void> change(void Function(SavedChoices choices) change) async {
    final choices = await open();
    change(choices);
    await choices.saved;
  }

  File settings(String name) => File('${directory.path}/settings/$name');
  Map<String, Object?> plain(String part) =>
      jsonDecode(settings('$part.json').readAsStringSync())
          as Map<String, Object?>;
  String everyPlain() => [
    for (final f in Directory('${directory.path}/settings').listSync())
      if (f is File && f.path.endsWith('.json')) f.readAsStringSync(),
  ].join();

  test('each choice is kept in its feature\'s file and read back', () async {
    await change((c) {
      c.app.update(
        appearance: Appearance.dark,
        highContrast: true,
        vibration: Vibration.light,
      );
      c.reminders.update(
        dailyNudge: true,
        nudgeHour: 22,
        nudgeMinute: 45,
        exactReminders: true,
      );
      c.backup.update(phoneDaily: true);
      c.lock.update(autoLock: AutoLock.never);
      c.overview.update(widgetFigures: WidgetFigures.percent);
      c.overview.overviewSet(['flow', '!daily']);
      c.updates.update(updateChecks: false);
    });
    await change(
      (c) => c.backup.phoneFolderSet('content://tree/b', name: '備份'),
    );
    final again = await open();
    expect(again.reminders.nudgeMinute, 45);
    expect(again.reminders.exactReminders, isTrue);
    expect(again.backup.phoneDaily, isTrue);
    expect(
      (again.backup.phoneFolder, again.backup.phoneFolderName),
      ('content://tree/b', '備份'),
    );
    expect(again.app.appearance, Appearance.dark);
    expect(again.app.highContrast, isTrue);
    expect(again.app.vibration, Vibration.light);
    expect(again.reminders.dueAlerts, isFalse);
    expect(again.reminders.dailyNudge, isTrue);
    expect(again.reminders.nudgeHour, 22);
    expect(again.lock.autoLock, AutoLock.never);
    expect(again.overview.widgetFigures, WidgetFigures.percent);
    expect(again.overview.overview, ['flow', '!daily']);
    expect(again.updates.updateChecks, isFalse);
    // Each in its own file.
    expect(plain('lock'), {'autoLock': 'never'});
    expect(plain('reminders')['nudgeHour'], 22);
    expect(plain('app').keys, isNot(contains('nudgeHour')));
  });

  test(
    'backups with photos wait for Wi-Fi until the person says otherwise',
    () async {
      expect((await open()).backup.photosOnWifi, isTrue);
      await change((c) => c.backup.update(photosOnWifi: false));
      expect((await open()).backup.photosOnWifi, isFalse);
      expect(plain('backup')['photosOnWifi'], isFalse);
      File('${directory.path}/preferences.json')
          .writeAsStringSync('{"drivePhotos": true}');
      expect((await open()).backup.photosOnWifi, isTrue);
    },
  );

  test('隱藏金額 is off until chosen, and the choice is kept', () async {
    expect((await open()).overview.amountsHidden, isFalse);
    final choices = await open();
    var told = 0;
    choices.overview
        .watch(const {OverviewTopic.amountsHidden})
        .addListener(() => told++);
    choices.overview.update(amountsHidden: true);
    expect(told, 1);
    await choices.saved;
    expect((await open()).overview.amountsHidden, isTrue);
    // A file written before the setting existed reads as off.
    settings('overview.json').writeAsStringSync('{}');
    expect((await open()).overview.amountsHidden, isFalse);
  });

  test('自動上鎖 is 5 分鐘 until chosen, and the choice is kept', () async {
    expect((await open()).lock.autoLock, AutoLock.fiveMinutes);
    var told = 0;
    final choices = await open();
    choices.lock.watch(const {LockTopic.lock}).addListener(() => told++);
    choices.lock.update(autoLock: AutoLock.immediately);
    expect(told, 1);
    await choices.saved;
    expect((await open()).lock.autoLock, AutoLock.immediately);
    // Another setting changed leaves it as chosen, and tells it nothing.
    choices.reminders.update(dailyNudge: true);
    expect(told, 1);
    await choices.saved;
    expect((await open()).lock.autoLock, AutoLock.immediately);
    // A file written before the setting existed, or naming a choice this
    // version does not have, reads as 5 分鐘.
    settings('lock.json').writeAsStringSync('{}');
    expect((await open()).lock.autoLock, AutoLock.fiveMinutes);
    settings('lock.json').writeAsStringSync('{"autoLock": "tenSeconds"}');
    expect((await open()).lock.autoLock, AutoLock.fiveMinutes);
  });

  test('a save leaves one whole file behind', () async {
    final choices = await open();
    choices.app.update(vibration: Vibration.off);
    choices.backup.driveBackup(DateTime.utc(2026, 10, 27), 4);
    await choices.saved;
    bool halfWritten(FileSystemEntity f) => f.path.endsWith('.new');
    expect(directory.listSync(recursive: true).where(halfWritten), isEmpty);
    // One a stop part way left is cleared when the files are next opened.
    final left = File('${settings('app.json').path}.12345.new')
      ..writeAsStringSync('{');
    final job = File('${directory.path}/background.json.678.new')
      ..writeAsStringSync('{');
    await open();
    expect(left.existsSync(), isFalse);
    expect(job.existsSync(), isFalse);
    final again = await open();
    expect(again.app.vibration, Vibration.off);
    expect(again.backup.driveRevision, 4);
  });

  test('one field of the wrong kind costs only itself', () async {
    // As a file from an older version, or one partly damaged: the Drive
    // stays linked though another setting cannot be read.
    File('${directory.path}/preferences.json').writeAsStringSync(
      '{"driveLinked":true,"haptics":"yes","nudgeHour":21.0,'
      '"nudgeMinute":"30","overview":["flow",3,"daily"],'
      '"phoneFolder":"content://tree/backups"}',
    );
    final read = await open();
    expect(read.backup.driveLinked, isTrue);
    expect(
      read.app.vibration,
      Vibration.standard,
      reason: 'not a yes or no: the default',
    );
    expect(read.reminders.nudgeHour, 21);
    expect(read.reminders.nudgeMinute, 0, reason: 'not a number: the default');
    expect(read.overview.overview, ['flow', 'daily']);
    expect(read.backup.phoneFolder, 'content://tree/backups');
  });

  group('what could name the person is sealed', () {
    const folder =
        'content://com.android.externalstorage.documents/tree/'
        'primary%3ADocuments%2F王小明';

    test('the account, the folder and the budgets told of are never in a '
        'plain file, and come back from the sealed parts', () async {
      await change((c) {
        c.backup
          ..driveAccountIs('alice@example.com')
          ..phoneFolderSet(folder, name: '王小明');
        c.reminders.budgetsTold({'2026-10|餐飲|80'}, const {});
      });
      final written = everyPlain();
      for (final secret in ['alice', 'example', '王小明', 'Documents', '餐飲']) {
        expect(written, isNot(contains(secret)), reason: secret);
      }
      expect(plain('backup').keys, isNot(contains('driveAccount')));
      for (final part in ['backup', 'reminders']) {
        expect(
          settings('$part.sealed').readAsStringSync(),
          isNot(contains('alice')),
        );
      }
      final again = await open();
      expect(again.backup.driveAccount, 'alice@example.com');
      expect(
        (again.backup.phoneFolder, again.backup.phoneFolderName),
        (folder, '王小明'),
      );
      expect(again.reminders.budgetAlerted, {'2026-10|餐飲|80'});
    });

    test('a file an older version wrote is sealed when it is opened', () async {
      File('${directory.path}/preferences.json').writeAsStringSync(
        jsonEncode({
          'appearance': 'dark',
          'driveAccount': 'alice@example.com',
          'phoneFolder': folder,
          'phoneFolderName': '王小明',
          'budgetAlerted': ['2026-10|餐飲|80'],
        }),
      );
      final opened = await open();
      expect(everyPlain(), isNot(contains('alice')));
      expect(everyPlain(), isNot(contains('王小明')));
      expect(plain('app')['appearance'], 'dark');
      // It was given an id that says nothing of it.
      final id = opened.backup.phoneFolderId;
      expect(id, isNotNull);
      expect(id, isNot(contains('Documents')));
      final again = await open();
      expect(again.backup.driveAccount, 'alice@example.com');
      expect(again.backup.phoneFolder, folder);
      expect(again.backup.phoneFolderId, id);
      expect(again.reminders.budgetAlerted, {'2026-10|餐飲|80'});
    });

    test('a Keystore that will not seal keeps them in memory, never in the '
        'plain file', () async {
      final choices = await SavedChoices.open(
        directory,
        keystore: RefusingKeystore(),
      );
      choices.backup.phoneFolderSet(folder, name: '王小明');
      final before = ErrorLog.instance.count;
      await choices.saved;
      expect(ErrorLog.instance.count, greaterThan(before));
      // Still chosen for this run.
      expect(choices.backup.phoneFolder, folder);
      expect(plain('backup').keys, isNot(contains('phoneFolder')));
      expect(everyPlain(), isNot(contains('王小明')));
      expect(settings('backup.sealed').existsSync(), isFalse);
    });

    test('a sealed part that no longer opens leaves the folder to choose '
        'again, and says so', () async {
      await change((c) => c.backup.phoneFolderSet(folder, name: '王小明'));
      settings('backup.sealed').writeAsStringSync('memory:gone');
      final before = ErrorLog.instance.count;
      final again = await open();
      expect(again.backup.phoneFolder, isNull);
      expect(ErrorLog.instance.count, before + 1);
      expect(ErrorLog.instance.entries.first.$2, startsWith('讀取設定：'));
      // Kept as it is, for a Keystore that failed only once, until a
      // folder is chosen again.
      again.backup.update(drivePhotos: true);
      await again.saved;
      expect(settings('backup.sealed').readAsStringSync(), 'memory:gone');
      again.backup.phoneFolderSet(folder, name: '王小明');
      await again.saved;
      expect(
        settings('backup.sealed').readAsStringSync(),
        isNot('memory:gone'),
      );
    });

    test('a Keystore that refuses once at the start is asked again', () async {
      final keystore = FlakyKeystore();
      final first = await open(keystore: keystore);
      first.backup.driveAccountIs('alice@example.com');
      await first.saved;
      keystore.refusals = 1;
      final again = await SavedChoices.open(directory, keystore: keystore);
      expect(again.backup.driveAccount, 'alice@example.com');
    });

    test('what is cleared while the sealed part did not open stays '
        'cleared at the next start', () async {
      final keystore = FlakyKeystore();
      final first = await open(keystore: keystore);
      first.backup
        ..driveAccountIs('alice@example.com')
        ..phoneFolderSet(folder, name: '王小明');
      await first.saved;
      // Both tries at the start refused: nothing private reads.
      keystore.refusals = 2;
      final unread = await SavedChoices.open(directory, keystore: keystore);
      expect(
        (unread.backup.driveAccount, unread.backup.phoneFolder),
        (null, null),
      );
      unread.backup
        ..driveLink(null)
        ..phoneFolderSet(null);
      await unread.saved;
      expect(settings('backup.sealed').existsSync(), isFalse);
      final later = await SavedChoices.open(directory, keystore: keystore);
      expect(
        (later.backup.driveAccount, later.backup.phoneFolder),
        (null, null),
      );
    });

    test('a budget notice noted while unread leaves the other sealed '
        'part for the next start', () async {
      final keystore = FlakyKeystore();
      final first = await open(keystore: keystore);
      first.backup.driveAccountIs('alice@example.com');
      await first.saved;
      final kept = settings('backup.sealed').readAsStringSync();
      keystore.refusals = 2;
      final unread = await SavedChoices.open(directory, keystore: keystore);
      unread.reminders.budgetsTold({'2026-10|b1|80'}, const {});
      await unread.saved;
      expect(settings('backup.sealed').readAsStringSync(), kept);
      final later = await SavedChoices.open(directory, keystore: keystore);
      expect(later.backup.driveAccount, 'alice@example.com');
      expect(later.reminders.budgetAlerted, {'2026-10|b1|80'});
    });

    test('one value cleared while unread writes the sealed part over '
        'with what is chosen now', () async {
      final keystore = FlakyKeystore();
      final first = await open(keystore: keystore);
      first.backup
        ..driveAccountIs('alice@example.com')
        ..phoneFolderSet(folder, name: '王小明');
      await first.saved;
      keystore.refusals = 2;
      final unread = await SavedChoices.open(directory, keystore: keystore);
      unread.backup
        ..phoneFolderSet(null)
        ..driveAccountIs('bob@example.com');
      await unread.saved;
      final later = await SavedChoices.open(directory, keystore: keystore);
      expect(
        (later.backup.driveAccount, later.backup.phoneFolder),
        ('bob@example.com', null),
      );
    });

    test('nothing private kept: no sealed part, and none asked of the '
        'Keystore', () async {
      final keystore = CountingKeystore();
      final choices = await open(keystore: keystore);
      choices.app.update(appearance: Appearance.dark);
      await choices.saved;
      expect(settings('backup.sealed').existsSync(), isFalse);
      expect(settings('reminders.sealed').existsSync(), isFalse);
      expect(keystore.wraps, 0);
      choices.backup.driveAccountIs('alice@example.com');
      await choices.saved;
      expect(settings('backup.sealed').existsSync(), isTrue);
      choices.backup.driveLink(null);
      await choices.saved;
      expect(settings('backup.sealed').existsSync(), isFalse);
    });

    test('the notices\' salt is made once, at its first use, kept '
        'sealed and never plain', () async {
      final keystore = CountingKeystore();
      final choices = await open(keystore: keystore);
      // Not made before it is asked for.
      expect(settings('reminders.sealed').existsSync(), isFalse);
      final salt = choices.reminders.noticeSalt;
      expect(choices.reminders.noticeSalt, salt);
      await choices.saved;
      expect(settings('reminders.sealed').existsSync(), isTrue);
      expect(everyPlain(), isNot(contains(salt.value)));
      expect(plain('reminders').keys, isNot(contains('noticeSalt')));
      final again = await open(keystore: keystore);
      expect(again.reminders.noticeSalt, salt);
      // Another install has its own.
      expect(ReminderSettings().noticeSalt, isNot(salt));
    });

    test('a Keystore that never seals keeps the salt plain, as '
        'the other private fields, the same at every start', () async {
      final choices = await open(keystore: RefusingKeystore());
      final salt = choices.reminders.noticeSalt;
      await choices.saved;
      expect(plain('reminders')['noticeSalt'], salt.value);
      expect(settings('reminders.sealed').existsSync(), isFalse);
      // Opened again and again, as the app at each start: the budgets'
      // notices keep their tags, so none is taken away and posted anew.
      for (var start = 0; start < 3; start++) {
        final again = await open(keystore: RefusingKeystore());
        expect(again.reminders.noticeSalt, salt, reason: 'start $start');
      }
    });

    test('a salt kept plain is sealed, and leaves the plain '
        'file, once the Keystore seals', () async {
      final refused = await open(keystore: RefusingKeystore());
      final salt = refused.reminders.noticeSalt;
      await refused.saved;
      final sealing = await open(keystore: CountingKeystore());
      expect(sealing.reminders.noticeSalt, salt);
      expect(plain('reminders').keys, isNot(contains('noticeSalt')));
      expect(everyPlain(), isNot(contains(salt.value)));
      expect(settings('reminders.sealed').existsSync(), isTrue);
      final later = await open(keystore: CountingKeystore());
      expect(later.reminders.noticeSalt, salt);
    });

    test('a salt made while the sealed part did not open is kept '
        'plain beside it, the same at the next start', () async {
      final keystore = FlakyKeystore();
      final first = await open(keystore: keystore);
      first.reminders.budgetsTold({'2026-10|b1|80'}, const {});
      await first.saved;
      final kept = settings('reminders.sealed').readAsStringSync();
      keystore.refusals = 2;
      final unread = await SavedChoices.open(directory, keystore: keystore);
      final salt = unread.reminders.noticeSalt;
      await unread.saved;
      // The sealed part stays for a Keystore that failed only this once.
      expect(settings('reminders.sealed').readAsStringSync(), kept);
      expect(plain('reminders')['noticeSalt'], salt.value);
      keystore.refusals = 2;
      final still = await SavedChoices.open(directory, keystore: keystore);
      expect(still.reminders.noticeSalt, salt);
      await still.saved;
    });

    test('a folder chosen gets a new id; the same one again keeps it', () {
      final backup = BackupSettings()..phoneFolderSet(folder, name: 'a');
      final first = backup.phoneFolderId;
      expect(first, isNotNull);
      backup.phoneFolderSet(folder, name: 'a');
      expect(backup.phoneFolderId, first);
      backup.phoneFolderSet('content://tree/other', name: 'b');
      expect(backup.phoneFolderId, isNot(first));
      backup.phoneFolderSet(null);
      expect(backup.phoneFolderId, isNull);
    });

    test('another folder or Drive account has none of the backups of the '
        'one before; the same folder again keeps them', () {
      final at = DateTime.utc(2026, 10, 28);
      final backup = BackupSettings()
        ..phoneFolderSet(folder, name: 'a')
        ..phoneBackup(at, 7)
        ..driveLink(at)
        ..driveBackup(at, 7)
        ..driveAccountIs('alice@example.com');
      backup.phoneFolderSet(folder, name: 'a');
      expect((backup.phoneBackedUp, backup.phoneRevision), (at, 7));
      backup.phoneFolderSet('content://tree/other', name: 'b');
      expect((backup.phoneBackedUp, backup.phoneRevision), (null, null));
      backup.driveLink(null);
      expect((backup.driveBackedUp, backup.driveRevision), (null, null));
      expect((backup.driveLinked, backup.driveAccount), (false, null));
    });
  });

  group('the background jobs are handed what they need, and no more', () {
    File handed() => File('${directory.path}/background.json');

    test(
      'Drive and the folder, the folder sealed, times in milliseconds',
      () async {
        await change((c) {
          c.backup
            ..driveLink(DateTime.utc(2026))
            ..update(photosOnWifi: false, phoneDaily: true)
            ..driveBackup(DateTime.utc(2026, 10, 28, 3, 4, 5, 123), 7)
            ..phoneFolderSet('content://tree/backups', name: '備份')
            ..phoneBackup(DateTime.utc(2026, 10, 28, 3, 4, 5, 123), 6)
            ..driveAccountIs('alice@example.com');
        });
        final text = handed().readAsStringSync();
        for (final secret in ['alice', 'content://', '備份']) {
          expect(text, isNot(contains(secret)), reason: secret);
        }
        final plan = jsonDecode(text) as Map<String, Object?>;
        final phone = plan['phone']! as Map<String, Object?>;
        final choices = await open();
        // 2026-10-28T03:04:05.123Z is 1,793,156,645,123 ms after 1970.
        expect(plan, {
          'v': 1,
          'updateChecks': true,
          'updateSkipped': null,
          'updateLaterUntil': null,
          'updateOpens': null,
          'drive': {
            'photos': false,
            'photosOnWifi': false,
            // 2026-01-01T00:00:00Z.
            'since': 1767225600000,
            'at': 1793156645123,
            'revision': 7,
          },
          'phone': {
            'folder': phone['folder'],
            'id': choices.backup.phoneFolderId,
            'daily': true,
            'at': 1793156645123,
            'revision': 6,
          },
        });
        // The folder opens for the job's use only.
        final sealed = base64.decode(phone['folder']! as String);
        expect(
          utf8.decode(
            await MemoryKeystore.instance.unwrap(
              sealed,
              utf8.encode(BackgroundPlan.folderContext),
            ),
          ),
          'content://tree/backups',
        );
        await expectLater(
          MemoryKeystore.instance.unwrap(sealed, utf8.encode('other')),
          throwsStateError,
        );
      },
    );

    test('unlinked and no folder: nothing of either; the update checks as '
        'chosen', () async {
      await change((c) => c.updates.update(updateChecks: false));
      expect(jsonDecode(handed().readAsStringSync()), {
        'v': 1,
        'updateChecks': false,
        'updateSkipped': null,
        'updateLaterUntil': null,
        'updateOpens': null,
        'drive': null,
        'phone': null,
      });
    });

    test('a version passed over or put off is handed over as it is chosen, '
        'so the daily look says nothing of it', () async {
      final choices = await open();
      handed().deleteSync();
      choices.updates.updateLater(skip: 412);
      await choices.saved;
      Map<String, Object?> plan() =>
          jsonDecode(handed().readAsStringSync()) as Map<String, Object?>;
      expect(
        (plan()['updateSkipped'], plan()['updateLaterUntil']),
        (412, null),
      );
      choices.updates.updateLater(until: DateTime.utc(2026, 10, 29));
      await choices.saved;
      // 2026-10-29T00:00:00Z is 1,793,232,000,000 ms after 1970.
      expect(
        (plan()['updateSkipped'], plan()['updateLaterUntil']),
        (412, 1793232000000),
      );
      // 更新後自動打開 too, turned on and off again.
      for (final on in [true, false]) {
        choices.updates.update(updateOpens: on);
        await choices.saved;
        expect(plan()['updateOpens'], on);
        expect((await open()).updates.updateOpens, on);
      }
    });

    test('a file already opened is handed over once, then only when it '
        'changes', () async {
      final choices = await open();
      expect(handed().existsSync(), isTrue);
      handed().deleteSync();
      // A choice the jobs do not read writes nothing for them.
      choices.app.update(appearance: Appearance.dark);
      choices.reminders.update(dueAlerts: true);
      await choices.saved;
      expect(handed().existsSync(), isFalse);
      choices.updates.update(updateChecks: false);
      await choices.saved;
      expect(handed().existsSync(), isTrue);
    });

    test('a folder an older version left without an id is given one, and '
        'handed over with it', () async {
      final keystore = CountingKeystore();
      await change((c) => c.backup.phoneFolderSet('content://tree/b'));
      // As an older version kept it: no id.
      final backup = await open();
      expect(backup.backup.phoneFolderId, isNotNull);
      File('${directory.path}/preferences.json').writeAsStringSync(
        jsonEncode({'phoneFolder': 'content://tree/b', 'phoneDaily': true}),
      );
      final moved = await open(keystore: keystore);
      final id = moved.backup.phoneFolderId;
      expect(id, isNotNull);
      final plan = jsonDecode(handed().readAsStringSync()) as Map;
      expect((plan['phone']! as Map)['id'], id);
      expect((await open()).backup.phoneFolderId, id);
    });
  });

  group('3.3b: kept off the UI thread, in one write for changes together', () {
    test('changes made together are written once, the last of each', () async {
      final keystore = CountingKeystore();
      final choices = await open(keystore: keystore);
      for (var i = 0; i < 20; i++) {
        choices.backup.driveAccountIs('a$i@example.com');
        choices.reminders.update(nudgeHour: i);
      }
      // Nothing is written before the caller's turn ends.
      expect(
        settings('reminders.json').existsSync() &&
            plain('reminders')['nudgeHour'] == 19,
        isFalse,
      );
      await choices.saved;
      expect(keystore.wraps, 1);
      expect(plain('reminders')['nudgeHour'], 19);
      expect((await open()).backup.driveAccount, 'a19@example.com');
    });

    test('a change while a write is under way is written after it', () async {
      final choices = await open();
      choices.reminders.update(nudgeHour: 5);
      final first = choices.saved;
      await Future<void>.delayed(Duration.zero);
      choices.reminders.update(nudgeHour: 6);
      await first;
      await choices.saved;
      expect(plain('reminders')['nudgeHour'], 6);
    });
  });

  group('3.3b: a change tells only the part it is in', () {
    late SavedChoices choices;
    late Map<String, int> told;
    setUp(() {
      choices = SavedChoices();
      told = {};
      void follow(String name, Listenable part) =>
          part.addListener(() => told[name] = (told[name] ?? 0) + 1);
      for (final t in PreferenceTopic.values) {
        follow(t.name, choices.app.watch({t}));
      }
      for (final t in LockTopic.values) {
        follow(t.name, choices.lock.watch({t}));
      }
      for (final t in ReminderTopic.values) {
        follow(t.name, choices.reminders.watch({t}));
      }
      for (final t in BackupTopic.values) {
        follow(t.name, choices.backup.watch({t}));
      }
      for (final t in OverviewTopic.values) {
        follow(t.name, choices.overview.watch({t}));
      }
      for (final t in UpdateTopic.values) {
        follow(t.name, choices.updates.watch({t}));
      }
      for (final t in AccountTopic.values) {
        follow(t.name, choices.accounts.watch({t}));
      }
      for (final t in LotteryTopic.values) {
        follow(t.name, choices.lottery.watch({t}));
      }
      for (final t in RatesTopic.values) {
        follow('rates ${t.name}', choices.rates.watch({t}));
      }
      for (final t in MailTopic.values) {
        follow(t.name, choices.mail.watch({t}));
      }
      for (final t in CaptureTopic.values) {
        follow(t.name, choices.captures.watch({t}));
      }
    });

    test('a backup noted in the background plans no reminders and writes '
        'no widget', () {
      choices.backup.driveBackup(DateTime.utc(2026, 11, 1), 3);
      expect(told, {'driveBackup': 1});
      choices.backup.phoneBackup(DateTime.utc(2026, 11, 1), 3);
      expect(told, {'driveBackup': 1, 'phoneBackup': 1});
    });

    test('each setting tells its own part', () {
      choices.app.update(appearance: Appearance.dark);
      choices.reminders.update(dailyNudge: true);
      choices.overview.update(widgetFigures: WidgetFigures.amounts);
      choices.updates.update(updateChecks: false);
      choices.updates.updateLater(skip: 3);
      choices.updates.update(updateOpens: true);
      choices.overview.overviewSet(['flow']);
      choices.lock.update(autoLock: AutoLock.never);
      choices.app.update(started: true);
      choices.accounts.setMilestoneStep(50000);
      choices.lottery.keep(demoNumbers());
      choices.rates.show(['JPY']);
      choices.mail.turnOn(DateTime.utc(2026, 12, 14));
      choices.captures.update(bookSure: true);
      expect(told, {
        'look': 1,
        'reminders': 1,
        'homeWidget': 1,
        'updates': 1,
        'putOff': 1,
        'opening': 1,
        'overview': 1,
        'lock': 1,
        'start': 1,
        'milestones': 1,
        'numbers': 1,
        'rates page': 1,
        'reading': 1,
        'booking': 1,
      });
    });

    test('nothing changed, or kept for the app alone, tells no one', () {
      choices.app.update(appearance: Appearance.system);
      choices.overview.overviewSet(null);
      choices.reminders.budgetsTold({'2026-11|餐飲|80'}, const {});
      choices.updates.updateChecked(DateTime.utc(2026, 11, 1));
      expect(told, isEmpty);
    });

    test('the same order of blocks set again tells no one', () {
      choices.overview.overviewSet(['flow', 'daily']);
      choices.overview.overviewSet(['flow', 'daily']);
      expect(told['overview'], 1);
    });
  });

  group('the parts are read together', () {
    test('the sealed parts are opened by the Keystore at once, not one '
        'after the other, and each reads back', () async {
      await change((c) {
        c.backup
          ..driveAccountIs('alice@example.com')
          ..phoneFolderSet('content://x/tree/primary%3AA', name: 'A');
        c.reminders.budgetsTold({'2026-10|餐飲|80'}, const {});
      });
      expect(settings('backup.sealed').existsSync(), isTrue);
      expect(settings('reminders.sealed').existsSync(), isTrue);

      final keystore = _HeldKeystore(together: 2);
      final choices = await open(keystore: keystore);
      // Before: two openings, one at a time.
      expect(keystore.opened, 2);
      expect(keystore.most, 2);
      expect(choices.backup.driveAccount, 'alice@example.com');
      expect(choices.backup.phoneFolder, 'content://x/tree/primary%3AA');
      expect(choices.reminders.budgetAlerted, {'2026-10|餐飲|80'});
    });

    test('a part that fails stops none of the others, and every failure is '
        'noted or thrown', () async {
      final failed = <String>[];
      final before = ErrorLog.instance.count;
      try {
        await IOOverrides.runWithIOOverrides(
          () => SavedChoices.open(directory),
          _SettingsUnsure(),
        );
      } on StateError catch (error) {
        failed.add(error.message);
      }
      final noted = [
        for (final (_, text) in ErrorLog.instance.entries.take(
          ErrorLog.instance.count - before,
        ))
          text,
      ];
      // Before: the first part's failure alone, the others never read.
      const shown = '讀取設定：StateError: Bad state: unsure ';
      expect(failed, hasLength(1));
      final parts = SavedChoices.parts.length;
      expect(noted, hasLength(parts - 1));
      expect(noted, everyElement(startsWith(shown)));
      expect(
        {
          for (final text in [...failed, ...noted]) text.split(' ').last,
        },
        {for (var i = 1; i <= parts; i++) _unsureOf(i)},
      );
    });
  });
}

/// The Keystore of this run, each opening held until [together] are under
/// way (or, as a way out when they never are, a long while), counting the
/// most under way at once.
final class _HeldKeystore implements DeviceKeyWrapper {
  _HeldKeystore({required this.together});

  final int together;
  final _all = Completer<void>();
  var opened = 0;
  var _underWay = 0;
  var most = 0;

  @override
  Future<List<int>> wrap(List<int> secret, List<int> context) =>
      MemoryKeystore.instance.wrap(secret, context);

  @override
  Future<List<int>> unwrap(List<int> wrapped, List<int> context) async {
    opened++;
    if (++_underWay > most) most = _underWay;
    if (_underWay >= together && !_all.isCompleted) _all.complete();
    try {
      // Only so a failing test ends with its count, not hangs: what passes
      // never waits for it.
      await _all.future.timeout(const Duration(seconds: 10), onTimeout: () {});
      return await MemoryKeystore.instance.unwrap(wrapped, context);
    } finally {
      _underWay--;
    }
  }
}

/// The letter of the [i]th part to fail.
String _unsureOf(int i) => String.fromCharCode('a'.codeUnitAt(0) + i - 1);

/// Files as they are, but whether the settings folder is there cannot be
/// told: each part's clearing of what a stop left fails, lettered in the
/// order asked (a number would be told as the same problem again).
final class _SettingsUnsure extends IOOverrides {
  var _asked = 0;

  @override
  Directory createDirectory(String path) {
    final directory = super.createDirectory(path);
    return directory.uri.pathSegments.where((s) => s.isNotEmpty).last ==
            'settings'
        ? _Unsure(directory, () => ++_asked)
        : directory;
  }
}

final class _Unsure implements Directory {
  _Unsure(this._directory, this._ask);

  final Directory _directory;
  final int Function() _ask;

  @override
  String get path => _directory.path;

  @override
  Uri get uri => _directory.uri;

  @override
  Future<bool> exists() async =>
      throw StateError('unsure ${_unsureOf(_ask())}');

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('not needed here');
}
