import 'dart:convert';
import 'dart:io';

import 'package:expense_tracker/src/features/backup/model/phone_backup.dart';

/// A folder kept in memory.
final class FakeFolder implements FolderPort {
  /// Each file's content as text; [bytes] holds what was written.
  final files = <String, String>{};

  /// Each written file's bytes; one put into [files] by hand reads as its
  /// text.
  final bytes = <String, List<int>>{};

  /// When each file was last written, as the folder says; 2026-01-01 for
  /// one not given.
  final modifiedAt = <String, DateTime>{};
  var allowedNow = true;
  var picks = true;
  var rejects = false;

  /// Each file written is kept with its last byte changed, as a copy the
  /// folder's storage spoiled.
  var garbles = false;

  @override
  Future<({String uri, String name})?> pick() async {
    if (rejects) throw const FolderRejected();
    return picks ? (uri: 'content://tree/backups', name: '備份') : null;
  }

  @override
  Future<bool> allowed(String uri) async => allowedNow;

  @override
  Future<void> forget(String uri) async => allowedNow = false;

  @override
  Future<FolderListing> list(String uri) async {
    if (unlisted) throw StateError('the folder does not answer');
    return (
      files: [
        for (final name in files.keys)
          if (!leftOut.contains(name))
            (
              id: name,
              name: name,
              modified: modifiedAt[name] ?? DateTime(2026),
            ),
      ],
      whole: leftOut.isEmpty,
    );
  }

  /// [list] throws, as a folder whose provider does not answer.
  var unlisted = false;

  /// Files [list] leaves out, saying that is not all of them.
  final leftOut = <String>{};

  /// Files of which only the start is there, as a write the system cut
  /// short leaves them: the header reads, [whole] says no.
  final halves = <String>{};

  @override
  Future<bool> whole(String uri, String id) async => !halves.contains(id);

  /// Every file written from now on is one of [halves].
  var halved = false;

  /// Files [delete] cannot take away.
  final stuck = <String>{};

  /// A file written under a name already there is kept beside it, named
  /// apart as Android's folders do (`name (1).etbk`); otherwise it is
  /// written over.
  var keepsBoth = false;

  /// Whether [write] tells the new file's id; Android's folder does not.
  var tellsId = true;

  @override
  Future<String?> write(String uri, File file, String name) async {
    var id = name;
    final dot = name.lastIndexOf('.');
    for (var n = 1; keepsBoth && files.containsKey(id); n++) {
      id = '${name.substring(0, dot)} ($n)${name.substring(dot)}';
    }
    bytes[id] = file.readAsBytesSync();
    if (garbles) bytes[id]!.last ^= 1;
    files[id] = utf8.decode(bytes[id]!, allowMalformed: true);
    if (halved) halves.add(id);
    return tellsId ? id : null;
  }

  @override
  Future<void> delete(String uri, String id) async {
    if (stuck.contains(id)) throw StateError('cannot be deleted');
    halves.remove(id);
    files.remove(id);
    bytes.remove(id);
  }

  /// How many bytes [head] handed back, and how often it was asked: what
  /// would cross from Android's folder.
  var headBytes = 0;
  var heads = 0;

  @override
  Future<List<int>> head(String uri, String id, int count) async {
    final whole = bytes[id] ?? utf8.encode(files[id] ?? '');
    final read = whole.length > count ? whole.sublist(0, count) : whole;
    headBytes += read.length;
    heads++;
    return read;
  }
}
