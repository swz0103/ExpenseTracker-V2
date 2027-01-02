import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:typed_data';

import 'package:core/foundation_values.dart' show NameSalt, PublicId;
import 'package:expense_tracker/src/app/saved_choices.dart';
import 'package:expense_tracker/src/core/diagnostics/error_log.dart';
import 'package:expense_tracker/src/core/ledger/models/broker_settings.dart';
import 'package:expense_tracker/src/core/platform/memory_keystore.dart';
import 'package:expense_tracker/src/core/platform/preference_choices.dart';
import 'package:expense_tracker/src/core/platform/state_files.dart';
import 'package:expense_tracker/src/core/platform/state_folder.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault/backup_security.dart' show DeviceKeyWrapper;

/// The one move of the single file every choice was kept in up to 0.22
/// (`preferences.json`, its private part `preferences.sealed`) into each
/// feature's files (`settings/<part>.json`, `settings/<part>.sealed`):
/// nothing of it lost, all of it or none, and the old files left as they
/// were for an older version.
void main() {
  late Directory directory;
  setUp(() {
    ErrorLog.instance.clear();
    directory = Directory.systemTemp.createTempSync('state-');
  });
  tearDown(() => directory.deleteSync(recursive: true));

  File former() => File('${directory.path}/preferences.json');
  File formerSealed() => File('${directory.path}/preferences.sealed');
  File settings(String name) => File('${directory.path}/settings/$name');
  Map<String, Object?> plain(String part) =>
      jsonDecode(settings('$part.json').readAsStringSync())
          as Map<String, Object?>;
  Future<Map<String, Object?>?> sealed(String part) async {
    final file = settings('$part.sealed');
    if (!file.existsSync()) return null;
    return jsonDecode(
      utf8.decode(
        await MemoryKeystore.instance.unwrap(
          file.readAsBytesSync(),
          StateFiles.contextOf(part),
        ),
      ),
    ) as Map<String, Object?>;
  }

  /// Writes the old files as 0.22 did: [plain] as JSON, [private] sealed
  /// for the old file's context.
  Future<void> writeFormer(
    Map<String, Object?> plain, [
    Map<String, Object?>? private,
  ]) async {
    former().writeAsStringSync(jsonEncode(plain));
    if (private != null) {
      formerSealed().writeAsBytesSync(
        await MemoryKeystore.instance.wrap(
          utf8.encode(jsonEncode(private)),
          StateFolder.formerContext,
        ),
      );
    }
  }

  Future<StateFolder> moveOnly({DeviceKeyWrapper? keystore}) =>
      StateFolder.open(
        directory,
        parts: SavedChoices.parts,
        keystore: keystore ?? MemoryKeystore.instance,
      );

  Future<SavedChoices> open({DeviceKeyWrapper? keystore}) async {
    final choices = await SavedChoices.open(directory, keystore: keystore);
    await choices.saved;
    return choices;
  }

  /// Every key and value the parts' files hold, each file's keys apart
  /// from every other's.
  Future<Map<String, Object?>> everyKept() async {
    final all = <String, Object?>{};
    for (final part in SavedChoices.parts) {
      final files = [
        if (settings('${part.name}.json').existsSync())
          plain(part.name)..remove(StateFiles.elsewhereKey),
        ?await sealed(part.name),
      ];
      for (final fields in files) {
        for (final MapEntry(:key, :value) in fields.entries) {
          expect(all.containsKey(key), isFalse, reason: '$key twice');
          expect(part.every, contains(key), reason: '$key in ${part.name}');
          all[key] = value;
        }
      }
    }
    return all;
  }

  test('each key 0.22 kept is in one part, and each part named once', () {
    // Every key `Preferences` read or wrote in 0.22, from its source.
    const former = {
      'appearance', 'autoLock', 'brokerDiscount', 'brokerFromBook', //
      'budgetAlerted', 'budgetAlerts', 'dailyNudge', 'driveAccount',
      'driveBackedUp', 'driveLinked', 'drivePhotos', 'driveRevision',
      'dueAlerts', 'exactReminders', 'googleBackup', 'haptics',
      'minimumFee', 'noticeSalt', 'nudgeHour', 'nudgeMinute',
      'oddLotMinimumFee', 'overview', 'phoneBackedUp', 'phoneDaily',
      'phoneFolder', 'phoneFolderId', 'phoneFolderName', 'phoneRevision',
      'photosOnWifi', 'started', 'updateCheckedAt', 'updateChecks',
      'updateLaterUntil', 'updateSkipped', 'vibration', 'widgetFigures',
      'widgetShown',
    };
    // Kept since 0.22: the overview's backup reminder closed,
    // 隱藏金額, its first steps closed, 開始使用
    // closed, the month whose 回顧 was put away, the photos for
    // Drive waiting for Wi-Fi, 高對比 (2026-12-20), the invoice
    // lottery's winning numbers, when each budget notice in the phone's
    // plan was first seen, whether Gmail is read and up to when, the
    // last bill read, what the bills and a broker's statements open with,
    // whether it did and from when those are read, how
    // often a mail was tried, whether purchases
    // heard of are booked by themselves, and 匯率's rates and how that
    // page was left, the exchange's days off of the next year, and whether
    // the app opens itself once an update is in.
    const since = {
      'highContrast',
      'backupNudgeClosed',
      'amountsHidden',
      'startStepsClosed',
      'startCardClosed',
      'recapClosed',
      'drivePhotosWaiting',
      'milestoneStep',
      'winningNumbers',
      'budgetTold',
      'mailSince',
      'mailReadOn',
      'mailBill',
      'mailTries',
      'billOpened',
      'billPassword',
      'tradesSince',
      'tradesOpened',
      'tradesPassword',
      'bookSure',
      'rateDays',
      'rateNow',
      'rateNowAt',
      'ratePlaces',
      'rateCurrency',
      'rateBack',
      'marketDaysOff',
      'holidaysTried',
      'boardSession',
      'boardStocks',
      'updateOpens',
    };
    final keys = [for (final part in SavedChoices.parts) ...part.every];
    expect(keys.toSet(), {...former, ...since});
    expect(keys, hasLength(former.length + since.length));
    final names = [for (final part in SavedChoices.parts) part.name];
    expect(names.toSet(), hasLength(names.length));
    // The 0.22 private keys are private in their parts still, and which
    // budgets were told, the mails' passwords and the stocks asked for are.
    expect(
      {for (final part in SavedChoices.parts) ...part.privateKeys},
      {
        'driveAccount', 'phoneFolder', 'phoneFolderName', 'phoneFolderId', //
        'budgetAlerted', 'budgetTold', 'noticeSalt', 'billPassword', //
        'tradesPassword', 'boardSession', 'boardStocks',
      },
    );
  });

  group('the old file, every key, into the parts\' files', () {
    final salt = NameSalt.generate().value;
    final folderId = PublicId.generate().value;
    final formerPlain = <String, Object?>{
      'appearance': 'dark',
      'vibration': 'light',
      'haptics': false,
      'started': true,
      'brokerDiscount': 2800,
      'minimumFee': 10,
      'oddLotMinimumFee': 1,
      'brokerFromBook': true,
      'autoLock': 'immediately',
      'dueAlerts': true,
      'dailyNudge': true,
      'nudgeHour': 22,
      'nudgeMinute': 45,
      'exactReminders': true,
      'budgetAlerts': true,
      'driveLinked': true,
      'drivePhotos': true,
      'photosOnWifi': false,
      'googleBackup': false,
      'driveBackedUp': '2026-10-28T03:04:05.123Z',
      'driveRevision': 7,
      'phoneDaily': true,
      'phoneBackedUp': '2026-10-29T03:04:05.123Z',
      'phoneRevision': 6,
      'overview': ['flow', '!daily'],
      'widgetFigures': 'percent',
      'widgetShown': true,
      'updateChecks': false,
      'updateCheckedAt': '2026-11-01T00:00:00.000Z',
      'updateLaterUntil': '2026-11-02T00:00:00.000Z',
      'updateSkipped': 12,
      // A key a newer version than this one wrote: kept in the note.
      'aFutureKey': {'kept': 1},
    };
    final formerPrivate = <String, Object?>{
      'driveAccount': 'alice@example.com',
      'phoneFolder': 'content://tree/backups',
      'phoneFolderName': '備份',
      'phoneFolderId': folderId,
      'budgetAlerted': ['2026-10|餐飲|80'],
      'noticeSalt': salt,
    };

    Future<void> expectMoved() async {
      expect(plain('app'), {
        'appearance': 'dark',
        'vibration': 'light',
        'haptics': false,
        'started': true,
        'brokerDiscount': 2800,
        'minimumFee': 10,
        'oddLotMinimumFee': 1,
        'brokerFromBook': true,
      });
      expect(plain('lock'), {'autoLock': 'immediately'});
      expect(plain('reminders'), {
        'dueAlerts': true,
        'dailyNudge': true,
        'nudgeHour': 22,
        'nudgeMinute': 45,
        'exactReminders': true,
        'budgetAlerts': true,
      });
      expect(await sealed('reminders'), {
        'budgetAlerted': ['2026-10|餐飲|80'],
        'noticeSalt': salt,
      });
      expect(plain('backup'), {
        'driveLinked': true,
        'drivePhotos': true,
        'photosOnWifi': false,
        'googleBackup': false,
        'driveBackedUp': '2026-10-28T03:04:05.123Z',
        'driveRevision': 7,
        'phoneDaily': true,
        'phoneBackedUp': '2026-10-29T03:04:05.123Z',
        'phoneRevision': 6,
      });
      expect(await sealed('backup'), {
        'driveAccount': 'alice@example.com',
        'phoneFolder': 'content://tree/backups',
        'phoneFolderName': '備份',
        'phoneFolderId': folderId,
      });
      expect(plain('overview'), {
        'overview': ['flow', '!daily'],
        'widgetFigures': 'percent',
        'widgetShown': true,
      });
      expect(plain('updates'), {
        'updateChecks': false,
        'updateCheckedAt': '2026-11-01T00:00:00.000Z',
        'updateLaterUntil': '2026-11-02T00:00:00.000Z',
        'updateSkipped': 12,
      });
      for (final part in ['app', 'lock', 'overview', 'updates']) {
        expect(settings('$part.sealed').existsSync(), isFalse, reason: part);
      }
    }

    test('each key lands as it was in the file of its part; the note says '
        'what was moved, and keeps what no part reads', () async {
      await writeFormer(formerPlain, formerPrivate);
      final plainBytes = former().readAsBytesSync();
      final sealedBytes = formerSealed().readAsBytesSync();
      await moveOnly();
      await expectMoved();
      expect(jsonDecode(settings(StateFolder.movedName).readAsStringSync()), {
        'v': 1,
        'from': {
          'plain': StateFolder.fingerprint(plainBytes),
          'sealed': StateFolder.fingerprint(sealedBytes),
        },
        'unclaimed': {
          'aFutureKey': {'kept': 1},
        },
        'elsewhere': <String>[],
      });
      // The old files are as they were.
      expect(former().readAsBytesSync(), plainBytes);
      expect(formerSealed().readAsBytesSync(), sealedBytes);
      expect(
        directory.listSync().map(
          (e) => e.uri.pathSegments.lastWhere((s) => s.isNotEmpty),
        ),
        unorderedEquals(['preferences.json', 'preferences.sealed', 'settings']),
      );
    });

    test('and each is read as it was', () async {
      await writeFormer(formerPlain, formerPrivate);
      final c = await open();
      expect(c.app.appearance, Appearance.dark);
      expect(c.app.vibration, Vibration.light);
      expect(c.app.started, isTrue);
      expect(
        c.app.phoneBroker,
        BrokerSettings.standard.copyWith(
          discount: 2800,
          minimumFee: 10,
          oddLotFee: 1,
        ),
      );
      expect(c.app.brokerFromBook, isTrue);
      expect(c.lock.autoLock, AutoLock.immediately);
      expect(c.reminders.dueAlerts, isTrue);
      expect(c.reminders.dailyNudge, isTrue);
      expect((c.reminders.nudgeHour, c.reminders.nudgeMinute), (22, 45));
      expect(c.reminders.exactReminders, isTrue);
      expect(c.reminders.budgetAlerts, isTrue);
      expect(c.reminders.budgetAlerted, {'2026-10|餐飲|80'});
      expect(c.reminders.noticeSalt.value, salt);
      expect(c.backup.driveLinked, isTrue);
      expect(c.backup.drivePhotos, isTrue);
      expect(c.backup.photosOnWifi, isFalse);
      expect(c.backup.googleBackup, isFalse);
      expect(c.backup.driveBackedUp, DateTime.utc(2026, 10, 28, 3, 4, 5, 123));
      expect(c.backup.driveRevision, 7);
      expect(c.backup.phoneDaily, isTrue);
      expect(c.backup.phoneBackedUp, DateTime.utc(2026, 10, 29, 3, 4, 5, 123));
      expect(c.backup.phoneRevision, 6);
      expect(c.backup.driveAccount, 'alice@example.com');
      expect(c.backup.phoneFolder, 'content://tree/backups');
      expect(c.backup.phoneFolderName, '備份');
      expect(c.backup.phoneFolderId, folderId);
      expect(c.overview.overview, ['flow', '!daily']);
      expect(c.overview.widgetFigures, WidgetFigures.percent);
      expect(c.overview.widgetShown, isTrue);
      expect(c.updates.updateChecks, isFalse);
      expect(c.updates.updateCheckedAt, DateTime.utc(2026, 11));
      expect(c.updates.updateLaterUntil, DateTime.utc(2026, 11, 2));
      expect(c.updates.updateSkipped, 12);
      // Opening wrote nothing over what was moved.
      await expectMoved();
    });

    test('private fields an older version kept plain (its Keystore would '
        'not seal) are moved, and sealed when read', () async {
      await writeFormer({...formerPlain, ...formerPrivate});
      await moveOnly();
      expect(plain('backup')['driveAccount'], 'alice@example.com');
      final c = await open();
      expect(c.backup.driveAccount, 'alice@example.com');
      expect(c.reminders.noticeSalt.value, salt);
      for (final part in ['backup', 'reminders']) {
        final text = settings('$part.json').readAsStringSync();
        for (final secret in ['alice', 'content://', '餐飲', salt]) {
          expect(text, isNot(contains(secret)), reason: '$part $secret');
        }
      }
      await expectMoved();
    });

    test('a 0.19 file, before 震動 had levels, moves its on or off', () async {
      await writeFormer({'haptics': false});
      expect((await open()).app.vibration, Vibration.off);
      expect(plain('app'), {'haptics': false});
    });

    test('no old file: nothing moved, nothing noted, the defaults', () async {
      final c = await open();
      expect(settings(StateFolder.movedName).existsSync(), isFalse);
      expect(c.app.appearance, Appearance.system);
      expect(c.lock.autoLock, AutoLock.fiveMinutes);
      expect(c.backup.photosOnWifi, isTrue);
    });

    test('a broken old file moves as the defaults, as it read before, and '
        'is kept as it was', () async {
      former().writeAsStringSync('{not json');
      final c = await open();
      expect(c.app.appearance, Appearance.system);
      expect(former().readAsStringSync(), '{not json');
    });
  });

  group('moved once: the old file is read again only when an older '
      'version wrote it', () {
    test('a choice made since is kept at every start', () async {
      await writeFormer({'appearance': 'dark', 'nudgeHour': 8});
      final first = await open();
      first.app.update(appearance: Appearance.light);
      await first.saved;
      for (var start = 0; start < 3; start++) {
        final again = await open();
        expect(again.app.appearance, Appearance.light, reason: '$start');
        expect(again.reminders.nudgeHour, 8);
      }
      expect(jsonDecode(former().readAsStringSync()), {
        'appearance': 'dark',
        'nudgeHour': 8,
      }, reason: 'the old file is never written');
    });

    test('an older version given the phone back reads the old file as it '
        'was at the move; what it writes there is moved again, as the '
        'person\'s last change', () async {
      await writeFormer({'appearance': 'dark', 'nudgeHour': 8});
      final first = await open();
      first.app.update(appearance: Appearance.light);
      await first.saved;
      // The older version writes all it knows.
      await writeFormer({'appearance': 'dark', 'nudgeHour': 9});
      final again = await open();
      expect(again.reminders.nudgeHour, 9);
      expect(again.app.appearance, Appearance.dark);
      expect(plain('reminders')['nudgeHour'], 9);
      // Nothing of the folder before is left beside.
      expect(directory.listSync().whereType<Directory>().map((d) => d.path), [
        Directory('${directory.path}/settings').path,
      ]);
    });

    test('a sealed part an older version sealed anew is moved again', () async {
      await writeFormer({}, {'driveAccount': 'alice@example.com'});
      expect((await open()).backup.driveAccount, 'alice@example.com');
      await writeFormer({}, {'driveAccount': 'bob@example.com'});
      expect((await open()).backup.driveAccount, 'bob@example.com');
    });
  });

  group('a move cut short leaves the old file or the new ones, whole', () {
    final formerPlain = {'appearance': 'dark', 'autoLock': 'never'};

    test('stopped while writing the parts beside: cleared, and moved '
        'again', () async {
      await writeFormer(formerPlain);
      final beside = Directory('${directory.path}/settings.1234.new')
        ..createSync();
      File('${beside.path}/app.json').writeAsStringSync('{"appea');
      final c = await open();
      expect(beside.existsSync(), isFalse);
      expect(c.app.appearance, Appearance.dark);
      expect(c.lock.autoLock, AutoLock.never);
      expect(settings(StateFolder.movedName).existsSync(), isTrue);
    });

    test('stopped between the two renames: the old file is read, and moved '
        'again', () async {
      // The folder before set aside, the new one not yet in its place: a
      // move again, as the old file had changed.
      await writeFormer(formerPlain);
      await open();
      final aside = Directory('${directory.path}/settings.77.old');
      Directory('${directory.path}/settings').renameSync(aside.path);
      final next = Directory('${directory.path}/settings.77.new')..createSync();
      File('${next.path}/app.json').writeAsStringSync('{"appearance":"lig');
      final c = await open();
      expect(c.app.appearance, Appearance.dark);
      expect(c.lock.autoLock, AutoLock.never);
      expect(aside.existsSync(), isFalse);
      expect(next.existsSync(), isFalse);
    });

    test('stopped before the folder set aside was deleted: the new one is '
        'read, the old one cleared', () async {
      await writeFormer(formerPlain);
      final first = await open();
      first.lock.update(autoLock: AutoLock.oneMinute);
      await first.saved;
      final aside = Directory('${directory.path}/settings.88.old')
        ..createSync();
      File('${aside.path}/lock.json').writeAsStringSync('{"autoLock":"never"}');
      final c = await open();
      expect(c.lock.autoLock, AutoLock.oneMinute);
      expect(aside.existsSync(), isFalse);
    });

    test('an older version\'s write of the old file stopped part way is '
        'cleared, the file read as it is', () async {
      await writeFormer(formerPlain);
      final left = File('${directory.path}/preferences.json.99.new')
        ..writeAsStringSync('{');
      expect((await open()).app.appearance, Appearance.dark);
      expect(left.existsSync(), isFalse);
    });

    test('a folder that cannot be written: the old file is read for this '
        'run, nothing written, and the move tried at the next start', () async {
      await writeFormer(formerPlain);
      // Something in the folder's place.
      final blocking = File('${directory.path}/settings')
        ..writeAsStringSync('');
      final c = await open();
      expect(ErrorLog.instance.count, greaterThan(0));
      expect(c.app.appearance, Appearance.dark);
      expect(c.lock.autoLock, AutoLock.never);
      c.app.update(started: true);
      await c.saved;
      expect(blocking.readAsStringSync(), '');
      expect(jsonDecode(former().readAsStringSync()), formerPlain);
      expect(File('${directory.path}/background.json').existsSync(), isFalse);
      blocking.deleteSync();
      final later = await open();
      expect(later.app.appearance, Appearance.dark);
      expect(settings('app.json').existsSync(), isTrue);
      expect(
        directory.listSync().where((e) => e.path.endsWith('.new')),
        isEmpty,
      );
    });
  });

  group('an old sealed part that does not open at the move', () {
    test('is read later, by each part with private fields, until it '
        'has its own', () async {
      await writeFormer(
        {'appearance': 'dark'},
        {
          'driveAccount': 'alice@example.com',
          'budgetAlerted': ['2026-10|b1|80'],
        },
      );
      final keystore = _FormerRefusing();
      final unread = await open(keystore: keystore);
      expect(unread.app.appearance, Appearance.dark);
      expect(unread.backup.driveAccount, isNull);
      expect(unread.reminders.budgetAlerted, isEmpty);
      expect(plain('backup')[StateFiles.elsewhereKey], isTrue);
      expect(plain('reminders')[StateFiles.elsewhereKey], isTrue);
      expect(plain('app').keys, isNot(contains(StateFiles.elsewhereKey)));
      // Left as it is, the old one, for a later start.
      expect(settings('backup.sealed').existsSync(), isFalse);
      keystore.refuse = false;
      final read = await open(keystore: keystore);
      expect(read.backup.driveAccount, 'alice@example.com');
      expect(read.reminders.budgetAlerted, {'2026-10|b1|80'});
      expect(plain('backup').keys, isNot(contains(StateFiles.elsewhereKey)));
      expect(
        await sealed('backup'),
        containsPair('driveAccount', 'alice@example.com'),
      );
      // Read from its own from now on.
      keystore.refuse = true;
      expect(
        (await open(keystore: keystore)).backup.driveAccount,
        'alice@example.com',
      );
    });

    test('a choice made while it was unread wins over it', () async {
      await writeFormer({}, {'driveAccount': 'alice@example.com'});
      final keystore = _FormerRefusing();
      final unread = await open(keystore: keystore);
      unread.backup.driveAccountIs('bob@example.com');
      await unread.saved;
      expect(plain('backup').keys, isNot(contains(StateFiles.elsewhereKey)));
      keystore.refuse = false;
      expect(
        (await open(keystore: keystore)).backup.driveAccount,
        'bob@example.com',
      );
    });
  });

  test('a Keystore that opens the old sealed part but will not seal the '
      'parts\' keeps nothing private plain; it is read from the old file '
      'until it seals', () async {
    await writeFormer(
      {'appearance': 'dark'},
      {
        'driveAccount': 'alice@example.com',
        'budgetAlerted': ['2026-10|b1|80'],
      },
    );
    final keystore = _SealRefusing();
    final refused = await open(keystore: keystore);
    // Kept in memory for this run.
    expect(refused.backup.driveAccount, 'alice@example.com');
    expect(refused.reminders.budgetAlerted, {'2026-10|b1|80'});
    for (final part in ['backup', 'reminders']) {
      expect(
        settings('$part.json').readAsStringSync(),
        isNot(contains('alice')),
      );
      expect(settings('$part.json').readAsStringSync(), isNot(contains('b1')));
      expect(plain(part)[StateFiles.elsewhereKey], isTrue);
    }
    // At the next start, again from the old file.
    final again = await open(keystore: keystore);
    expect(again.backup.driveAccount, 'alice@example.com');
    expect(
      settings('backup.json').readAsStringSync(),
      isNot(contains('alice')),
    );
    keystore.refuse = false;
    final sealing = await open(keystore: keystore);
    expect(sealing.backup.driveAccount, 'alice@example.com');
    expect(
      await sealed('backup'),
      containsPair('driveAccount', 'alice@example.com'),
    );
    expect(plain('backup').keys, isNot(contains(StateFiles.elsewhereKey)));
  });

  group('a file that cannot be read', () {
    final formerPlain = {
      'appearance': 'dark',
      'autoLock': 'never',
      'phoneDaily': true,
    };
    final formerPrivate = {
      'driveAccount': 'alice@example.com',
      'phoneFolder': 'content://tree/backups',
      'phoneFolderName': '備份',
    };
    File background() => File('${directory.path}/background.json');

    test('the old file at the move, with no folder yet: the '
        'defaults for this run, in memory, nothing written; moved at the '
        'next start, nothing of it lost', () async {
      await writeFormer(formerPlain, formerPrivate);
      final c = await IOOverrides.runWithIOOverrides(() async {
        final c = await open();
        // A choice made in this run, as with a folder that cannot be
        // written: kept for the run, written nowhere.
        c.app.update(appearance: Appearance.light);
        c.backup.phoneBackup(DateTime.utc(2026, 12, 1), 9);
        await c.saved;
        return c;
      }, _Unreadable({'preferences.json'}));
      expect(ErrorLog.instance.count, greaterThan(0));
      expect(c.app.appearance, Appearance.light);
      expect(c.lock.autoLock, isNot(AutoLock.never));
      expect(Directory('${directory.path}/settings').existsSync(), isFalse);
      expect(background().existsSync(), isFalse);
      expect(jsonDecode(former().readAsStringSync()), formerPlain);
      // The next start reads it, and moves it.
      final later = await open();
      expect(later.app.appearance, Appearance.dark);
      expect(later.lock.autoLock, AutoLock.never);
      expect(later.backup.driveAccount, 'alice@example.com');
      expect(later.backup.phoneFolder, 'content://tree/backups');
      expect(settings(StateFolder.movedName).existsSync(), isTrue);
      final plan = jsonDecode(background().readAsStringSync()) as Map;
      expect(plan['phone'], isNotNull);
      // And keeps what is chosen from then on.
      later.app.update(appearance: Appearance.light);
      await later.saved;
      expect((await open()).app.appearance, Appearance.light);
    });

    test('the old file at a later start, the folder moved before: '
        'the folder read and kept as it is', () async {
      await writeFormer(formerPlain, formerPrivate);
      final first = await open();
      first.lock.update(autoLock: AutoLock.oneMinute);
      await first.saved;
      final plan = background().readAsStringSync();
      final c = await IOOverrides.runWithIOOverrides(() async {
        final c = await open();
        c.app.update(appearance: Appearance.light);
        await c.saved;
        return c;
      }, _Unreadable({'preferences.json'}));
      expect(c.lock.autoLock, AutoLock.oneMinute);
      expect(c.backup.driveAccount, 'alice@example.com');
      expect(background().readAsStringSync(), plan);
      final later = await open();
      expect(later.app.appearance, Appearance.light);
      expect(later.lock.autoLock, AutoLock.oneMinute);
    });

    test('a part\'s plain file at a start, its private part still '
        'in the old sealed file: the pointer is written again with the '
        'next change, and the private part read later', () async {
      await writeFormer({}, formerPrivate);
      final keystore = _FormerRefusing();
      await open(keystore: keystore);
      expect(plain('backup')[StateFiles.elsewhereKey], isTrue);
      // Every part with private keys, whether or not it had any there.
      expect(
        jsonDecode(settings(StateFolder.movedName).readAsStringSync()),
        containsPair('elsewhere', [
          'reminders',
          'backup',
          'quote-board',
          'mail',
        ]),
      );
      await IOOverrides.runWithIOOverrides(() async {
        final c = await open(keystore: keystore);
        // A background delivery noted while the file was unread.
        c.backup.phoneBackup(DateTime.utc(2026, 12, 1), 9);
        await c.saved;
      }, _Unreadable({'backup.json'}));
      expect(plain('backup')[StateFiles.elsewhereKey], isTrue);
      expect(plain('backup')['phoneRevision'], 9);
      keystore.refuse = false;
      final read = await open(keystore: keystore);
      expect(read.backup.driveAccount, 'alice@example.com');
      expect(read.backup.phoneFolder, 'content://tree/backups');
      expect(plain('backup').keys, isNot(contains(StateFiles.elsewhereKey)));
    });

    test('read while the old sealed file opens, the private part '
        'is sealed into its own with the next change', () async {
      await writeFormer({}, formerPrivate);
      final keystore = _FormerRefusing();
      await open(keystore: keystore);
      keystore.refuse = false;
      await IOOverrides.runWithIOOverrides(() async {
        final c = await open(keystore: keystore);
        expect(c.backup.driveAccount, 'alice@example.com');
        c.backup.phoneBackup(DateTime.utc(2026, 12, 1), 9);
        await c.saved;
      }, _Unreadable({'backup.json'}));
      expect(plain('backup').keys, isNot(contains(StateFiles.elsewhereKey)));
      expect(
        await sealed('backup'),
        containsPair('driveAccount', 'alice@example.com'),
      );
    });

    test('a part that has since had its own, and kept nothing '
        'private, is not given the old sealed file\'s back', () async {
      await writeFormer({}, formerPrivate);
      final keystore = _FormerRefusing();
      await open(keystore: keystore);
      keystore.refuse = false;
      final read = await open(keystore: keystore);
      read.backup
        ..driveLink(null)
        ..phoneFolderSet(null);
      await read.saved;
      expect(await sealed('backup'), {
        'driveAccount': null,
        'phoneFolder': null,
        'phoneFolderName': '',
        'phoneFolderId': null,
      });
      final c = await IOOverrides.runWithIOOverrides(
        () => open(keystore: keystore),
        _Unreadable({'backup.json'}),
      );
      expect(c.backup.driveAccount, isNull);
      expect(c.backup.phoneFolder, isNull);
    });

    test('a part that never waited for the old sealed file keeps no '
        'sealed file of its own once nothing private is kept', () async {
      await writeFormer({}, formerPrivate);
      final c = await open();
      expect(await sealed('backup'), isNotNull);
      c.backup
        ..driveLink(null)
        ..phoneFolderSet(null);
      await c.saved;
      expect(settings('backup.sealed').existsSync(), isFalse);
    });
  });

  // One test a seed, each in a folder of its own: forty in one test came
  // near its time limit on a busy machine.
  for (var seed = 0; seed < 40; seed++) {
    test('round trip, seed $seed: whatever 0.22 could keep is moved, read '
        'and written again as it was, each key once', () async {
      final (plainKept, privateKept) = _randomFormer(Random(seed));
      former().writeAsStringSync(jsonEncode(plainKept));
      formerSealed().writeAsBytesSync(
        await MemoryKeystore.instance.wrap(
          utf8.encode(jsonEncode(privateKept)),
          StateFolder.formerContext,
        ),
      );
      final expected = {...plainKept, ...privateKept};
      final opened = await open();
      expect(await everyKept(), expected, reason: 'moved, seed $seed');
      // Each part written again, from what it read.
      void twice(void Function(int time) change) {
        change(1);
        change(2);
      }

      twice((_) => opened.app.update(started: !opened.app.started));
      final lock = opened.lock.autoLock;
      opened.lock.update(
        autoLock: lock == AutoLock.never ? AutoLock.oneMinute : AutoLock.never,
      );
      opened.lock.update(autoLock: lock);
      twice(
        (_) => opened.reminders.update(dueAlerts: !opened.reminders.dueAlerts),
      );
      twice((_) => opened.backup.update(phoneDaily: !opened.backup.phoneDaily));
      twice(
        (_) =>
            opened.overview.update(widgetShown: !opened.overview.widgetShown),
      );
      twice(
        (_) =>
            opened.updates.update(updateChecks: !opened.updates.updateChecks),
      );
      await opened.saved;
      // Written again, a part also keeps what it has kept since 0.22.
      final written = {
        ...expected,
        'highContrast': false,
        'backupNudgeClosed': false,
        'amountsHidden': false,
        'startStepsClosed': false,
        'startCardClosed': false,
        'recapClosed': null,
      };
      expect(await everyKept(), written, reason: 'written, seed $seed');
      final again = await open();
      expect(await everyKept(), written, reason: 'again, seed $seed');
      expect(again.reminders.noticeSalt.value, privateKept['noticeSalt']);
      expect(again.backup.phoneFolderId, privateKept['phoneFolderId']);
    });
  }
}

