import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:flutter/material.dart';

import '../model/mail_access.dart';
import '../model/words.dart';
import 'bill_sheet.dart';
import 'captures_looks.dart';
import 'lock_sheet.dart';
import 'quiet_row.dart';
import 'reading_sheet.dart';
import 'statements_sheet.dart';

/// Says what is read of the person's mail and where it goes, before
/// Google's own screens ask for leave.
Future<void> showMailAccess(BuildContext context, MailAccess mail) =>
    showSheet<void>(context, capHeight: true, (_) => MailSheet(mail: mail));

/// It stays open while Google asks and the first mails are read, so what
/// went wrong is said where the person can try again.
class MailSheet extends StatelessWidget {
  const MailSheet({super.key, required this.mail});

  final MailAccess mail;

  Future<void> _connect(BuildContext context) async {
    await mail.connect();
    if (context.mounted && mail.on && mail.problem == null) {
      Navigator.of(context).pop();
    }
  }

  void _disconnect(BuildContext context) {
    Navigator.of(context).pop();
    mail.disconnect().ignore();
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: changesOf(mail.addListener, mail.removeListener),
    builder: (context, _) {
      final going = mail.on && mail.problem == null;
      return ReadingSheet(
        title: CaptureWords.mail,
        facts: [
          (
            Glyph.card,
            mail.tradesOn
                ? CaptureWords.mailReadsTrades
                : CaptureWords.mailReads,
          ),
          const (Glyph.eyeOff, CaptureWords.mailRest),
          const (Glyph.shield, CaptureWords.accessHere),
        ],
        note: mail.busy ? null : mail.problem,
        action: mail.busy
            ? CaptureWords.mailBusy
            : going
            ? CaptureWords.disconnect
            : mail.on
            ? CaptureWords.connectAgain
            : CaptureWords.connect,
        onAction: mail.busy
            ? null
            : going
            ? () => _disconnect(context)
            : () => _connect(context).ignore(),
        more: [
          if (mail.on && !mail.busy)
            QuietRow(
              label: CaptureWords.bill,
              value: lockWords(mail.bill),
              onTap: () => showBillAccess(context, mail),
            ),
          if (mail.on && !mail.busy)
            QuietRow(
              label: CaptureWords.statements,
              value: mail.tradesOn
                  ? lockWords(mail.trades)
                  : CaptureWords.accessOff,
              onTap: () => showStatementsAccess(context, mail),
            ),
          if (mail.on && !going && !mail.busy)
            QuietRow(
              label: CaptureWords.disconnect,
              value: '',
              onTap: () => _disconnect(context),
            ),
        ],
        question: going || mail.busy
            ? null
            : (
                ask: CaptureWords.unverified,
                answer: CaptureWords.unverifiedHow,
              ),
      );
    },
  );
}
