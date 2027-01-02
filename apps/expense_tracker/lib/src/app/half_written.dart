import 'dart:io';

import 'package:vault/backup_security.dart' show LedgerInbox;

import '../core/diagnostics/error_log.dart';
import '../core/diagnostics/error_steps.dart';
import '../core/platform/app_files.dart';
import '../core/platform/replaced_files.dart';
import '../features/backup/model/outbox.dart';
import '../features/investments/model/price_months.dart';

/// Deletes the copies a stop part way through a write beside
/// ([replaceFile]) left in the ledger's [directory]: of the chart's
/// months, the widget's figures and this install's name, of the outbox's
/// files (the app's and the background job's) and of the inbox (the
/// vault's). Run at start,
/// beside the opening, so only copies older than [LedgerInbox.writing]
/// before [now] go: a background job, a notification's writer or this
/// run's own write may be under way. The preferences and the background
/// jobs' plan clear their own, before they are read (`clearHalfWritten`).
/// What will not go is noted, and tried again at the next start.
Future<void> clearHalfWritten(Directory directory, {DateTime? now}) async {
  void failed(Object error, StackTrace stack) =>
      ErrorLog.instance.record(ErrorSteps.cleanup, error, stack);
  const writing = LedgerInbox.writing;
  await clearReplaceLeftovers(
    directory,
    const {PriceMonths.name, AppFiles.widget, AppFiles.deviceId}.contains,
    olderThan: writing,
    now: now,
    failed: failed,
  );
  await clearReplaceLeftovers(
    Outbox.folderOf(directory),
    Outbox.replaced.contains,
    olderThan: writing,
    now: now,
    failed: failed,
  );
  await LedgerInbox.clearHalfWritten(directory, now: now, failed: failed);
}
