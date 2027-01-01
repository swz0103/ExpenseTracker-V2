import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

import '../model/past_trades.dart';
import '../model/words.dart';
import 'investments_looks.dart';

/// Asks for what the locked [files] open with and reads them: what came of
/// it, or null when the sheet is closed. What was typed is used for the
/// reading and let go of.
Future<StatementRead?> askStatementPassword(
  BuildContext context,
  PastScope scope,
  List<StatementFile> files,
) => showSheet<StatementRead>(
  context,
  (_) => _PasswordSheet(scope: scope, files: files),
);

/// It stays open while the files are tried, so a wrong password is said
/// where it is typed again.
class _PasswordSheet extends StatefulWidget {
  const _PasswordSheet({required this.scope, required this.files});

  final PastScope scope;
  final List<StatementFile> files;

  @override
  State<_PasswordSheet> createState() => _PasswordSheetState();
}

class _PasswordSheetState extends State<_PasswordSheet> {
  final _typed = TextEditingController();
  var _busy = false;
  var _wrong = false;

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    final password = _typed.text.trim();
    if (password.isEmpty || _busy) return;
    setState(() {
      _busy = true;
      _wrong = false;
    });
    StatementRead read;
    try {
      read = await widget.scope.past.read(widget.files, password: password);
    } on Object catch (error, stack) {
      // Kept in the app's log through the book, never with the password.
      widget.scope.book.reads.record(PastWords.readingStep, error, stack);
      read = const StatementUnreadable('', UnreadableWhy.file);
    }
    if (!mounted) return;
    if (read is! StatementLocked) return Navigator.of(context).pop(read);
    setState(() {
      _busy = false;
      _wrong = true;
    });
  }

  Widget _fact(Glyph glyph, String text) => Padding(
    padding: const EdgeInsets.only(bottom: Space.s3),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GlyphIcon(glyph, size: 18, color: AppColors.accent),
        const SizedBox(width: Space.s3),
        Expanded(child: Text(text)),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _typed,
    builder: (context, _) => SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s5),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            header: true,
            child: const Text(
              PastWords.locked,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: TextSize.heading,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: Space.s4),
          _fact(Glyph.fileInvoice, PastWords.lockedFiles(widget.files.length)),
          _fact(Glyph.shield, PastWords.passwordOnce),
          PasswordField(
            controller: _typed,
            hint: PastWords.passwordHint,
            enabled: !_busy,
            onSubmitted: () => _open().ignore(),
          ),
          if (_wrong)
            Padding(
              padding: const EdgeInsets.only(top: Space.s2),
              child: Text(PastWords.wrongPassword, style: dangerText),
            ),
          const SizedBox(height: Space.s4),
          FilledButton(
            onPressed: _busy || _typed.text.trim().isEmpty
                ? null
                : () => _open().ignore(),
            style: solidButton(
              AppColors.accent,
              minimumSize: const Size.fromHeight(Controls.row),
            ),
            child: Text(_busy ? PastWords.reading : PastWords.open),
          ),
        ],
      ),
    ),
  );
}
