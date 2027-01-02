import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:expense_tracker/src/features/backup/model/backup_settings.dart';
import 'package:expense_tracker/src/features/backup/model/outbox.dart';
import 'package:expense_tracker/src/features/backup/model/phone_backup.dart'
    show BackupFacts, BackupHead;
import 'package:expense_tracker/src/core/diagnostics/error_log.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault/ledger_backup.dart' show BackupHeader;

/// The versions the app reads, as the app layer hands them over.
final _readable = [...BackupHeader.readable]..sort();

void main() {
  late Directory directory;
  late BackupSettings preferences;
  late List<bool> scheduled;
  var revision = 1;
  var written = 0;
  var reads = 0;

  setUp(() {
    directory = Directory.systemTemp.createTempSync('outbox-');
    preferences = BackupSettings();
    scheduled = [];
    revision = 1;
    written = 0;
    reads = 0;
  });
  tearDown(() => directory.deleteSync(recursive: true));

  /// The phone's clock as the outbox reads it.
  var now = DateTime.utc(2026, 10, 28, 9);
  setUp(() => now = DateTime.utc(2026, 10, 28, 9));

  Outbox outbox({
    String ledger = 'ledger-one',
    List<int>? readable,
    BackupHead? head,
  }) => Outbox(
    directory,
    preferences,
    write: (places) async {
      reads++;
      return [
        for (final (:folder, :withPhotos) in places)
          (
            file:
                (File('${folder.path}/記帳本-${++written}.etbk')
                    ..parent.createSync(recursive: true))
                  ..writeAsStringSync(
                    'backup $revision${withPhotos ? ' with photos' : ''}',
                  ),
            photos: [
              if (withPhotos) ...[
                (name: 'r1.etr', length: 40),
                (name: 'r2.etr', length: 7),
              ],
            ],
          ),
      ];
    },
    revision: () => revision,
    ledger: ledger,
    readable: readable ?? _readable,
    head: head,
    schedule: ({required on}) async => scheduled.add(on),
    clock: () => now,
  );

  Directory folder() => Outbox.folderOf(directory);
  Map<String, Object?> ready() =>
      jsonDecode(File('${folder().path}/ready.json').readAsStringSync())
          as Map<String, Object?>;
  List<String> backups() => [
    for (final f in folder().listSync())
      if (f.path.endsWith('.etbk')) f.uri.pathSegments.last,
  ];
  void deliver(Map<String, Object?> json) => (File(
    '${folder().path}/delivered.json',
  )..parent.createSync(recursive: true)).writeAsStringSync(jsonEncode(json));

  test('no version handed over is a mistake of the app, caught '
      'where it is made', () {
    expect(() => outbox(readable: const []), throwsA(isA<AssertionError>()));
  });

  test('nothing is left, and the job stops, with nowhere to deliver', () async {
    expect(await outbox().prepare(), isFalse);
    expect(scheduled, [false]);
    expect(folder().existsSync(), isFalse);
  });

  test('a changed ledger is left once, the one before replaced', () async {
    preferences.phoneFolderSet('content://tree/backups', name: '備份');
    final box = outbox();
    expect(await box.prepare(), isTrue);
    expect(scheduled, [true]);
    expect(ready(), {
      'v': 8,
      'file': '記帳本-1.etbk',
      'photos': true,
      // For the job to add: the file only names them.
      'photoFiles': [
        ['r1.etr', 40],
        ['r2.etr', 7],
      ],
      'drivePhotos': false,
      'revision': 1,
      'ledger': 'ledger-one',
      'mark': 'ledger',
      'at': DateTime.utc(2026, 10, 28, 9).millisecondsSinceEpoch,
      // The rules the job follows; it keeps none of its own.
      'plan': {
        'keepMost': 5,
        'keepOthers': 3,
        'daily': 86400000, // 24 × 60 × 60 × 1000
        'weekly': 604800000, // 7 × 86,400,000
        'drive': 86400000,
        'phoneName': '記帳本-ledger-20261028-0900.etbk',
        'phonePrefix': '記帳本-ledger-',
        'suffix': '.etbk',
        'driveFolder': '記帳本備份',
        'readable': [3, 4, 5, 6],
      },
    });
    // Unchanged: not written again.
    expect(await box.prepare(), isFalse);
    revision = 2;
    expect(await box.prepare(), isTrue);
    expect(backups(), ['記帳本-2.etbk']);
    expect(ready()['revision'], 2);
  });

  test('the job is told the key the backup was sealed with, read from the '
      'file itself: marked with it on Drive, one sent after a reset of the '
      'keys is not taken for one sealed before it', () async {
    preferences.driveLink(DateTime.utc(2026, 10, 28));
    expect(
      await outbox(
        // As the header says it: the revision's digit stands for the key.
        head: (
          start: 8,
          extent: (first) => 8,
          epochIn: (leading) => int.parse(String.fromCharCode(leading[7])) + 1,
        ),
      ).prepare(),
      isTrue,
    );
    expect(ready()['epoch'], 2);
  });

  test('a backup left by an older version is written again, with the '
      'rules handed over now', () async {
    preferences.phoneFolderSet('content://tree/backups', name: '備份');
    final box = outbox();
    expect(await box.prepare(), isTrue);
    final old = ready()
      ..['v'] = 7
      ..remove('photoFiles');
    File('${folder().path}/ready.json').writeAsStringSync(jsonEncode(old));
    expect(await box.prepare(), isTrue);
    expect(ready()['v'], 8);
    expect(ready()['photoFiles'], hasLength(2));
    expect(backups(), ['記帳本-2.etbk']);
    expect(await box.prepare(), isFalse);
  });

  test('a change kept while the backup is written is handed '
      'over as the revision the backup holds', () async {
    preferences.phoneFolderSet('content://tree/backups', name: '備份');
    final BackupFacts facts = (
      start: 64,
      extent: (first) => first.length,
      markIn: (leading) => (
        revision: int.parse(
          RegExp(r'^backup (\d+)').firstMatch(utf8.decode(leading))![1]!,
        ),
        lineage: 'k3',
      ),
    );
    final box = Outbox(
      directory,
      preferences,
      write: (places) async {
        final folder = places.single.folder..createSync(recursive: true);
        // An edit kept between asking the revision and writing.
        revision++;
        return [
          (
            file: File('${folder.path}/記帳本-$revision.etbk')
              ..writeAsStringSync('backup $revision'),
            photos: const [],
          ),
        ];
      },
      revision: () => revision,
      ledger: 'ledger-one',
      readable: _readable,
      facts: facts,
      clock: () => now,
    );
    expect(await box.prepare(), isTrue);
    expect(ready()['revision'], 2);
    // And its lineage, for the job to mark it with on Drive.
    expect(ready()['lineage'], 'k3');
  });

  test('a revision every place already holds is not left', () async {
    preferences
      ..phoneFolderSet('content://tree/backups', name: '備份')
      ..phoneBackup(DateTime.utc(2026, 10, 27), 1)
      ..driveLink(DateTime.utc(2026))
      ..driveBackup(DateTime.utc(2026, 10, 27), 1);
    expect(await outbox().prepare(), isFalse);
    preferences.driveBackup(DateTime.utc(2026, 10, 27), 0);
    expect(await outbox().prepare(), isTrue);
  });

  test('what the job delivered is noted, for this ledger and folder', () async {
    preferences
      ..phoneFolderSet('content://tree/backups', name: '備份')
      ..driveLink(DateTime.utc(2026));
    final box = outbox();
    await box.prepare();
    final at = DateTime.utc(2026, 10, 28, 15);
    deliver({
      'phone': {
        'at': at.millisecondsSinceEpoch,
        'revision': 1,
        'ledger': 'ledger-one',
        'uri': 'content://tree/backups',
      },
      'drive': {
        'at': at.millisecondsSinceEpoch,
        'revision': 1,
        'ledger': 'ledger-one',
      },
      'problems': <String, Object?>{},
    });
    now = DateTime.utc(2026, 10, 29);
    expect(box.collect(), isEmpty);
    expect(preferences.phoneBackedUp, at);
    expect(preferences.phoneRevision, 1);
    expect(preferences.driveBackedUp, at);
    expect(preferences.driveRevision, 1);
  });

  test('a delivery the job noted while the clock was set a year on '
      'is not taken once it is put right: it would hold the next backups '
      'for that year', () async {
    preferences
      ..phoneFolderSet('content://tree/backups', name: '備份')
      ..driveLink(DateTime.utc(2026))
      ..phoneBackup(DateTime.utc(2026, 10, 27), 1)
      ..driveBackup(DateTime.utc(2026, 10, 27), 1);
    final box = outbox();
    final ahead = DateTime.utc(2027, 10, 28).millisecondsSinceEpoch;
    deliver({
      'phone': {
        'at': ahead,
        'revision': 2,
        'ledger': 'ledger-one',
        'uri': 'content://tree/backups',
      },
      'drive': {'at': ahead, 'revision': 2, 'ledger': 'ledger-one'},
    });
    box.collect();
    expect(preferences.phoneBackedUp, DateTime.utc(2026, 10, 27));
    expect(preferences.driveBackedUp, DateTime.utc(2026, 10, 27));
    expect(preferences.phoneRevision, 1);
  });

  test('the revision delivered, as a restore reads it: the highest of the '
      'preferences, the job\'s notes and the backup waiting', () {
    expect(Outbox.deliveredRevision(directory, preferences), 0);
    preferences
      ..phoneFolderSet('content://tree/backups', name: '備份')
      ..phoneBackup(DateTime.utc(2026, 10, 28), 40)
      ..driveBackup(DateTime.utc(2026, 10, 28), 41);
    expect(Outbox.deliveredRevision(directory, preferences), 41);
    // The job delivered 57 while the app was closed, not read back yet.
    deliver({
      'phone': {'at': 1, 'revision': 57, 'ledger': 'ledger-one', 'uri': 'x'},
      'drive': {'at': 1, 'revision': 50, 'ledger': 'ledger-one'},
    });
    expect(Outbox.deliveredRevision(directory, preferences), 57);
    // A backup at 60 waits for the job.
    File(
      '${folder().path}/ready.json',
    ).writeAsStringSync(jsonEncode({'revision': 60, 'ledger': 'ledger-one'}));
    expect(Outbox.deliveredRevision(directory, preferences), 60);
  });

  test('another ledger\'s or folder\'s delivery is not this one\'s', () async {
    preferences.phoneFolderSet('content://tree/other', name: '別的');
    final box = outbox();
    final at = DateTime.utc(2026, 10, 28, 15).millisecondsSinceEpoch;
    deliver({
      'phone': {
        'at': at,
        'revision': 1,
        'ledger': 'ledger-one',
        'uri': 'content://tree/backups',
      },
    });
    box.collect();
    expect(preferences.phoneBackedUp, isNull);
    preferences.phoneFolderSet('content://tree/backups', name: '備份');
    expect(outbox(ledger: 'ledger-two').collect(), isEmpty);
    expect(preferences.phoneBackedUp, isNull);
  });

  test('what went to the Drive account linked before is not on the one '
      'linked now', () {
    preferences.driveLink(DateTime.utc(2026, 10, 28, 8));
    final box = outbox();
    void sentAt(DateTime at) => deliver({
      'drive': {
        'at': at.millisecondsSinceEpoch,
        'revision': 1,
        'ledger': 'ledger-one',
      },
    });
    sentAt(DateTime.utc(2026, 10, 28, 7));
    box.collect();
    expect(preferences.driveBackedUp, isNull);
    sentAt(DateTime.utc(2026, 10, 28, 8, 30));
    box.collect();
    expect(preferences.driveRevision, 1);
    // Linked by a clock set a year on: what comes after is still taken.
    preferences.driveLink(DateTime.utc(2027, 10, 28));
    box.collect();
    expect(preferences.driveRevision, 1);
  });

  test('a problem put right since is not said again at each start', () {
    preferences
      ..phoneFolderSet('content://tree/backups', name: '備份')
      ..driveLink(DateTime.utc(2026));
    folder().createSync(recursive: true);
    final at = DateTime.utc(2026, 10, 28, 7);
    final problem = {'at': at.millisecondsSinceEpoch, 'message': 'IOException'};
    deliver({
      'problems': {'phone': problem, 'drive': problem, 'run': problem},
    });
    // Each a new start of the app.
    List<String> said() => [for (final p in outbox().collect()) p.place.name];
    expect(said(), ['phone', 'drive', 'run']);
    preferences.phoneBackup(at.add(const Duration(minutes: 1)), 1);
    expect(said(), ['drive', 'run']);
    preferences.driveBackup(at.add(const Duration(minutes: 1)), 1);
    expect(said(), isEmpty);
    // Stopped: no place of the person's any more.
    preferences
      ..phoneFolderSet(null)
      ..driveLink(null);
    expect(said(), isEmpty);
  });

  test('a problem in the background is said once', () async {
    preferences.driveLink(DateTime.utc(2026));
    final box = outbox();
    folder().createSync(recursive: true);
    deliver({
      'problems': {
        'drive': {'at': 5, 'message': 'offline'},
      },
    });
    expect(box.collect().map((p) => '$p'), ['DeliveryFailed(drive offline)']);
    expect(box.collect(), isEmpty);
    deliver({
      'problems': {
        'drive': {'at': 6, 'message': 'offline'},
      },
    });
    expect(box.collect().map((p) => '$p'), ['DeliveryFailed(drive offline)']);
  });

  test('a problem in the background is kept with its place, and its '
      'code as the job handed it, never words', () async {
    preferences
      ..phoneFolderSet('content://tree/backups', name: '備份')
      ..driveLink(DateTime.utc(2026));
    final box = outbox();
    folder().createSync(recursive: true);
    deliver({
      'problems': {
        'phone': {'at': 5, 'message': 'FolderDenied'},
        'drive': {'at': 5, 'message': 'Refused HTTP 403'},
        'elsewhere': {'at': 5, 'message': 'IOException'},
      },
    });
    final [phone, drive] = box.collect();
    expect((phone.step, phone.code), ('背景備份 手機資料夾', 'FolderDenied'));
    expect((drive.step, drive.code), ('背景備份 雲端硬碟', 'Refused HTTP 403'));
    expect(
      ErrorLog.describe(phone),
      'DeliveryFailed: DeliveryFailed(phone FolderDenied)',
    );
    expect(
      ErrorLog.describe(drive),
      'DeliveryFailed: DeliveryFailed(drive Refused HTTP 403)',
    );
    // Words where a code belongs (an older job's) are not kept.
    deliver({
      'problems': {
        'phone': {'at': 6, 'message': '沒有這個資料夾的存取權，請重新選擇'},
        'drive': {'at': 6, 'message': 'alice@example.com'},
      },
    });
    expect([for (final p in box.collect()) p.code], ['Unknown', 'Unknown']);
  });

  test('Drive gets its own copy without the photos when the folder takes '
      'them; with the photos asked for, one copy serves both', () async {
    preferences.phoneFolderSet('content://tree/backups', name: '備份');
    preferences.driveLink(DateTime.utc(2026));
    expect(await outbox().prepare(), isTrue);
    var json = ready();
    final drive = File('${folder().path}/${json['driveFile']}');
    final phone = File('${folder().path}/${json['file']}');
    expect(drive.readAsStringSync(), 'backup 1');
    expect(phone.readAsStringSync(), 'backup 1 with photos');
    expect(json['drivePhotos'], isFalse);
    expect(backups(), hasLength(2));
    // Both from one read of the book.
    expect(reads, 1);

    revision = 2;
    preferences.update(drivePhotos: true);
    expect(await outbox().prepare(), isTrue);
    json = ready();
    expect(json.containsKey('driveFile'), isFalse);
    expect(json['drivePhotos'], isTrue);
    expect(backups(), hasLength(1), reason: 'the copies before are gone');
  });

  test('Drive alone takes the ledger without the photos', () async {
    preferences.driveLink(DateTime.utc(2026));
    expect(await outbox().prepare(), isTrue);
    final json = ready();
    expect(json.containsKey('driveFile'), isFalse);
    expect(
      File('${folder().path}/${json['file']}').readAsStringSync(),
      'backup 1',
    );
    expect(json['photoFiles'], isEmpty);
  });

  group('the backup waiting is written again', () {
    String waits(String key) =>
        File('${folder().path}/${ready()[key]}').readAsStringSync();

    test('for Drive linked since, without the photos the folder was to '
        'take', () async {
      preferences.phoneFolderSet('content://tree/backups', name: '備份');
      final box = outbox();
      expect(await box.prepare(), isTrue);
      preferences.driveLink(DateTime.utc(2026));
      expect(await box.prepare(), isTrue);
      expect(waits('file'), 'backup 1 with photos');
      expect(waits('driveFile'), 'backup 1');
      expect(await box.prepare(), isFalse);
    });

    test('for a folder chosen since, with the photos', () async {
      preferences.driveLink(DateTime.utc(2026));
      final box = outbox();
      expect(await box.prepare(), isTrue);
      expect(waits('file'), 'backup 1');
      preferences.phoneFolderSet('content://tree/backups', name: '備份');
      expect(await box.prepare(), isTrue);
      expect(waits('file'), 'backup 1 with photos');
    });

    test('once the photos are turned off or on for Drive', () async {
      preferences
        ..driveLink(DateTime.utc(2026))
        ..update(drivePhotos: true);
      final box = outbox();
      expect(await box.prepare(), isTrue);
      expect(waits('file'), 'backup 1 with photos');
      preferences.update(drivePhotos: false);
      expect(await box.prepare(), isTrue);
      expect(waits('file'), 'backup 1');
      preferences.update(drivePhotos: true);
      expect(await box.prepare(), isTrue);
      expect(waits('file'), 'backup 1 with photos');
      expect(backups(), hasLength(1));
    });

    test('when a file of it is gone and a place still lacks it', () async {
      preferences
        ..phoneFolderSet('content://tree/backups', name: '備份')
        ..driveLink(DateTime.utc(2026));
      final box = outbox();
      for (final gone in ['file', 'driveFile']) {
        await box.prepare();
        File('${folder().path}/${ready()[gone]}').deleteSync();
        expect(await box.prepare(), isTrue, reason: gone);
        expect(waits('file'), 'backup 1 with photos');
        expect(waits('driveFile'), 'backup 1');
      }
    });

    test('not when every place has it, nor for a file no place still '
        'takes', () async {
      preferences
        ..phoneFolderSet('content://tree/backups', name: '備份')
        ..driveLink(DateTime.utc(2026));
      final box = outbox();
      expect(await box.prepare(), isTrue);
      preferences.phoneBackup(now, 1);
      File('${folder().path}/${ready()['file']}').deleteSync();
      expect(await box.prepare(), isFalse);
      expect(waits('driveFile'), 'backup 1');
      // The app itself sent it to Drive: nothing waits any more, so the
      // job has none to send later, once a newer one went.
      preferences.driveBackup(now, 1);
      expect(await box.prepare(), isFalse);
      expect(backups(), isEmpty);
      expect(File('${folder().path}/ready.json').existsSync(), isFalse);
    });
  });

  test('emptied after a reset of the keys: the waiting backup and what '
      'says it is ready go, even with nowhere to deliver now; what was '
      'delivered is kept', () async {
    preferences.phoneFolderSet('content://tree/backups', name: '備份');
    final box = outbox();
    expect(await box.prepare(), isTrue);
    deliver({'problems': <String, Object?>{}});
    // Delivery turned off since: the backup would otherwise stay for good.
    preferences.phoneFolderSet(null);
    expect(await box.prepare(), isFalse);
    expect(backups(), ['記帳本-1.etbk']);
    await box.empty();
    expect(backups(), isEmpty);
    expect(File('${folder().path}/ready.json').existsSync(), isFalse);
    expect(File('${folder().path}/delivered.json').existsSync(), isTrue);
    // Nothing there at all: nothing to do.
    directory.deleteSync(recursive: true);
    directory.createSync();
    await box.empty();
  });

  test('emptied after a reset, a backup written with the new keys since '
      'stays with what says it is ready; any other goes', () async {
    preferences.phoneFolderSet('content://tree/backups', name: '備份');
    final box = outbox();
    expect(await box.prepare(), isTrue);
    // A leftover of a write cut short beside it.
    File('${folder().path}/記帳本-old.etbk').writeAsStringSync('old');
    await box.empty(current: (file) async => file.path.endsWith('-1.etbk'));
    expect(backups(), ['記帳本-1.etbk']);
    expect(ready()['file'], '記帳本-1.etbk');
    // Sealed with the keys before: it goes.
    await box.empty(current: (file) async => false);
    expect(backups(), isEmpty);
    expect(File('${folder().path}/ready.json').existsSync(), isFalse);
  });

  test('a backup prepared while the outbox is emptied waits for it: it '
      'stays, with what says it is ready', () async {
    preferences.phoneFolderSet('content://tree/backups', name: '備份');
    final box = outbox();
    expect(await box.prepare(), isTrue);
    revision = 2;
    final reading = Completer<bool>();
    // The header of the waiting one is still being read when the app is
    // left with a change.
    final emptied = box.empty(current: (file) => reading.future);
    final prepared = box.prepare();
    await pumpEventQueue();
    reading.complete(false);
    await emptied;
    expect(await prepared, isTrue);
    expect(backups(), ['記帳本-2.etbk']);
    expect(ready()['file'], '記帳本-2.etbk');
  });
}
