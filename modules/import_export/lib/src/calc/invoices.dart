import 'package:design/display/amount.dart';
import 'package:design/words/words.dart';
import 'package:domain/data_exchange.dart' show ShopMatch;
import 'package:ledger_accounts/model/category.dart'
    show Category, standingName, starterCategories;
import 'package:ledger_entries/model.dart';

import '../model/words.dart';
import 'month_entries.dart';

export 'month_entries.dart';

/// What the book knows of e-invoices and merchants, for an entry typed,
/// scanned or imported alike: the category a merchant takes, and whether
/// an invoice is in the book already.

/// The category for spending at [merchant]: [usedBefore], the one the
/// book used last there, else one of [spending] (the book's spending
/// categories, read only then) its name hints at ([merchantHints]), else
/// 其他支出, or the one standing for it ([standingName]). A hint names a starter category: the one of [spending] by
/// that starter's name, else the first with its mark, so a starter
/// renamed still takes its hints.
String guessCategory(
  String? usedBefore,
  Iterable<Category> Function() spending,
  String merchant,
  String items,
) {
  if (usedBefore != null) return usedBefore;
  final known = spending();
  final text = '$merchant $items'.toUpperCase();
  for (final (mark, words) in merchantHints) {
    if (!words.any((w) => text.contains(w.toUpperCase()))) continue;
    final named = _starterNames[mark];
    final hinted =
        known.where((c) => c.name == named).firstOrNull ??
        known.where((c) => c.icon == mark).firstOrNull;
    if (hinted != null) return hinted.name;
  }
  return standingName(known, feeCategory);
}

/// The starter categories' names, by their marks.
final _starterNames = {for (final c in starterCategories()) c.icon: c.name};

/// The note of an invoice entry, scanned or imported: its first item and
/// how many there were, then the invoice [number] after [Words.invoice],
/// whether it is made out [toBusiness], then [tail]. [invoiceNumberIn] and
/// [namesBusiness] read it back: the one place that writes and reads the
/// shape.
String invoiceNote(
  List<String> items,
  String number, {
  bool toBusiness = false,
  String tail = '',
}) {
  final what = items.isEmpty ? '' : items.first;
  final more = items.length > 1
      ? ' $invoiceAndMore ${countOf(items.length, CountUnit.items)}'
      : '';
  final buyer = toBusiness ? _toBusiness : '';
  return '$what$more ${Words.invoice} $number$buyer$tail'.trim();
}

/// The shape of an e-invoice's number: two capital letters, then eight
/// digits (`AB12345678`), as its QR code and the ministry's file carry
/// it. The one owner of the shape; a book migration keeps its
/// own frozen copy (book_migrations.dart's `_invoiceNote`).
const invoiceNumberShape = r'[A-Z]{2}\d{8}';

/// The invoice number [note] names, as [invoiceNote] writes it; null for
/// a note that names none (one edited since, or never an invoice's).
String? invoiceNumberIn(String note) =>
    _invoiceNumber.firstMatch(note)?.group(1);

/// Whether [note] says its invoice is made out to a business, as
/// [invoiceNote] writes it: such an invoice wins nothing in the lottery.
bool namesBusiness(String note) => note.contains(_toBusiness);

const _toBusiness = ' · ${InvoiceMessages.toBusiness}';

final _invoiceNumber = RegExp('(?:^|\\s)${Words.invoice} (\\S+)');

/// Whether the invoice [number] of [day] is in the book already, as an
/// import or a scan would find it.
bool invoiceRecorded(MonthEntries inMonth, DateTime day, String number) =>
    hasInvoice(inMonth, day, number);

/// Whether [note] names the invoice [number] itself: as a word of its
/// own, never as the start of a longer number (AB1 is not in AB12).
bool notesInvoice(String note, String number) =>
    number.isNotEmpty &&
    RegExp('(?<![A-Za-z0-9])${RegExp.escape(number)}(?![A-Za-z0-9])')
        .hasMatch(note);

/// Whether the invoice [number] of [day] was imported before: its number
/// is in a note ([notesInvoice]), or an invoice entry of that day, shop
/// and [amount] is there, as when its note was edited since.
bool hasInvoice(
  MonthEntries inMonth,
  DateTime? day,
  String number, {
  String shop = '',
  int? amount,
}) {
  if (day == null) return false;
  // Exception to as-of-today: a duplicate check looks at every entry written.
  return inMonth(day.year, day.month).any(
    (e) =>
        notesInvoice(e.note, number) ||
        (e.mark == EntryMark.invoice &&
            // An entry still noting its own number is another invoice.
            invoiceNumberIn(e.note) == null &&
            e.date == day &&
            ShopMatch.called.same(e.merchant, shop) &&
            e.amount == amount),
  );
}
