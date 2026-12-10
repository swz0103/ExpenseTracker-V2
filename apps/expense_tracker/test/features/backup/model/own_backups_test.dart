import 'dart:io';

import 'package:expense_tracker/src/core/diagnostics/error_log.dart';
import 'package:expense_tracker/src/features/backup/model/own_backups.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory root;
  setUp(() => root = Directory.systemTemp.createTempSync('own-backups-'));
  tearDown(() => root.deleteSync(recursive: true));

  test('review 137 #5: the files of each folder with their end are '
      'counted, with their size; a folder not there counts none', () async {
    final backups = Directory('${root.path}/backups')..createSync();
    final before = Directory('${root.path}/before')..createSync();
    File('${backups.path}/a.etbk').writeAsStringSync('12345');
    File('${backups.path}/b.etbk').writeAsStringSync('123');
    File('${backups.path}/note.txt').writeAsStringSync('ignored');
    Directory('${backups.path}/x.etbk').createSync();
    File('${before.path}/c.db.bak').writeAsStringSync('12');
    final found = await countFiles([
      (backups, '.etbk'),
      (before, '.db.bak'),
      (Directory('${root.path}/none'), '.etbk'),
    ]);
    expect(found, (count: 3, bytes: 10));
  });

  test('a folder that cannot be read: none shown, the failure noted', () async {
    final before = ErrorLog.instance.entries.length;
    final found = await countFiles([(_Unreadable(), '.etbk')]);
    expect(found, isNull);
    expect(ErrorLog.instance.entries.length, before + 1);
  });
}

/// A folder there, whose listing fails.
final class _Unreadable implements Directory {
  @override
  Future<bool> exists() async => true;

  @override
  Stream<FileSystemEntity> list({
    bool recursive = false,
    bool followLinks = true,
  }) => Stream.error(const FileSystemException('denied'));

  @override
  Object? noSuchMethod(Invocation invocation) =>
      throw UnimplementedError('${invocation.memberName}');
}
