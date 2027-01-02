import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:flutter/material.dart';

import '../model/mail_access.dart';
import '../model/words.dart';
import 'lock_sheet.dart';

/// Asks for what the bills of the person's card open with, or lets go of
/// it.
Future<void> showBillAccess(BuildContext context, MailAccess mail) =>
    showSheet<void>(context, capHeight: true, (_) => BillSheet(mail: mail));

/// The bills' own [LockSheet].
class BillSheet extends StatelessWidget {
  const BillSheet({super.key, required this.mail});

  final MailAccess mail;

  @override
  Widget build(BuildContext context) => LockSheet(
    mail: mail,
    title: CaptureWords.bill,
    facts: const [
      (Glyph.card, CaptureWords.billNew),
      (Glyph.shield, CaptureWords.billHere),
    ],
    hint: CaptureWords.billHint,
    read: CaptureWords.billRead,
    forget: CaptureWords.billForget,
    lockOf: (mail) => mail.bill,
    open: (mail, password) => mail.openBills(password),
    // What of it is new, and what was passed over.
    found: (mail) => switch (mail.billFound) {
      (:final fresh, :final known) => CaptureWords.billFound(fresh, known),
      null => null,
    },
  );
}
