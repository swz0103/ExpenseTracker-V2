import 'package:ledger_entries/model.dart';
import 'package:ledger_entries/model/capture.dart';

import 'trades_book.dart';

/// A card a purchase can be booked on, or another account that can have
/// paid an e-invoice: its [name], and the last four digits a card is known
/// by, more than one when a phone pays with it under a number of its own;
/// none when none were typed.
final class CaptureCard {
  const CaptureCard({
    required this.id,
    required this.name,
    this.fours = const [],
  });

  final String id;
  final String name;
  final List<String> fours;

  /// Whether what names a card by [digits] can be this one: any can be
  /// when either says none.
  bool mayEndIn(String? digits) =>
      digits == null || fours.isEmpty || fours.contains(digits);

  /// The id picked for none of the cards.
  static const none = '';
}

/// The last fours [cards] are named by, to tell whether two messages name
/// one of them.
CardDigits digitsOf(List<CaptureCard> cards) =>
    CardDigits([for (final c in cards) c.fours]);

/// What 通知匣 reads of the book and changes in it. The app answers it
/// from its ledger (`app/ledger_captures.dart`), whose rules may refuse a
/// change: the pages make it through `CapturesLooks.refusalShown`.
abstract interface class CapturesBook {
  /// The purchases to be booked or left out, the latest spent first.
  List<Capture> get waiting;

  /// Those booked or left out, the latest spent first.
  List<Capture> get done;

  /// The cards in use, in the order of 帳戶.
  List<CaptureCard> get cards;

  /// The accounts that can have paid an e-invoice, in the order of 帳戶.
  List<CaptureCard> get payers;

  /// The one of [payers] most of the last e-invoices booked from here went
  /// on; null before any was.
  String? get lastPayer;

  /// What is read of the book for the trades in shares that wait.
  TradesBook get trades;

  /// The book's day today, as a UTC midnight.
  DateTime get today;

  /// The spending on [day], such as may have been written by hand.
  List<Entry> spentOn(DateTime day);

  /// The entry [capture] is booked as; null when the book has none.
  Entry? entryOf(Capture capture);

  /// The entry last booked from a purchase whose message named the shop
  /// [told]: what the person made of that name. Null for a new one.
  Entry? lastBookedAt(String told);

  /// The category spending at [shop] goes under: the one last used
  /// there, or a guess from its name and [kind], what the bank says the
  /// money went on or the invoice what was bought; from that alone where
  /// no shop is named.
  String categoryFor(String shop, {String kind = ''});

  /// Whether money was spent at [shop] before, under a category still in
  /// use; false where no shop is named.
  bool knows(String shop);

  /// Whether something repeating, still running, takes [amount] from the
  /// card [card]: it may be booked by that as well.
  bool repeats(int amount, String card);

  /// Books [entries], each of a capture (`Capture.entryId`), all or none;
  /// what takes them out again.
  // Exception to undo rule: a declaration; the pages tell it with 復原.
  void Function() book(List<Entry> entries);

  /// Leaves the captures [ids] out; what has them wait again, or null
  /// when none waited.
  // Exception to undo rule: a declaration; the pages tell it with 復原.
  void Function()? ignore(Iterable<String> ids);

  /// Whether the capture [id], done with, can wait again: not while its
  /// entry is in the book, or in 最近刪除, from where it is put back.
  bool canPutBack(String id);

  /// Has the capture [id], done with, wait again; what sets it back, or
  /// null when it cannot ([canPutBack]).
  // Exception to undo rule: a declaration; the pages tell it with 復原.
  void Function()? putBack(String id);

  /// Notes that [card] ends in [digits] too; what takes it back, or null
  /// when it already did.
  // Exception to undo rule: a declaration; the pages tell it with 復原.
  void Function()? endsIn(String card, String digits);
}
