import 'dart:async';
import 'dart:io';

import 'package:expense_tracker/src/features/backup/model/drive_backup.dart';
import 'package:expense_tracker/src/features/backup/model/drive_sync.dart';
import 'package:expense_tracker/src/features/backup/model/backup_settings.dart';

import '../../../support/saved_parts.dart';

import 'package:flutter_test/flutter_test.dart';

import '../../../support/fake_drive.dart';

void main() {
  late Directory directory;
  late FakeDrive http;
  late List<String> tokens;
  late List<String> forgotten;
  var allowed = true;

  setUp(() {
    directory = Directory.systemTemp.createTempSync('drive-');
    http = FakeDrive();
    tokens = [];
    forgotten = [];
    allowed = true;
  });
  tearDown(() => directory.deleteSync(recursive: true));

  DriveBackup drive() => DriveBackup(
    http,
    token: ({required interactive}) async {
      if (!allowed) return null;
      final token = 'token${tokens.length}';
      tokens.add(token);
      return token;
    },
    forget: (token) async => forgotten.add(token),
  );

  File backup(String name, String text) =>
      File('${directory.path}/$name')..writeAsStringSync(text);

  test('a backup goes into its own folder and comes back', () async {
    final client = drive();
    await client.upload(backup('記帳本-1.etbk', 'one'), ledger: 'L1');
    expect(http.folder, 'folder');
    final listed = await client.list();
    expect([for (final f in listed) f.name], ['記帳本-1.etbk']);
    expect(listed.single.size, 3);

    final into = File('${directory.path}/restore.etbk');
    await client.download(listed.single.id, into);
    expect(into.readAsStringSync(), 'one');
    // One token for the whole run, sent with every request.
    expect(tokens, ['token0']);
    expect(
      http.sent.every((s) => s.headers['authorization'] == 'Bearer token0'),
      isTrue,
    );
  });

  test('a download is capped at the size Drive gives for the file, and '
      'one past it or of no size is refused, not offline, and leaves no '
      'file', () async {
    final client = drive();
    await client.upload(backup('記帳本-1.etbk', 'one'), ledger: 'L1');
    final id = (await client.list()).single.id;
    final into = File('${directory.path}/restore.etbk');
    // The answer is 3 bytes; Drive says 2.
    http.sizeSaid[id] = '2';
    await expectLater(
      client.download(id, into),
      throwsA(
        isA<DriveException>().having(
          (e) => e.problem,
          'problem',
          DriveProblem.refused,
        ),
      ),
    );
    expect(into.existsSync(), isFalse);
    // Asked for the size first, then the body with that limit.
    expect(
      [for (final s in http.sent.reversed.take(2)) s.url.queryParameters],
      [
        {'alt': 'media'},
        {'fields': 'size'},
      ],
    );
    http.sizeSaid[id] = null;
    await expectLater(
      client.download(id, into),
      throwsA(
        isA<DriveException>()
            .having((e) => e.problem, 'problem', DriveProblem.refused)
            .having((e) => e.detail, 'detail', 'no size'),
      ),
    );
    http.sizeSaid[id] = '3';
    await client.download(id, into);
    expect(into.readAsStringSync(), 'one');
  });

  test('a size already known from the listing bounds the download without '
      'asking Drive; 0 asks as before', () async {
    final client = drive();
    await client.upload(backup('記帳本-1.etbk', 'one'), ledger: 'L1');
    final listed = (await client.list()).single;
    final into = File('${directory.path}/restore.etbk');
    var before = http.sent.length;
    await client.download(listed.id, into, size: listed.size);
    expect(into.readAsStringSync(), 'one');
    // The body only: no size asked for.
    expect(
      [for (final s in http.sent.skip(before)) s.url.queryParameters],
      [
        {'alt': 'media'},
      ],
    );
    // Known as 2 for an answer of 3 bytes: refused at that bound.
    await expectLater(
      client.download(listed.id, into, size: 2),
      throwsA(
        isA<DriveException>().having(
          (e) => e.problem,
          'problem',
          DriveProblem.refused,
        ),
      ),
    );
    expect(into.existsSync(), isFalse);
    // Not given (0): Drive is asked first.
    before = http.sent.length;
    await client.download(listed.id, into, size: 0);
    expect(
      [for (final s in http.sent.skip(before)) s.url.queryParameters],
      [
        {'fields': 'size'},
        {'alt': 'media'},
      ],
    );
  });

  test('a backup goes only to Google\'s own upload address', () async {
    final client = drive();
    http.uploadAt = 'https://uploads.example.org';
    await expectLater(
      client.upload(backup('記帳本-1.etbk', 'one'), ledger: 'L1'),
      throwsA(
        isA<DriveException>().having(
          (e) => e.problem,
          'problem',
          DriveProblem.refused,
        ),
      ),
    );
    expect(
      http.sent.where((s) => s.url.host == 'uploads.example.org'),
      isEmpty,
    );
    expect(http.kept, isEmpty);
    expect(
      DriveBackup.isGoogleUpload(
        Uri.parse('https://www.googleapis.com/upload/drive/v3/files?x=1'),
      ),
      isTrue,
    );
    for (final other in [
      'http://www.googleapis.com/upload',
      'https://googleapis.com.example.org/upload',
      'https://evilgoogleapis.com/upload',
    ]) {
      expect(
        DriveBackup.isGoogleUpload(Uri.parse(other)),
        isFalse,
        reason: other,
      );
    }
  });

  test('linking learns which Google account it is', () async {
    final preferences = BackupSettings();
    final sync = DriveSync(
      drive(),
      preferences,
      withBackup: (use, {withPhotos = true}) =>
          use(backup('記帳本-1.etbk', 'one')),
      revision: () => 1,
      ledger: 'L1',
    );
    addTearDown(sync.dispose);
    expect(sync.account, isNull);
    await sync.link();
    expect(sync.account, 'me@example.com');
    await sync.unlink();
    expect(sync.account, isNull);
  });

  test('while Gmail is read too, unlinking leaves Google\'s leave as it is: '
      'it is one for both', () async {
    final sync = DriveSync(
      drive(),
      BackupSettings(),
      withBackup: (use, {withPhotos = true}) =>
          use(backup('記帳本-1.etbk', 'one')),
      revision: () => 1,
      ledger: 'L1',
      leaveShared: () => true,
    );
    addTearDown(sync.dispose);
    await sync.link();
    await sync.unlink();
    expect(sync.linked, isFalse);
    expect(http.revoked, isEmpty);
    expect(forgotten, ['token0']);
  });

  test('a backup sent through DriveSync is marked with the key epoch now, '
      'listed and moved to the trash by it', () async {
    var epoch = 1;
    final sync = DriveSync(
      drive(),
      BackupSettings(),
      withBackup: (use, {withPhotos = true}) =>
          use(backup('記帳本-1.etbk', 'one')),
      revision: () => 1,
      ledger: 'L1',
      epoch: () => epoch,
    );
    addTearDown(sync.dispose);
    await sync.backUpNow();
    epoch = 2;
    await sync.backUpNow();
    final listed = await sync.backups();
    expect([for (final f in listed) f.epoch], ['2', '1']);
    await sync.trash(listed.last.id);
    expect([for (final f in await sync.backups()) f.epoch], ['2']);
  });

  test("the newest five of this ledger's backups are kept, whatever else "
      'the folder holds', () async {
    final client = drive();
    // Another ledger's backups, and ones from before backups were marked,
    // share the folder.
    for (var i = 0; i < 6; i++) {
      http.seed('其他-$i.etbk', ledger: 'L2');
    }
    http.seed('舊版.etbk');
    for (var i = 0; i < 12; i++) {
      await client.upload(
        backup('記帳本-$i.etbk', '$i'),
        ledger: 'L1',
        lineage: 'A',
        revision: 100 + i,
      );
      expect(
        [for (final f in await client.list(ledger: 'L1')) f.name],
        [for (var n = i; n >= 0 && n > i - 5; n--) '記帳本-$n.etbk'],
      );
    }
    expect(http.kept.where((f) => f.ledger == 'L2'), hasLength(6));
    // One from before backups carried a lineage stays.
    expect(http.kept.where((f) => f.ledger == null), hasLength(1));
    // The others wait in the Drive trash.
    expect(http.files.values.where((f) => f.trashed), hasLength(7));
  });

  group('marked with the revision each holds', () {
    Future<void> send(int revision, {String lineage = 'A'}) => drive().upload(
      backup('記帳本-$lineage$revision.etbk', '$lineage$revision'),
      ledger: 'L1',
      lineage: lineage,
      revision: revision,
    );
    List<String> there() => [for (final f in http.kept) f.name]..sort();

    test('a backup that came to Drive late is not taken for the newest: '
        'the older revision goes first', () async {
      for (final revision in [10, 11, 12, 13, 14, 3, 15]) {
        await send(revision);
      }
      expect(there(), [for (var r = 11; r <= 15; r++) '記帳本-A$r.etbk']);
      expect((await drive().list()).first.revision, 15);
    });

    test('those sent before backups were marked count as older, the last '
        'to come to Drive first', () async {
      for (var i = 0; i < 4; i++) {
        http.files['old$i'] = DriveRow(
          '記帳本-old$i.etbk',
          const [1],
          // The third came last.
          DateTime.utc(2026, 9, const [1, 2, 9, 3][i]),
          'L1',
          lineage: 'A',
        );
      }
      await send(7);
      expect(there(), hasLength(5));
      await send(8);
      await send(9);
      expect(there(), [
        '記帳本-A7.etbk',
        '記帳本-A8.etbk',
        '記帳本-A9.etbk',
        '記帳本-old2.etbk',
        '記帳本-old3.etbk',
      ]);
    });

    test(
      'after a restore one of the five is the newest from before it',
      () async {
        for (var r = 100; r < 110; r++) {
          await send(r);
        }
        for (var r = 40; r < 50; r++) {
          await send(r, lineage: 'B');
        }
        expect(there(), [
          '記帳本-A109.etbk',
          for (var r = 46; r < 50; r++) '記帳本-B$r.etbk',
        ]);
      },
    );
  });

  test('every page of the folder is listed, not only the first', () async {
    final client = drive();
    await client.upload(backup('記帳本-0.etbk', '0'), ledger: 'L1');
    // 100 a page: 230 more makes 231, three pages (100 + 100 + 31).
    for (var i = 0; i < 230; i++) {
      http.seed('舊-$i.etbk', ledger: 'L1', epoch: 1);
    }
    expect(DriveBackup.pageSize, 100);
    // Only the listing below: the upload's own clean-up listed too.
    http.sent.clear();
    final listed = await client.list(ledger: 'L1');
    expect(listed, hasLength(231));
    expect({for (final f in listed) f.id}, hasLength(231));
    final asked = [
      for (final s in http.sent)
        if (s.method == 'GET' &&
            s.url.path == '/drive/v3/files' &&
            !s.url.queryParameters['q']!.contains('mimeType'))
          s.url.queryParameters['pageToken'],
    ];
    expect(asked, [null, '100', '200']);
  });

  test('a failed cleanup does not undo the upload', () async {
    final client = drive();
    http.trashFails = true;
    for (var i = 0; i < 7; i++) {
      await client.upload(
        backup('記帳本-$i.etbk', '$i'),
        ledger: 'L1',
        lineage: 'A',
        revision: i,
      );
    }
    expect(http.kept, hasLength(7));
  });

  group('with 30 daily backups there', () {
    setUp(() async {
      http.step = const Duration(days: 1);
      for (var i = 0; i < 30; i++) {
        http.files['d$i'] = DriveRow(
          '記帳本-d$i.etbk',
          const [1],
          DateTime.utc(2026, 9).add(Duration(days: i)),
          'L1',
          lineage: 'A',
        );
      }
    });

    Future<void> send() => drive().upload(
      backup('記帳本-new.etbk', 'new backup'),
      ledger: 'L1',
      lineage: 'A',
      revision: 31,
    );

    test('all but five go at once when the new one is there', () async {
      await send();
      expect([for (final f in http.kept) f.name]..sort(), [
        for (var i = 26; i < 30; i++) '記帳本-d$i.etbk',
        '記帳本-new.etbk',
      ]);
    });

    for (final (said, spoil) in <(String, void Function(FakeDrive))>[
      ('of another size', (http) => http.keeps = 4),
      ('of the same size but not the same', (http) => http.spoils = true),
    ]) {
      test('a copy Drive has $said is said, taken away, and lets none '
          'go', () async {
        spoil(http);
        await expectLater(
          send(),
          throwsA(
            isA<DriveException>().having(
              (e) => e.problem,
              'problem',
              DriveProblem.refused,
            ),
          ),
        );
        expect(
          [for (final f in http.kept) f.name],
          [for (var i = 0; i < 30; i++) '記帳本-d$i.etbk'],
        );
      });
    }

    for (final (said, lessen) in <(String, void Function(FakeDrive))>[
      ('said not to be all', (http) => http.incomplete = true),
      ('longer than is read', (http) => http.endless = true),
      (
        'without the one just sent',
        (http) => http.unlisted.add('記帳本-new.etbk'),
      ),
    ]) {
      test('a list $said lets none go, and the upload stands', () async {
        lessen(http);
        await send();
        expect(http.kept, hasLength(31));
      });
    }
  });

  test('a token Google refuses is forgotten and asked for again', () async {
    http.expired = 1;
    final client = drive();
    expect(await client.list(), isEmpty);
    expect(tokens, ['token0', 'token1']);
    expect(forgotten, ['token0']);

    // The same happens part way through an upload and a download.
    await client.upload(backup('記帳本.etbk', 'one'), ledger: 'L1');
    http.expired = 1;
    await client.upload(backup('記帳本-2.etbk', 'two'), ledger: 'L1');
    final newest = (await client.list()).first;
    http.expired = 1;
    final into = File('${directory.path}/restore.etbk');
    await client.download(newest.id, into);
    expect(into.readAsStringSync(), 'two');
    expect(tokens, ['token0', 'token1', 'token2', 'token3']);
  });

  test('without access nothing is sent', () async {
    allowed = false;
    final client = drive();
    expect(await client.signIn(), isFalse);
    await expectLater(
      client.list(),
      throwsA(
        isA<DriveException>().having(
          (e) => e.problem,
          'problem',
          DriveProblem.notAllowed,
        ),
      ),
    );
    expect(http.sent, isEmpty);
  });

  test('a daily backup goes up only when due and changed, '
      'with the photos only when asked', () async {
    var now = DateTime.utc(2026, 10, 1);
    var revision = 1;
    final sentPhotos = <bool>[];
    final preferences = await keptIn(BackupSettings(), directory);
    var written = 0;
    final sync = DriveSync(
      drive(),
      preferences,
      withBackup: (use, {withPhotos = true}) async {
        sentPhotos.add(withPhotos);
        final file = backup('記帳本-${written++}.etbk', 'x');
        try {
          await use(file);
        } finally {
          file.deleteSync();
        }
      },
      revision: () => revision,
      ledger: 'L1',
      clock: () => now,
    );
    addTearDown(sync.dispose);

    // Not linked: nothing.
    expect(await sync.backUpIfDue(), isFalse);
    expect(await sync.link(), isTrue);
    expect(http.files, hasLength(1));
    expect(sync.backedUp, now);

    now = now.add(const Duration(days: 1));
    // Nothing changed since.
    expect(await sync.backUpIfDue(), isFalse);
    revision = 2;
    expect(await sync.backUpIfDue(), isTrue);
    expect(http.files, hasLength(2));
    // Too soon after.
    revision = 3;
    now = now.add(const Duration(hours: 12));
    expect(await sync.backUpIfDue(), isFalse);
    // Noted while the clock was a year on, then put right: due
    // at once, and noted at the right time again.
    final right = now;
    now = DateTime.utc(2027, 10, 1);
    revision = 4;
    expect(await sync.backUpIfDue(), isTrue);
    now = right;
    expect(await sync.backUpIfDue(), isTrue);
    expect(sync.backedUp, right);
    expect(await sync.backUpIfDue(), isFalse);
    revision = 3;
    // The ledger alone until the photos are asked for, then sent at once.
    expect(sentPhotos, [false, false, false, false]);
    await sync.setPhotos(true);
    expect(sentPhotos, [false, false, false, false, true]);

    // Kept for the next start.
    await preferences.saved;
    final again = await keptIn(BackupSettings(), directory);
    expect(again.driveLinked, isTrue);
    expect(again.drivePhotos, isTrue);
    expect(again.driveRevision, 3);

    await sync.unlink();
    expect(preferences.driveLinked, isFalse);
    // Google is asked to take the access back, so the next link asks for
    // an account again.
    expect(http.revoked, ['token0']);
    expect(forgotten, ['token0']);
    // The plain copies are gone.
    expect(
      directory.listSync().whereType<File>().where(
        (f) => f.path.endsWith('.etbk'),
      ),
      isEmpty,
    );
  });

  test(
    'a second ledger screen does not send a backup while one goes up',
    () async {
      final preferences = await keptIn(BackupSettings(), directory);
      final hold = Completer<void>();
      DriveSync make() => DriveSync(
        drive(),
        preferences,
        withBackup: (use, {withPhotos = true}) async {
          await hold.future;
          final file = backup('記帳本.etbk', 'x');
          try {
            await use(file);
          } finally {
            file.deleteSync();
          }
        },
        revision: () => 1,
        ledger: 'L1',
      );
      final first = make();
      final second = make();
      addTearDown(first.dispose);
      addTearDown(second.dispose);
      preferences.driveLink(DateTime.utc(2026));
      final going = first.backUpNow();
      expect(second.busy, isTrue);
      expect(await second.backUpIfDue(), isFalse);
      hold.complete();
      await going;
      expect(second.busy, isFalse);
      expect(http.kept, hasLength(1));
    },
  );

  test('a backup with the photos waits for Wi-Fi; the ledger alone does '
      'not', () async {
    final preferences = await keptIn(BackupSettings(), directory);
    var wifi = false;
    final sync = DriveSync(
      drive(),
      preferences,
      withBackup: (use, {withPhotos = true}) async {
        final file = backup('記帳本.etbk', 'x');
        try {
          await use(file);
        } finally {
          file.deleteSync();
        }
      },
      revision: () => 1,
      ledger: 'L1',
      unmetered: () async => wifi,
    );
    addTearDown(sync.dispose);
    preferences
      ..driveLink(DateTime.utc(2026))
      ..update(drivePhotos: true);
    expect(await sync.backUpIfDue(), isFalse);
    expect(http.kept, isEmpty);
    wifi = true;
    expect(await sync.backUpIfDue(), isTrue);
    expect(http.kept, hasLength(1));
    // Without the photos, a day later and changed, on mobile data.
    wifi = false;
    preferences.update(drivePhotos: false);
    preferences.driveBackup(
      DateTime.now().subtract(const Duration(days: 2)),
      0,
    );
    expect(await sync.backUpIfDue(), isTrue);
  });

  test('photos turned on off Wi-Fi wait for it, and then go at the next '
      'start on it, due or not', () async {
    final preferences = await keptIn(BackupSettings(), directory);
    var wifi = false;
    final sentPhotos = <bool>[];
    final sync = DriveSync(
      drive(),
      preferences,
      withBackup: (use, {withPhotos = true}) async {
        sentPhotos.add(withPhotos);
        final file = backup('記帳本.etbk', 'x');
        try {
          await use(file);
        } finally {
          file.deleteSync();
        }
      },
      revision: () => 1,
      ledger: 'L1',
      unmetered: () async => wifi,
    );
    addTearDown(sync.dispose);
    preferences.driveLink(DateTime.utc(2026));
    // Just backed up, the ledger unchanged since: not due by the clock.
    preferences.driveBackup(DateTime.now(), 1);
    expect(preferences.photosOnWifi, isTrue);
    expect(await sync.setPhotos(true), PhotosTurnedOn.waiting);
    expect(http.kept, isEmpty);
    expect(preferences.drivePhotosWaiting, isTrue);
    // Kept for the next start.
    await preferences.saved;
    expect(
      (await keptIn(BackupSettings(), directory)).drivePhotosWaiting,
      isTrue,
    );
    // Still on mobile data at the next start.
    expect(await sync.backUpIfDue(), isFalse);
    expect(http.kept, isEmpty);
    wifi = true;
    expect(await sync.backUpIfDue(), isTrue);
    expect(sentPhotos, [true]);
    expect(preferences.drivePhotosWaiting, isFalse);
    // Not again until due.
    expect(await sync.backUpIfDue(), isFalse);
  });

  test('photos turned on off Wi-Fi go at once when the person let them use '
      'any network', () async {
    final preferences = await keptIn(BackupSettings(), directory);
    final sync = DriveSync(
      drive(),
      preferences,
      withBackup: (use, {withPhotos = true}) async {
        final file = backup('記帳本.etbk', 'x');
        try {
          await use(file);
        } finally {
          file.deleteSync();
        }
      },
      revision: () => 1,
      ledger: 'L1',
      unmetered: () async => false,
    );
    addTearDown(sync.dispose);
    preferences
      ..driveLink(DateTime.utc(2026))
      ..update(photosOnWifi: false);
    expect(await sync.setPhotos(true), PhotosTurnedOn.sent);
    expect(http.kept, hasLength(1));
  });

  testWidgets('a sign-in Google never answers gives up, and the next backup '
      'goes up', (tester) async {
    var answer = Completer<String?>();
    var asked = 0;
    final client = DriveBackup(
      http,
      token: ({required interactive}) {
        asked++;
        return answer.future;
      },
      forget: (token) async {},
    );
    final sync = DriveSync(
      client,
      BackupSettings(),
      withBackup: (use, {withPhotos = true}) => use(File('unused.etbk')),
      revision: () => 1,
      ledger: 'L1',
    );
    addTearDown(sync.dispose);
    final stages = <DriveStage?>[];
    sync.addListener(() => stages.add(sync.stage));

    Object? failed;
    final first = sync.backUpNow().catchError((Object e) => failed = e);
    await tester.pump();
    expect(sync.busy, isTrue);
    expect(stages, [DriveStage.packing, DriveStage.uploading]);
    // Google's screen closed without a word: nothing comes back.
    await tester.pump(DriveBackup.signInWait);
    await first;
    expect(
      failed,
      isA<DriveException>().having(
        (e) => e.problem,
        'problem',
        DriveProblem.noAnswer,
      ),
    );
    expect(sync.busy, isFalse, reason: 'the next backup is not held');
    expect(sync.stage, isNull);

    // The next one asks again, and goes up.
    answer = Completer()..complete('token');
    await tester.runAsync(() => sync.backUpNow().catchError((Object _) {}));
    expect(asked, 2);
  });
}
