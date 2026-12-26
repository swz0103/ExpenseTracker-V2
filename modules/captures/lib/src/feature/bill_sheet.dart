import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:flutter/material.dart';

import '../model/mail_access.dart';
import '../model/words.dart';
import 'captures_looks.dart';
import 'reading_sheet.dart';

/// Whether the bills open, as the line that leads here tells it.
String lockWords(BillLock bill) => switch (bill) {
  BillLock.shut => CaptureWords.billShut,
  BillLock.wrong => CaptureWords.billWrong,
  BillLock.open => CaptureWords.billOpen,
};

/// Asks for what the bills of the person's card open with, or lets go of
/// it.
Future<void> showBillAccess(BuildContext context, MailAccess mail) =>
    showSheet<void>(context, capHeight: true, (_) => BillSheet(mail: mail));

/// It stays open while the last bill is tried, so a wrong password is said
/// where it is typed again.
class BillSheet extends StatefulWidget {
  const BillSheet({super.key, required this.mail});

  final MailAccess mail;

  @override
  State<BillSheet> createState() => _BillSheetState();
}

class _BillSheetState extends State<BillSheet> {
  final _typed = TextEditingController();

  MailAccess get _mail => widget.mail;

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  Future<void> _open() async {
    if (_typed.text.trim().isEmpty) return;
    await _mail.openBills(_typed.text);
    if (!mounted || _mail.bill != BillLock.open) return;
    // What of it is new, and what was passed over (A56, G38).
    if (_mail.billFound case (:final fresh, :final known)) {
      showNote(context, CaptureWords.billFound(fresh, known));
    }
    Navigator.of(context).pop();
  }

  void _forget() {
    Navigator.of(context).pop();
    _mail.openBills(null).ignore();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      changesOf(_mail.addListener, _mail.removeListener),
      _typed,
    ]),
    builder: (context, _) {
      final MailAccess(:bill, :busy) = _mail;
      final open = bill == BillLock.open && !busy;
      return ReadingSheet(
        title: CaptureWords.bill,
        facts: const [
          (Glyph.card, CaptureWords.billNew),
          (Glyph.shield, CaptureWords.billHere),
        ],
        field: open
            ? null
            : PasswordField(
                controller: _typed,
                hint: CaptureWords.billHint,
                enabled: !busy,
                onSubmitted: () => _open().ignore(),
              ),
        note: bill == BillLock.wrong && !busy ? CaptureWords.billWrong : null,
        action: busy
            ? CaptureWords.mailBusy
            : open
            ? CaptureWords.billForget
            : CaptureWords.billRead,
        onAction: busy
            ? null
            : open
            ? _forget
            : _typed.text.trim().isEmpty
            ? null
            : () => _open().ignore(),
      );
    },
  );
}
