import 'package:core/time/utc_days.dart';
import 'package:domain/data_exchange.dart' show shopName;
import 'package:ledger_entries/model.dart';
import 'package:ledger_entries/model/capture.dart';

import '../model/captures_book.dart';

/// What a [capture] would be booked as: its [entry], on [card]; null for a
/// card the book does not know by its digits, and for an e-invoice before
/// the person says what pays them.
final class CaptureDraft {
  const CaptureDraft({
    required this.capture,
    required this.entry,
    this.card,
    this.like = false,
  });

  final Capture capture;
  final Entry entry;
  final CaptureCard? card;

  /// Whether the book seems to have it already: written by hand that day,
  /// or heard of some other way, of the same amount.
  final bool like;

  /// Whether it can be booked as it stands, by a tick.
  bool get ready => card != null && capture.text == null;
}

/// The purchases that wait in [book], the latest spent first, each as it
/// would be booked; the trades in shares are not among them (`tradesIn`).
/// Each is on the card its digits name, or, of an e-invoice, on [payer]
/// ([CapturesBook.lastPayer] unless given), under the shop's name and the
/// category the person last gave that shop.
List<CaptureDraft> draftsOf(CapturesBook book, {String? payer}) {
  final cards = book.cards;
  final paying = payer ?? book.lastPayer;
  final pays = book.payers.where((a) => a.id == paying).firstOrNull;
  final waiting = [
    for (final c in book.waiting)
      if (c.trade == null) c,
  ];
  final likely = _likely(book, waiting, cards);
  return [
    for (final capture in waiting)
      _draftOf(
        capture,
        book,
        cards,
        pays: pays,
        like: likely.contains(capture.id),
      ),
  ];
}

/// Which of [waiting] the book seems to have already, by id: an entry of
/// that day and amount, another of the bank's telling of it ([_toldTwice]),
/// or, for an e-invoice, one of the bank's that waits as well. Each stands
/// for one purchase, not for every one like it: the bank's take theirs
/// first, and what is left is for the invoices.
Set<String> _likely(
  CapturesBook book,
  List<Capture> waiting,
  List<CaptureCard> cards,
) {
  final booked = {for (final c in book.done) c.entryId: c};
  final left = <DateTime, List<Entry>>{};
  final read = waiting.where((c) => c.text == null);
  final banks = [...read.where((c) => c.invoice == null)];
  final twice = _toldTwice(banks, cards);
  final told = [...banks.where((c) => !twice.contains(c.id))];
  bool take(Capture capture) {
    final day = dayOf(capture.at);
    final entries = left[day] ??= [...book.spentOn(day)];
    final at = entries.indexWhere(
      (e) =>
          e.amount == capture.amount &&
          mayBeOn(e.account, capture, cards) &&
          !_toldAlike(e, booked[e.id], capture),
    );
    if (at >= 0) entries.removeAt(at);
    return at >= 0;
  }

  bool takeTold(Capture invoice) {
    final at = told.indexWhere(
      (c) => c.amount == invoice.amount && dayOf(c.at) == dayOf(invoice.at),
    );
    if (at >= 0) told.removeAt(at);
    return at >= 0;
  }

  return {
    ...twice,
    for (final c in [...told])
      if (take(c)) c.id,
    for (final c in read)
      if (c.invoice != null && (take(c) || takeTold(c))) c.id,
  };
}

/// Those of [told] another of them seems to tell of as well, by id: of
/// that day and amount, on what may be the same of [cards], through
/// another reader. They wait apart when their minutes are too far apart to
/// be told for one (`Capture.sameAs`), or the card was not known by both
/// their digits yet. Of the two, the one on a card known stays as it is.
Set<String> _toldTwice(List<Capture> told, List<CaptureCard> cards) {
  final digits = digitsOf(cards);
  bool known(Capture c) => cards.any((card) => card.fours.contains(c.lastFour));
  final once = <Capture>[];
  final twice = <String>{};
  for (final c in [...told.where(known), ...told.where((c) => !known(c))]) {
    final at = once.indexWhere(
      (o) =>
          o.amount == c.amount &&
          dayOf(o.at) == dayOf(c.at) &&
          digits.mayBeOne(o.lastFour, c.lastFour) &&
          !o.sharesReader(c),
    );
    if (at < 0) {
      once.add(c);
    } else {
      once.removeAt(at);
      twice.add(c.id);
    }
  }
  return twice;
}

/// Whether [entry] was booked from one [heard] of the way [capture] was:
/// two of those are two purchases.
bool _toldAlike(Entry entry, Capture? heard, Capture capture) =>
    entry.id.startsWith(Capture.entryPrefix) &&
    (heard == null ||
        heard.sources.any((s) => capture.sources.any((o) => o.from == s.from)));

/// Whether an entry on [account] can be [capture]'s: not when that is a
/// card known to end in other digits.
bool mayBeOn(String account, Capture capture, List<CaptureCard> cards) =>
    cards
        .where((c) => c.id == account)
        .firstOrNull
        ?.mayEndIn(capture.lastFour) ??
    true;

CaptureDraft _draftOf(
  Capture capture,
  CapturesBook book,
  List<CaptureCard> cards, {
  required CaptureCard? pays,
  required bool like,
}) {
  final invoice = capture.invoice;
  final digits = capture.lastFour;
  final named = digits == null
      ? const <CaptureCard>[]
      : [
          for (final c in cards)
            if (c.fours.contains(digits)) c,
        ];
  // Two cards ending alike are not guessed between.
  final card = invoice != null
      ? pays
      : named.length == 1
      ? named.single
      : null;
  // One kept before its name was made short is told as one read now.
  final told = shopName(capture.merchant);
  final before = told.isEmpty ? null : book.lastBookedAt(told);
  final shop = before == null || before.merchant.isEmpty
      ? told
      : shopName(before.merchant);
  return CaptureDraft(
    capture: capture,
    card: card,
    like: like,
    entry: Entry(
      id: capture.entryId,
      date: dayOf(capture.at),
      type: EntryType.expense,
      amount: capture.amount,
      account: card?.id ?? '',
      category: book.categoryFor(shop, kind: capture.kind ?? invoice ?? ''),
      merchant: shop,
      note: capture.text ?? invoice ?? '',
      mark: invoice == null ? null : EntryMark.invoice,
    ),
  );
}
