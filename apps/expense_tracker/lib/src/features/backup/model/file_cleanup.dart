import 'dart:io';

import '../../../core/time/app_clock.dart';
import '../../../core/diagnostics/error_log.dart';
import '../../../core/diagnostics/error_steps.dart';
import '../../../core/platform/app_files.dart';

/// Deletes plain copies an earlier run may have left behind when it was
/// stopped part way: files waiting in `exports` to be handed over (a
/// backup with photos, a CSV), a backup half written in `backups` or a
/// copy half kept in `before-restore` ([AppFiles.writtenWhole]), and,
/// in [cache], the camera's photo before
/// it was sealed, the photo made smaller, and the copies of a chosen backup
/// or files (`PhotosHandler.kt`, `FilesHandler.kt`). Runs at start, before
/// anything is written there again.
///
/// A photo the camera took while the phone closed the app is kept for a
/// day for 記一筆 to take back (`receipt-leftover.jpg`), and the camera's
/// own file while it may still be on its way there.
Future<void> clearLeftovers(
  Directory files, {
  Directory? cache,
  DateTime? now,
}) async {
  final at = now ?? AppClock.now();
  bool older(FileSystemEntity entity, Duration than) {
    try {
      return at.difference(entity.statSync().modified) > than;
    } on FileSystemException catch (error, stack) {
      // A file that cannot be read is treated as old enough.
      ErrorLog.instance.record(ErrorSteps.cleanup, error, stack);
      return true;
    }
  }

  final camera = cache == null
      ? null
      : Directory('${cache.path}/${AppFiles.camera}');
  // A backup, or a copy kept before a restore or an upgrade, still being
  // written when the app was stopped.
  final written = [
    for (final name in AppFiles.writtenWhole) Directory('${files.path}/$name'),
  ];
  // Android's own backup takes all of cloud/: anything there but the one
  // copy, such as a file from before copies were written elsewhere first,
  // would go up with it.
  final cloud = Directory('${files.path}/${AppFiles.cloud}');
  final leftovers = <FileSystemEntity>[
    Directory('${files.path}/${AppFiles.exports}'),
    if (cloud.existsSync())
      for (final entity in cloud.listSync())
        if (entity.uri.pathSegments.where((s) => s.isNotEmpty).last !=
            AppFiles.cloudCopy)
          entity,
    for (final folder in written)
      if (folder.existsSync())
        for (final entity in folder.listSync())
          if (entity.path.endsWith('.part')) entity,
    if (camera != null && camera.existsSync())
      for (final photo in camera.listSync())
        if (older(photo, const Duration(minutes: 5))) photo,
    if (cache != null) ...[
      File('${cache.path}/${AppFiles.receiptReady}'),
      File('${cache.path}/${AppFiles.restoreCopy}'),
      Directory('${cache.path}/${AppFiles.chosen}'),
      // A newer version handed to the installer: installed, or not wanted.
      Directory('${cache.path}/${AppFiles.updates}'),
      for (final kept in [File('${cache.path}/${AppFiles.receiptLeftover}')])
        if (older(kept, const Duration(days: 1))) kept,
    ],
  ];
  for (final leftover in leftovers) {
    try {
      if (await leftover.exists()) await leftover.delete(recursive: true);
    } on FileSystemException catch (error, stack) {
      // Tried again at the next start.
      ErrorLog.instance.record(ErrorSteps.cleanup, error, stack);
    }
  }
}

/// Deletes the sealed receipt photos in [files]' `receipts` folder that no
/// entry keeps any more, [kept] being those still linked (deleted entries'
/// included until they leave the trash): a photo replaced or taken away,
/// or one taken for an entry that was never saved.
Future<void> sweepReceipts(Directory files, Set<String> kept) async {
  final folder = Directory('${files.path}/${AppFiles.receipts}');
  if (!await folder.exists()) return;
  await for (final entity in folder.list()) {
    if (entity is! File) continue;
    final name = entity.uri.pathSegments.last;
    if (kept.contains(name)) continue;
    try {
      await entity.delete();
    } on FileSystemException catch (error, stack) {
      // Tried again at the next start.
      ErrorLog.instance.record(ErrorSteps.cleanup, error, stack);
    }
  }
}
