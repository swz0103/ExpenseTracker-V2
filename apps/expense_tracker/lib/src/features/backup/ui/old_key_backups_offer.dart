import '../../../core/platform/app_files.dart';

import 'package:flutter/material.dart';

import 'package:design/display/date.dart';
import 'package:design/feedback.dart';
import 'package:design/dialogs.dart';

import '../../../core/messages/key_messages.dart';
import '../model/old_key_backups.dart';

/// After a reset of the keys: finds the backups still sealed with
/// the old ones, lists how many and their dates on Drive and on the
/// phone, and takes them away only once the person confirms. Those in a
/// place without a new backup are said to stay.
Future<void> offerToRemoveOldKeyBackups(
  BuildContext context,
  OldKeyBackups old,
) async {
  final found = await old.find();
  if (!context.mounted) return;
  final kept = KeyWords.oldBackupsKept(
    drive: found.kept.contains(BackedUpTo.drive),
    phone: found.kept.contains(BackedUpTo.app),
    folder: found.kept.contains(BackedUpTo.folder),
  );
  if (found.isEmpty) {
    if (kept != null) showNote(context, kept);
    if (found.driveUnreached) showNote(context, KeyWords.oldBackupsUnreached);
    if (found.folderUnreached) {
      showNote(context, KeyWords.oldBackupsFolderUnreached);
    }
    return;
  }
  final sure = await confirm(
    context,
    KeyWords.oldBackupsTitle,
    KeyWords.oldBackupsGo,
    danger: true,
    body: KeyWords.oldBackupsWhy,
    facts: KeyWords.oldBackupsFound(
      drive: _days([for (final f in found.drive) f.taken]),
      phone: _days([for (final (_, at) in found.local) at]),
      folder: _days([
        for (final f in found.folder)
          AppFiles.backupTimeIn(f.name) ?? f.modified,
      ]),
      databases: _days([for (final (_, at) in found.databases) at]),
    ),
    note: KeyWords.oldBackupsRest(
      driveUnreached: found.driveUnreached,
      folderUnreached: found.folderUnreached,
      kept: kept,
    ),
  );
  if (!sure) return;
  final gone = await old.remove(found);
  if (context.mounted) showNote(context, KeyWords.oldBackupsGone(gone));
}

/// The day of each of [times], the newest first.
List<String> _days(List<DateTime> times) => [
  for (final at in times..sort((a, b) => b.compareTo(a)))
    formatYMd(at.toLocal()),
];
