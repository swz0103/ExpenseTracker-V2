import 'package:core/foundation_values.dart' show YearMonth;
import 'package:ledger_import_export/ledger_import_export.dart'
    show invoiceNote;
import 'package:ledger_lottery/ledger_lottery.dart';

import '../../core/ledger/ledger.dart';
import '../../core/messages/demo_messages.dart';
import 'seed.dart';
import 'seed_captures.dart';

/// The demo book with invoices in it ([demoInvoices]) and what a bank's
/// notices told of its card ([hearDemoNotices]), as the web preview opens
/// it.
Ledger previewLedger() {
  final ledger = demoLedger()..entryCommands.addAll(demoInvoices());
  hearDemoNotices(ledger);
  return ledger;
}

/// Invoices for the demo book as a scan writes them, dated about the draw
/// of September 2026: of July's and August's, one wins 五獎 and one 六獎
/// with [demoNumbers]; those of September and October wait for November.
List<Entry> demoInvoices() => [
  for (final (i, (month, day, amount, category, number)) in const [
    (7, 6, 320, starterFood, 'BK10482276'),
    (7, 21, 1290, starterShopping, 'CD77531397'),
    (8, 3, 145, starterFood, 'CE30917742'),
    (8, 9, 268, starterFood, 'CF20485835'),
    (8, 23, 850, starterTravel, 'CG55120964'),
    (9, 12, 415, starterFood, 'DA41730058'),
    (9, 27, 990, starterShopping, 'DB66029413'),
    (10, 3, 180, starterFood, 'DC18374420'),
  ].indexed)
    Entry(
      id: 'demo-invoice-$i',
      date: DateTime.utc(2026, month, day),
      type: EntryType.expense,
      amount: amount,
      account: 'bank',
      category: category,
      note: invoiceNote([DemoInvoiceWords.bought[i].$1], number),
      merchant: DemoInvoiceWords.bought[i].$2,
      mark: EntryMark.invoice,
    ),
];

/// The numbers drawn for July and August 2026 and the two months before,
/// as the ministry published them.
Map<DrawPeriod, WinningNumbers> demoNumbers() => {
  DrawPeriod(YearMonth(2026, 7)): WinningNumbers(
    special: '89996565',
    grand: '91098182',
    first: const ['54348835', '44991397', '06595111'],
  ),
  DrawPeriod(YearMonth(2026, 5)): WinningNumbers(
    special: '38548029',
    grand: '10138845',
    first: const ['24121106', '28589937', '83663333'],
  ),
};
