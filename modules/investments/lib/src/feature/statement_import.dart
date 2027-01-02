import 'package:design/design_system.dart';
import 'package:flutter/material.dart';

import '../calc/statement.dart';
import '../model/past_trades.dart';
import '../model/words.dart';
import 'investments_looks.dart';
import 'statement_page.dart';
import 'statement_password.dart';

/// Reads a broker's statements into 過往投資: the files chosen, the
/// password asked for when they are locked, and the trades found shown to
/// tick before any is kept. What cannot be read is told.
Future<void> importStatements(BuildContext context, PastScope scope) async {
  final past = scope.past;
  final List<StatementFile>? files;
  try {
    files = await past.chooseFiles();
  } on Object catch (error, stack) {
    // Kept in the app's log through the book, and told below.
    scope.book.reads.record(PastWords.readingStep, error, stack);
    if (context.mounted) showNote(context, PastWords.notOpened);
    return;
  }
  if (files == null || files.isEmpty || !context.mounted) return;
  final found = await _read(context, scope, files);
  if (found == null || !context.mounted) return;
  if (found.trades.isEmpty && found.unread == 0) {
    showNote(context, PastWords.nothingNew);
    return;
  }
  final names = await scope.names();
  if (!context.mounted) return;
  final done = await openFullScreen<StatementDone>(
    context,
    (_) => StatementPage(
      scope: scope,
      found: found,
      files: files!.length,
      names: names,
    ),
  );
  if (done == null || !context.mounted) return;
  scope.tell(context, done.words, done.undo);
}

/// The trades of [files], asking for the password of those locked; null
/// when it is not given, or a file is no statement, which is told.
Future<Statement?> _read(
  BuildContext context,
  PastScope scope,
  List<StatementFile> files,
) async {
  StatementRead? read;
  try {
    read = await scope.past.read(files);
  } on Object catch (error, stack) {
    // Kept in the app's log through the book, and told below.
    scope.book.reads.record(PastWords.readingStep, error, stack);
    if (context.mounted) showNote(context, PastWords.notOpened);
    return null;
  }
  if (read is StatementLocked) {
    if (!context.mounted) return null;
    read = await askStatementPassword(context, scope, files);
  }
  if (read case StatementUnreadable(:final name, :final why)
      when context.mounted) {
    showNote(context, PastWords.unreadable(name, why));
  }
  return read is StatementFound ? read.statement : null;
}
