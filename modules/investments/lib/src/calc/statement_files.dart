import 'dart:typed_data';

import 'package:domain/data_exchange.dart' show TextRead, readFileText;
import 'package:domain/pdf.dart';

import '../model/past_trades.dart';
import 'statement.dart';

/// The trades of all [files] as one statement, those locked opened with
/// [password] and unpacked with [inflate]; or what kept the first that
/// could not be read from it. Takes a moment for many, so the app runs it
/// apart.
StatementRead readStatements(
  List<StatementFile> files, {
  required Inflate inflate,
  String? password,
}) {
  final all = <Statement>[];
  for (final (:name, :bytes) in files) {
    final Statement? found;
    try {
      found = _isPdf(bytes)
          ? readStatementPages(
              linesOf(
                PdfFile(bytes, inflate: inflate, password: password),
                every: true,
              ),
            )
          : switch (readFileText(bytes)) {
              TextRead(:final text) => readStatementCsv(text),
              _ => null,
            };
    } on WrongPassword {
      // Not a fault: the password is asked for, or said to be wrong.
      return const StatementLocked();
    } on FormatException {
      // Not a file this app reads, which the person is told by its name.
      return StatementUnreadable(name);
    }
    if (found == null) return StatementUnreadable(name);
    all.add(found);
  }
  return StatementFound(Statement.together(all));
}

/// Whether [bytes] begin as a PDF does, a mark or two before it aside.
bool _isPdf(Uint8List bytes) =>
    String.fromCharCodes(bytes.take(1024)).contains('%PDF-');
