import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:flutter/material.dart';

import '../model/mail_access.dart';
import '../model/words.dart';
import 'lock_sheet.dart';

/// Turns on the reading of a broker's statements with what they open with,
/// or off.
Future<void> showStatementsAccess(BuildContext context, MailAccess mail) =>
    showSheet<void>(
      context,
      capHeight: true,
      (_) => StatementsSheet(mail: mail),
    );

/// The statements' own [LockSheet]. The bills' password, where there is
/// one, is offered: most are the same, but only the person knows.
class StatementsSheet extends StatelessWidget {
  const StatementsSheet({super.key, required this.mail});

  final MailAccess mail;

  @override
  Widget build(BuildContext context) => LockSheet(
    mail: mail,
    title: CaptureWords.statements,
    facts: const [
      (Glyph.investment, CaptureWords.statementsWhich),
      (Glyph.inbox, CaptureWords.statementsAsk),
      (Glyph.shield, CaptureWords.billHere),
    ],
    hint: CaptureWords.statementsHint,
    read: CaptureWords.statementsRead,
    forget: CaptureWords.statementsForget,
    lockOf: (mail) => mail.trades,
    open: (mail, password) => mail.openTrades(password),
    // What went wrong is told where the mails are turned on.
    found: (mail) => mail.problem == null
        ? CaptureWords.tradesFound(mail.tradesFound)
        : null,
    same: (mail) => mail.bill == MailLock.open
        ? (CaptureWords.samePassword, mail.openTradesAsBills)
        : null,
    asked: (mail) => mail.tradesOn,
  );
}
