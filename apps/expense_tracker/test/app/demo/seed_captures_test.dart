import 'package:expense_tracker/src/app/demo/seed_lottery.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_captures/ledger_captures.dart';

import 'package:expense_tracker/src/app/ledger_captures.dart';

/// The demo's 通知匣 has one of each kind to look at.
void main() {
  test('known, on a card not known, had already, not read, and left out', () {
    final book = LedgerCaptures(previewLedger());
    final all = draftsOf(book);
    final drafts = [
      for (final d in all)
        if (d.capture.invoice == null) d,
    ];
    expect(drafts, hasLength(5));
    expect([for (final d in drafts) d.capture.amount], [75, 268, 1290, 135, 0]);
    expect([for (final d in drafts) d.ready], [true, true, true, false, false]);
    expect(
      [for (final d in drafts) d.like],
      [false, false, true, false, false],
    );
    expect(drafts.last.capture.text, contains(r'US$12.99'));
    expect(book.done, hasLength(1));
    // And the e-invoices of September, whoever pays them; more than a
    // group begins with.
    final invoices = all.where((d) => d.capture.invoice != null);
    expect(invoices, hasLength(9));
    expect(
      invoices.map((d) => (d.like, d.ready)),
      everyElement((false, false)),
    );
    expect({for (final d in invoices) d.capture.at.month}, {9});
  });
}
