import 'package:core/time/utc_days.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_entries/model/capture.dart';

import '../model/captures_book.dart';

/// What a [capture] would be booked as: its [entry], on [card]; null for a
/// card the book does not know by its digits.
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
  /// of the same amount.
  final bool like;

  /// Whether it can be booked as it stands, by a tick.
  bool get ready => card != null && capture.text == null;
}

/// What waits in [book], the latest spent first, each as it would be
/// booked: on the card its digits name, under the shop's name and the
/// category the person last gave that shop.
List<CaptureDraft> draftsOf(CapturesBook book) {
  final cards = book.cards;
  // One written by hand stands for one purchase, not for every one like
  // it that day.
  final written = <DateTime, List<Entry>>{};
  bool takeLike(Capture capture) {
    final day = dayOf(capture.at);
    final left = written[day] ??= [
      for (final e in book.spentOn(day))
        if (!e.id.startsWith(Capture.entryPrefix)) e,
    ];
    final at = left.indexWhere(
      (e) => e.amount == capture.amount && _mayBeOn(e.account, capture, cards),
    );
    if (at < 0) return false;
    left.removeAt(at);
    return true;
  }

  return [
    for (final capture in book.waiting)
      _draftOf(
        capture,
        book,
        cards,
        like: capture.text == null && takeLike(capture),
      ),
  ];
}

/// Whether an entry on [account] can be [capture]'s: not when that is a
/// card known to end in other digits.
bool _mayBeOn(String account, Capture capture, List<CaptureCard> cards) {
  final digits = cards.where((c) => c.id == account).firstOrNull?.lastFour;
  return digits == null ||
      capture.lastFour == null ||
      digits == capture.lastFour;
}

CaptureDraft _draftOf(
  Capture capture,
  CapturesBook book,
  List<CaptureCard> cards, {
  required bool like,
}) {
  final digits = capture.lastFour;
  final named = digits == null
      ? const <CaptureCard>[]
      : [
          for (final c in cards)
            if (c.lastFour == digits) c,
        ];
  // Two cards ending alike are not guessed between.
  final card = named.length == 1 ? named.single : null;
  final told = capture.merchant;
  final before = told.isEmpty ? null : book.lastBookedAt(told);
  final shop = before == null || before.merchant.isEmpty
      ? told
      : before.merchant;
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
      category: book.categoryFor(shop, kind: capture.kind ?? ''),
      merchant: shop,
      note: capture.text ?? '',
    ),
  );
}
