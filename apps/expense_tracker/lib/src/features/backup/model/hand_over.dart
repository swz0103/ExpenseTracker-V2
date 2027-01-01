import 'dart:convert';
import 'dart:io';

import '../../../core/platform/app_files.dart';

/// Where a file to hand over is written until the person has it, in the
/// app's folder [directory]; emptied at each start (leftovers.dart).
Directory exportsIn(Directory directory) =>
    Directory('${directory.path}/${AppFiles.exports}');

/// Hands the file at [path] over on a computer: copied into the
/// Downloads folder as [name]. False when there is no home folder.
Future<bool> toDownloads(String path, String name) async {
  final home =
      Platform.environment['USERPROFILE'] ?? Platform.environment['HOME'];
  if (home == null) return false;
  final downloads = Directory('$home/Downloads');
  await downloads.create(recursive: true);
  await File(path).copy('${downloads.path}/$name');
  return true;
}

/// Hands [bytes] to the person as the file [name] through [export] (the
/// phone's save dialog), written into [folder] only until then. False
/// when they cancel.
Future<bool> handOver(
  Directory folder,
  String name,
  List<int> bytes,
  Future<bool> Function(String path, String name) export,
) async {
  await folder.create(recursive: true);
  final file = File('${folder.path}/$name');
  await file.writeAsBytes(bytes, flush: true);
  try {
    return await export(file.path, name);
  } finally {
    if (file.existsSync()) await file.delete();
  }
}

/// Hands text over as a file named as asked, through [export], written
/// into the exports of the app's folder [directory] only until then: as
/// the backup manager does, and as the lock screen does with no ledger
/// open.
Future<bool> Function(String name, String text) textHandOver(
  Directory directory,
  Future<bool> Function(String path, String name) export,
) =>
    (name, text) =>
        handOver(exportsIn(directory), name, utf8.encode(text), export);

/// The sealed receipt photos kept in the ledger's [directory], by name,
/// for a backup to carry.
Map<String, File> receiptsIn(Directory directory) {
  final folder = Directory('${directory.path}/${AppFiles.receipts}');
  if (!folder.existsSync()) return const {};
  return {
    for (final entity in folder.listSync())
      if (entity is File) entity.uri.pathSegments.last: entity,
  };
}
