import 'package:design/dialogs.dart';
import 'package:design/feedback.dart';
import 'package:design/words/words.dart';
import 'package:flutter/material.dart';

import '../../../core/diagnostics/error_log.dart';
import '../../../core/messages/backup_messages.dart';
import '../../../core/messages/problem_messages.dart';
import '../model/backup_manager.dart';

/// Keeps a backup of this ledger, then opens the lock screen on choosing
/// the backup to restore, from a file or Google Drive.
Future<void> restoreFromBackup(
  BuildContext context,
  BackupManager backupManager,
) async {
  final ok = await confirm(
    context,
    BackupWords.restoreAsk,
    BackupWords.restoreChoose,
    body: BackupWords.restoreAskBody,
  );
  if (!ok) return;
  try {
    await backupManager.restoreAnother();
  } on Object catch (error, stack) {
    ErrorLog.instance.record(Words.restore, error, stack);
    if (context.mounted) {
      showNote(context, problemNote(BackupWords.restoreNotStarted, error));
    }
  }
}
