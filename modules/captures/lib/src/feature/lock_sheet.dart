import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:flutter/material.dart';

import '../model/mail_access.dart';
import '../model/words.dart';
import 'captures_looks.dart';
import 'quiet_row.dart';
import 'reading_sheet.dart';

/// Whether the files of a kind of mail open, as the line that leads to
/// their password tells it.
String lockWords(MailLock lock) => switch (lock) {
  MailLock.shut => CaptureWords.billShut,
  MailLock.wrong => CaptureWords.billWrong,
  MailLock.open => CaptureWords.billOpen,
};

/// Asks for what the files of one kind of mail open with, or lets go of it.
/// It stays open while the last of them is tried, so a wrong password is
/// said where it is typed again.
class LockSheet extends StatefulWidget {
  const LockSheet({
    super.key,
    required this.mail,
    required this.title,
    required this.facts,
    required this.hint,
    required this.read,
    required this.forget,
    required this.lockOf,
    required this.open,
    required this.found,
    this.same,
    this.asked,
  });

  final MailAccess mail;
  final String title;

  /// What is read and what becomes of it.
  final List<(Glyph, String)> facts;

  /// What the password is, in the empty field.
  final String hint;

  /// The button, while there is no password and while there is one.
  final String read;
  final String forget;

  /// Whether the files open.
  final MailLock Function(MailAccess mail) lockOf;

  /// Opens them with a password from now on; null lets go of it.
  final Future<void> Function(MailAccess mail, String? password) open;

  /// What is said of what was read once they do; null for nothing.
  final String? Function(MailAccess mail) found;

  /// What opens them with a password given for something else, and what it
  /// is called; null while there is none.
  final (String, Future<void> Function())? Function(MailAccess mail)? same;

  /// Whether they are to be read though they do not open, which can then
  /// be let go of as well; null where that is the same.
  final bool Function(MailAccess mail)? asked;

  @override
  State<LockSheet> createState() => _LockSheetState();
}

class _LockSheetState extends State<LockSheet> {
  final _typed = TextEditingController();

  MailAccess get _mail => widget.mail;

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    if (_typed.text.trim().isEmpty) return;
    await _tell(() => widget.open(_mail, _typed.text));
  }

  Future<void> _tell(Future<void> Function() opening) async {
    await opening();
    if (!mounted || widget.lockOf(_mail) != MailLock.open) return;
    if (widget.found(_mail) case final found?) showNote(context, found);
    Navigator.of(context).pop();
  }

  void _forget() {
    Navigator.of(context).pop();
    widget.open(_mail, null).ignore();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      changesOf(_mail.addListener, _mail.removeListener),
      _typed,
    ]),
    builder: (context, _) {
      final busy = _mail.busy;
      final lock = widget.lockOf(_mail);
      final open = lock == MailLock.open && !busy;
      return ReadingSheet(
        title: widget.title,
        facts: widget.facts,
        field: open
            ? null
            : PasswordField(
                controller: _typed,
                hint: widget.hint,
                enabled: !busy,
                onSubmitted: () => _open().ignore(),
              ),
        note: lock == MailLock.wrong && !busy ? CaptureWords.billWrong : null,
        action: busy
            ? CaptureWords.mailBusy
            : open
            ? widget.forget
            : widget.read,
        onAction: busy
            ? null
            : open
            ? _forget
            : _typed.text.trim().isEmpty
            ? null
            : () => _open().ignore(),
        more: [
          if (!open && !busy) ...[
            if (widget.same?.call(_mail) case (final name, final opens))
              QuietRow(
                label: name,
                value: '',
                onTap: () => _tell(opens).ignore(),
              ),
            if (widget.asked?.call(_mail) ?? false)
              QuietRow(label: widget.forget, value: '', onTap: _forget),
          ],
        ],
      );
    },
  );
}
