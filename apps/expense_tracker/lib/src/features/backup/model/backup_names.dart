import 'dart:io';
import 'dart:math';

import 'package:core/foundation_values.dart' show BusinessDate, twoDigits;

import 'backup_rules.dart';

/// Where a backup is written, and whether it carries the receipt photos.
typedef BackupPlace = ({Directory folder, bool withPhotos});

/// A backup written to be delivered later: its file, and the receipt
/// photos it names but does not hold, in the order it names them, each
/// with its length. Whoever delivers it adds them at its end
/// (`BackupTarget.filesLater`), read from where the app keeps them.
typedef BackupLeft = ({File file, List<({String name, int length})> photos});

/// Where a backup taken at [now] is written in each of [folders], named
/// [name] and the time it was taken: the file it will be, and the part
/// file it is written as beside it, renamed once whole. A write cut
/// short, as when the phone stops the app, never looks like a backup,
/// and so never takes the place of one of the good ones kept; the part's
/// name is its own, so no other write can take it away before the
/// rename. Two in the same folder in the same millisecond, as the
/// outbox writes them, are told apart by a number.
Future<List<({File file, File part})>> backupFilesIn(
  List<Directory> folders,
  String name,
  DateTime now,
) async {
  final two = twoDigits;
  final stamp =
      '${BusinessDate.of(now).compact}'
      '-${two(now.hour)}${two(now.minute)}${two(now.second)}'
      '${now.millisecond.toString().padLeft(3, '0')}';
  final named = <({File file, File part})>[];
  bool taken(File file) =>
      file.existsSync() || named.any((n) => n.file.path == file.path);
  for (final folder in folders) {
    await folder.create(recursive: true);
    var file = File('${folder.path}/$name-$stamp${BackupRules.suffix}');
    for (var n = 2; taken(file); n++) {
      file = File('${folder.path}/$name-$stamp-$n${BackupRules.suffix}');
    }
    named.add((file: file, part: File('${file.path}.${_tag()}.part')));
  }
  return named;
}

/// Two draws below 2^30, naming a part file apart from any other: `1 <<
/// 32` is 0 on the web, where `nextInt(0)` throws.
String _tag() {
  final random = Random.secure();
  return [for (var i = 0; i < 2; i++) random.nextInt(_draw).toRadixString(36)]
      .join();
}

/// The bound of each draw naming a backup's part file: 2^30, below the
/// 2^32 `Random.nextInt` takes on every platform.
const _draw = 1073741824;
