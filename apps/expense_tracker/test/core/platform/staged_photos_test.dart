import 'dart:io';

import 'package:expense_tracker/src/core/platform/app_files.dart';
import 'package:expense_tracker/src/core/platform/staged_photos.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory staged;

  setUp(() async {
    staged = await Directory.systemTemp.createTemp('staged_photos');
  });
  tearDown(() => staged.delete(recursive: true));

  test('a photo is staged in the receipts folder', () async {
    await StagedPhotos(staged).add('a1.jpg', [1, 2, 3]);
    final file = File('${staged.path}/${AppFiles.receipts}/a1.jpg');
    expect(await file.readAsBytes(), [1, 2, 3]);
  });

  test('a name made only of dots is skipped, not a failed restore', () async {
    final photos = StagedPhotos(staged);
    await photos.add('..', [1]);
    await photos.add('.', [2]);
    await photos.add('../x', [3]);
    final folder = Directory('${staged.path}/${AppFiles.receipts}');
    expect(
      folder.existsSync() ? folder.listSync() : const <FileSystemEntity>[],
      isEmpty,
    );
  });
}
