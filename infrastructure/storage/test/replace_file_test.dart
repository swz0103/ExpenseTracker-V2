import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:storage/files.dart';
import 'package:test/test.dart';

/// The size of each write in the stop test: big enough that a stop lands
/// mostly while the copy is being written.
const _size = 8 << 20;

/// Writes [_size] bytes of 1, 2, 3, … over the file at `args[0]` for ever,
/// telling `args[1]` after the first.
Future<void> _writeForEver(List<Object> args) async {
  final file = File(args[0] as String);
  final told = args[1] as SendPort;
  for (var n = 1; ; n++) {
    await replaceFile(file, Uint8List(_size)..fillRange(0, _size, n % 250));
    if (n == 1) told.send(true);
  }
}

void main() {
  late Directory folder;
  setUp(() => folder = Directory.systemTemp.createTempSync('replace_file'));
  tearDown(() => folder.deleteSync(recursive: true));

  List<String> names() =>
      [for (final e in folder.listSync()) e.path.split('/').last]..sort();

  group('replaceFile', () {
    test('writes the file, then writes it over, leaving no copy', () async {
      final file = File('${folder.path}/a.json');
      await replaceFile(file, [1, 2, 3]);
      expect(file.readAsBytesSync(), [1, 2, 3]);
      await replaceFile(file, [4]);
      expect(file.readAsBytesSync(), [4]);
      expect(names(), ['a.json']);
    });

    test('a rename that fails takes its copy away and throws', () async {
      // A folder that is not empty cannot be renamed over.
      final taken = Directory('${folder.path}/a.json')..createSync();
      File('${taken.path}/inside').writeAsStringSync('kept');
      await expectLater(
        replaceFile(File(taken.path), [1]),
        throwsA(isA<FileSystemException>()),
      );
      expect(names(), ['a.json']);
      expect(File('${taken.path}/inside').readAsStringSync(), 'kept');
    });

    test('a write that fails throws and leaves nothing', () async {
      final file = File('${folder.path}/missing/a.json');
      await expectLater(
        replaceFile(file, [1]),
        throwsA(isA<FileSystemException>()),
      );
      expect(names(), isEmpty);
    });

    test('writers at once: one whole file, no copy left', () async {
      final file = File('${folder.path}/a.json');
      await Future.wait([
        for (var n = 1; n <= 20; n++) replaceFile(file, List.filled(4096, n)),
      ]);
      final bytes = file.readAsBytesSync();
      expect(bytes, hasLength(4096));
      expect(bytes.toSet(), hasLength(1));
      expect(names(), ['a.json']);
    });

    test('a stop between the write and the rename leaves the old file '
        'whole, and the next start clears the copy', () async {
      final file = File('${folder.path}/a.json');
      var stoppedBeside = false;
      for (var tries = 0; tries < 20 && !stoppedBeside; tries++) {
        final told = ReceivePort();
        final writer = await Isolate.spawn(_writeForEver, [
          file.path,
          told.sendPort,
        ]);
        await told.first;
        await Future<void>.delayed(Duration(milliseconds: 3 * tries));
        writer.kill(priority: Isolate.immediate);
        // What the I/O threads were doing when it stopped ends.
        await Future<void>.delayed(const Duration(milliseconds: 300));
        final bytes = file.readAsBytesSync();
        expect(bytes, hasLength(_size));
        expect(bytes.toSet(), hasLength(1));
        final beside = names().length - 1;
        stoppedBeside = beside > 0;
        expect(
          await clearReplaceLeftovers(folder, (n) => n == 'a.json'),
          hasLength(beside),
        );
        expect(names(), ['a.json']);
      }
      expect(stoppedBeside, isTrue, reason: 'no stop landed in a write');
    });
  });

  group('clearReplaceLeftovers', () {
    void touch(String name, [DateTime? at]) {
      final file = File('${folder.path}/$name')..writeAsStringSync(name);
      if (at != null) file.setLastModifiedSync(at);
    }

    test(
      'deletes the copies beside the kept names, and nothing else',
      () async {
        for (final name in [
          'a.json',
          'a.json.123.new', // replaceFile's
          'a.json.1733700000000000.new', // BackupWorker.kt's
          'a.json.new', // a fixed-name writer's
          'a.json.x.new', // not a copy's name
          'b.json.5.new', // not kept
          'a.jsonx.5.new',
          'a.json.5.old',
        ]) {
          touch(name);
        }
        Directory('${folder.path}/a.json.7.new').createSync();
        final deleted = await clearReplaceLeftovers(
          folder,
          (n) => n == 'a.json',
        );
        expect(deleted..sort(), [
          'a.json.123.new',
          'a.json.1733700000000000.new',
          'a.json.new',
        ]);
        expect(names(), [
          'a.json',
          'a.json.5.old',
          'a.json.7.new',
          'a.json.x.new',
          'a.jsonx.5.new',
          'b.json.5.new',
        ]);
      },
    );

    test('a kept name that ends in a number is told by its own copy', () async {
      touch('v.2.new');
      touch('v.2.9.new');
      expect((await clearReplaceLeftovers(folder, (n) => n == 'v.2'))..sort(), [
        'v.2.9.new',
        'v.2.new',
      ]);
    });

    test('kept by a rule: every item of a folder', () async {
      touch('1-2.json.44.new');
      touch('3-4.json.new');
      touch('5-6.json');
      expect(
        (await clearReplaceLeftovers(folder, (n) => n.endsWith('.json')))
          ..sort(),
        ['1-2.json.44.new', '3-4.json.new'],
      );
      expect(names(), ['5-6.json']);
    });

    test('with an age, a copy still being written is left', () async {
      final now = DateTime(2026, 12, 8, 12);
      touch('a.json.1.new', now.subtract(const Duration(minutes: 10)));
      touch('a.json.2.new', now.subtract(const Duration(minutes: 1)));
      expect(
        await clearReplaceLeftovers(
          folder,
          (n) => n == 'a.json',
          olderThan: const Duration(minutes: 5),
          now: now,
        ),
        ['a.json.1.new'],
      );
      expect(names(), ['a.json.2.new']);
    });

    test('a writer under way meanwhile still renames its copy', () async {
      final file = File('${folder.path}/a.json');
      final writes = [
        for (var n = 1; n <= 10; n++)
          replaceFile(file, List.filled(1 << 16, n)),
      ];
      final swept = clearReplaceLeftovers(
        folder,
        (n) => n == 'a.json',
        olderThan: const Duration(minutes: 5),
      );
      await Future.wait(writes);
      expect(await swept, isEmpty);
      expect(names(), ['a.json']);
    });

    test('a folder that is not there has none', () async {
      final errors = <Object>[];
      expect(
        await clearReplaceLeftovers(
          Directory('${folder.path}/none'),
          (_) => true,
          failed: (e, _) => errors.add(e),
        ),
        isEmpty,
      );
      expect(errors, isEmpty);
    });

    test('a copy gone before it is deleted goes to failed', () async {
      touch('a.json.1.new');
      final errors = <Object>[];
      final deleted = await clearReplaceLeftovers(folder, (n) {
        // Taken away by someone else between the listing and the delete.
        File('${folder.path}/a.json.1.new').deleteSync();
        return true;
      }, failed: (e, _) => errors.add(e));
      expect(deleted, isEmpty);
      expect(errors.single, isA<FileSystemException>());
    });
  });

  test('the folder a file is renamed into is flushed too, where the '
      'platform allows', () {
    expect(syncFolder(folder), Platform.isWindows ? isFalse : isTrue);
    expect(syncFolder(Directory('${folder.path}/not-there')), isFalse);
  });
}
