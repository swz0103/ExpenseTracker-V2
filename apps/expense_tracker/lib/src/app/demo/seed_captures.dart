import 'dart:convert';

import 'package:ledger_captures/ledger_captures.dart';
import 'package:ledger_import_export/ledger_import_export.dart'
    show invoiceNote;

import '../../core/ledger/ledger.dart';
import '../../core/messages/demo_messages.dart';
import '../ledger_captures.dart';

/// Puts into the demo book what a bank's notices told of its card
/// ([DemoNoticeWords]), as the phone would have: what waits in 通知匣, and
/// the last one left out; and the e-invoices of the month before
/// ([DemoInvoiceMailWords]), which nothing said the payer of yet.
void hearDemoNotices(Ledger ledger) {
  ledger.accountCommands.updateAccount(
    ledger.account('card').copyWith(lastFour: '1234'),
  );
  final notices = [
    for (final (i, said) in DemoNoticeWords.bought.indexed)
      Notice(
        id: 'demo-notice-$i',
        from: NoticeReader.cathay.app,
        at: DateTime.utc(2026, 10, 2, 22, 10),
        text: DemoNoticeWords.notice(said),
      ),
  ];
  // Exception to undo rule: the demo book as it opens, told nowhere.
  ledger.captureCommands
    ..hear(notices.map(captureFrom))
    ..hear(
      MailReader.invoiceMail
          .read(
            Mail(
              id: 'demo-mail',
              from: '',
              at: DateTime.utc(2026, 10, 2, 10),
              subject: '',
              verified: true,
              file: utf8.encode(DemoInvoiceMailWords.file()),
            ),
            (
              noteOf: invoiceNote,
              // No file that is packed or locked is among them.
              inflate: (packed) => packed,
              password: null,
              readTrades: (_) => null,
            ),
          )!
          .newIn(LedgerCaptures(ledger)),
    )
    ..ignore([notices.last.id]);
}