/// A Keystore that opens what it sealed but will not seal while [refuse].
final class _SealRefusing implements DeviceKeyWrapper {
  var refuse = true;

  @override
  Future<List<int>> wrap(List<int> secret, List<int> context) async {
    if (refuse) throw StateError('keystore busy');
    return MemoryKeystore.instance.wrap(secret, context);
  }

  @override
  Future<List<int>> unwrap(List<int> wrapped, List<int> context) =>
      MemoryKeystore.instance.unwrap(wrapped, context);
}

/// A Keystore that will not open what the old file sealed while [refuse].
final class _FormerRefusing implements DeviceKeyWrapper {
  var refuse = true;

  @override
  Future<List<int>> wrap(List<int> secret, List<int> context) =>
      MemoryKeystore.instance.wrap(secret, context);

  @override
  Future<List<int>> unwrap(List<int> wrapped, List<int> context) async {
    if (refuse && _same(context, StateFolder.formerContext)) {
      throw StateError('keystore busy');
    }
    return MemoryKeystore.instance.unwrap(wrapped, context);
  }

  static bool _same(List<int> a, List<int> b) =>
      a.length == b.length &&
      [for (var i = 0; i < a.length; i++) a[i] == b[i]].every((s) => s);
}

/// The old file's plain and private fields as 0.22 wrote them, each value
/// one it could have chosen.
(Map<String, Object?>, Map<String, Object?>) _randomFormer(Random r) {
  bool flag() => r.nextBool();
  T pick<T>(List<T> values) => values[r.nextInt(values.length)];
  String? at() => r.nextInt(3) == 0
      ? null
      : DateTime.utc(
          2024 + r.nextInt(4),
          1 + r.nextInt(12),
          1 + r.nextInt(28),
          r.nextInt(24),
          r.nextInt(60),
          r.nextInt(60),
          r.nextInt(1000),
        ).toIso8601String();
  int? whole() => r.nextInt(3) == 0 ? null : r.nextInt(100000);
  final broker = flag();
  final folder = flag() ? 'content://tree/${r.nextInt(1 << 30)}' : null;
  final plain = <String, Object?>{
    'appearance': pick(Appearance.values).name,
    'vibration': pick(Vibration.values).name,
    'dueAlerts': flag(),
    'dailyNudge': flag(),
    'nudgeHour': r.nextInt(24),
    'started': flag(),
    'widgetShown': flag(),
    'driveLinked': flag(),
    'drivePhotos': flag(),
    'photosOnWifi': flag(),
    'googleBackup': flag(),
    'driveBackedUp': at(),
    'driveRevision': whole(),
    'nudgeMinute': r.nextInt(60),
    'exactReminders': flag(),
    'phoneDaily': flag(),
    'phoneBackedUp': at(),
    'phoneRevision': whole(),
    'overview': flag()
        ? null
        : [
            for (var i = 0; i < 1 + r.nextInt(5); i++)
              pick(['flow', '!daily', 'daily', 'budgets', '!cards']),
          ],
    'widgetFigures': pick(WidgetFigures.values).name,
    'updateChecks': flag(),
    'budgetAlerts': flag(),
    'updateCheckedAt': at(),
    'updateLaterUntil': at(),
    'updateSkipped': whole(),
    if (broker) ...{
      'brokerDiscount': 1 + r.nextInt(10000),
      'minimumFee': r.nextInt(21),
      'oddLotMinimumFee': r.nextInt(2),
    },
    'brokerFromBook': flag(),
    'autoLock': pick(AutoLock.values).name,
  };
  final private = <String, Object?>{
    'driveAccount': 'p${r.nextInt(1 << 30)}@example.com',
    'phoneFolder': folder,
    'phoneFolderName': folder == null ? '' : '資料夾${r.nextInt(100)}',
    'phoneFolderId': folder == null ? null : PublicId.generate().value,
    'budgetAlerted': [
      for (var i = 0; i < r.nextInt(4); i++) '2026-${10 + i}|b$i|80',
    ],
    'noticeSalt': NameSalt.generate().value,
  };
  return (plain, private);
}

/// Files as they are, but those named in [names] are there and cannot be
/// read, as a failing disk or a file locked by another process.
final class _Unreadable extends IOOverrides {
  _Unreadable(this.names);

  final Set<String> names;

  @override
  File createFile(String path) {
    final file = super.createFile(path);
    return names.contains(file.uri.pathSegments.last) ? _Refusing(file) : file;
  }
}

final class _Refusing implements File {
  _Refusing(this._file);

  final File _file;

  @override
  String get path => _file.path;

  @override
  Uri get uri => _file.uri;

  @override
  Future<bool> exists() => _file.exists();

  @override
  bool existsSync() => _file.existsSync();

  FileSystemException get _refused =>
      FileSystemException('read', path, const OSError('I/O error', 5));

  @override
  Future<Uint8List> readAsBytes() => Future.error(_refused);

  @override
  Future<String> readAsString({Encoding encoding = utf8}) =>
      Future.error(_refused);

  @override
  dynamic noSuchMethod(Invocation invocation) =>
      throw UnsupportedError('not needed here');
}
