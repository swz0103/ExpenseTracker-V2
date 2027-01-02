import 'dart:io';

import 'package:flutter/services.dart';

import '../../core/platform/errands.dart';
import '../../features/backup/model/phone_backup.dart';
import 'platform_channel.dart';
import '../../core/formatting/json_fields.dart';

/// A folder chosen once with Android's folder chooser
/// (`FolderHandler.kt`).
final class AndroidFolder implements FolderPort {
  const AndroidFolder();

  @override
  Future<({String uri, String name})?> pick() async {
    final Map<String, Object?>? picked;
    try {
      // The folder chooser is a trip out of the app.
      picked = await Errands.run(
        () => platformChannel.invokeMapMethod<String, Object?>('pickFolder'),
      );
    } on PlatformException catch (error) {
      if (error.code == 'rejected') throw const FolderRejected();
      rethrow;
    }
    if (picked == null) return null;
    final folder = JsonFields.from(picked);
    return (uri: folder.need<String>('uri'), name: folder.text('name') ?? '');
  }

  @override
  Future<bool> allowed(String uri) async =>
      await platformChannel.invokeMethod<bool>('folderAllowed', {'uri': uri}) ??
      false;

  @override
  Future<void> forget(String uri) =>
      platformChannel.invokeMethod<void>('forgetFolder', {'uri': uri});

  @override
  Future<FolderListing> list(String uri) async {
    final answer = JsonFields.from(
      await platformChannel.invokeMapMethod<String, Object?>('listFolder', {
            'uri': uri,
          }) ??
          const {},
    );
    final files = answer.need<List<Object?>>('files');
    return (
      files: [
        for (final file in files.cast<Map<Object?, Object?>>().map(
          JsonFields.from,
        ))
          (
            id: file.need<String>('id'),
            name: file.text('name') ?? '',
            modified: DateTime.fromMillisecondsSinceEpoch(
              file.whole('modified') ?? 0,
            ),
          ),
      ],
      whole: answer.flag('whole') ?? false,
    );
  }

  @override
  Future<String?> write(String uri, File file, String name) =>
      platformChannel.invokeMethod<String>('writeToFolder', {
        'uri': uri,
        'path': file.path,
        'name': name,
      });

  @override
  Future<List<int>> head(String uri, String id, int bytes) async =>
      await platformChannel.invokeMethod<Uint8List>('readFolderHead', {
        'uri': uri,
        'id': id,
        'bytes': bytes,
      }) ??
      const [];

  @override
  Future<bool> whole(String uri, String id) async =>
      await platformChannel.invokeMethod<bool>('folderBackupWhole', {
        'uri': uri,
        'id': id,
      }) ??
      false;

  @override
  Future<void> delete(String uri, String id) => platformChannel
      .invokeMethod<void>('deleteInFolder', {'uri': uri, 'id': id});
}
