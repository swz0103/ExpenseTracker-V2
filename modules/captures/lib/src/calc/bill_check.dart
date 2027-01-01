import 'package:core/time/utc_days.dart';
import 'package:domain/data_exchange.dart' show shopName;
import 'package:ledger_entries/model.dart';
import 'package:ledger_entries/model/capture.dart';

import '../model/captures_book.dart';
import '../model/mail_access.dart' show BillFound;
import '../model/words.dart';
import 'bill.dart';
import 'capture_draft.dart';
import 'mail.dart';

/// What [bill] has that [book] does not: a purchase for each line no entry
/// and no purchase heard of stands for, and one for all the fees of a kind,
/// so a month of small ones is not a page of them. [source] is the mail's
/// word for the line at a place in it.
///
/// A line that a purchase heard of stands for tells the shop where the
/// bank's mail of the day did not: it is given as that purchase (its id)
/// told of by the bill as well. How many were new and how many known goes
/// to [found].
List<Capture> newOn(
  CardBill bill,
  CapturesBook book, {
  required CaptureSource Function(int place) source,
  required DateTime sent,
  void Function(BillFound found)? found,
}) {
  final CardBill(:lines, :off) = bill;
  Capture unread(int place, String text) => Capture(
    id: source(place).id,
    amount: 0,
    at: sent,
    merchant: '',
    text: cutShort(text),
    sources: [source(place)],
  );
  final read = <int, Capture>{
    for (final (i, line) in lines.indexed)
      if ((line.amount, line.day) case (final amount?, final day?)
          when amount > 0 && line.shop.length <= mostSaid)
        i: Capture(
          id: source(i).id,
          amount: amount,
          at: day,
          merchant: shopName(line.shop),
          lastFour: line.lastFour,
          sources: [source(i)],
        ),
  };
  final known = _Known(book).among(read, lines);
  found?.call((fresh: lines.length - known.length, known: known.length));
  final fees = <(String, String?), Capture>{};
  final purchases = <Capture>[];
  for (final MapEntry(key: i, value: one) in read.entries) {
    if (known.containsKey(i)) {
      if (known[i] case final heard?) purchases.add(_toldBy(one, heard));
    } else if (lines[i].charge) {
      fees.update(
        (one.merchant, one.lastFour),
        (sum) => _added(sum, one),
        ifAbsent: () => one,
      );
    } else {
      purchases.add(one);
    }
  }
  return [
    ...purchases,
    ...fees.values,
    for (final (i, line) in lines.indexed)
      if (!read.containsKey(i)) unread(i, line.words),
    if (off != null && off != 0)
      unread(lines.length, CaptureWords.billOff(off)),
  ];
}

/// [heard] as the bill's line [one] tells of it.
Capture _toldBy(Capture one, Capture heard) => Capture(
  id: heard.id,
  amount: heard.amount,
  at: heard.at,
  merchant: one.merchant,
  lastFour: heard.lastFour,
  sources: one.sources,
);

/// The fees [sum] and [one] as one, on the later day.
Capture _added(Capture sum, Capture one) => Capture(
  id: sum.id,
  amount: sum.amount + one.amount,
  at: one.at.isAfter(sum.at) ? one.at : sum.at,
  merchant: sum.merchant,
  lastFour: sum.lastFour,
  sources: sum.sources,
);

/// What the book has that lines of a bill can be, each for one of them.
final class _Known {
  _Known(CapturesBook book)
    : this._(book, [
        for (final c in [...book.waiting, ...book.done])
          if (c.text == null && c.invoice == null) c,
      ]);

  _Known._(this._book, this._heard)
    : _cards = _book.cards,
      _digits = digitsOf(_book.cards),
      _booked = {for (final c in _heard) c.entryId};

  final CapturesBook _book;
  final List<CaptureCard> _cards;
  final CardDigits _digits;
  final List<Capture> _heard;

  /// The entries of [_heard], which stand for the same purchases.
  final Set<String> _booked;
  final _entries = <DateTime, List<Entry>>{};

  /// How many days the bank's day may be from the one in the book.
  static const _near = 3;

  /// How much, of a hundred, what a purchase abroad came to may differ
  /// from what the bank said on the day.
  static const _rateMoved = 5;

  /// Those of [read], the purchases of [lines] by their places, the book
  /// has, each with the purchase heard of it is; null for an entry. The
  /// nearest days are matched first, so of two alike each finds its own.
  Map<int, Capture?> among(Map<int, Capture> read, List<BillLine> lines) {
    final found = <int, Capture?>{};
    for (var apart = 0; apart <= _near; apart++) {
      for (final MapEntry(key: i, value: one) in read.entries) {
        if (found.containsKey(i)) continue;
        final line = lines[i];
        final whole = line.whole;
        for (final (day, amount) in [
          (one.at, one.amount),
          if (whole != null) (whole.day, whole.amount),
        ]) {
          if (_heardOf(one, line, day, amount, apart) case final heard?) {
            found[i] = heard;
          } else if (_writtenOf(one, day, amount, apart)) {
            found[i] = null;
          } else {
            continue;
          }
          break;
        }
      }
    }
    return found;
  }

  Capture? _heardOf(
    Capture one,
    BillLine line,
    DateTime day,
    int amount,
    int apart,
  ) {
    final off = line.abroad ? amount * _rateMoved ~/ 100 : 0;
    final at = _heard.indexWhere(
      (c) =>
          (c.amount - amount).abs() <= off &&
          switch ((c.lastFour, one.lastFour)) {
            (null, _) => true,
            (final its?, final billed?) => _digits.one(its, billed),
            _ => false,
          } &&
          dayOf(c.at).difference(day).inDays.abs() == apart,
    );
    return at < 0 ? null : _heard.removeAt(at);
  }

  bool _writtenOf(Capture one, DateTime day, int amount, int apart) {
    for (final days in {-apart, apart}) {
      final on = day.add(Duration(days: days));
      final entries = _entries[on] ??= [
        for (final e in _book.spentOn(on))
          if (!_booked.contains(e.id)) e,
      ];
      final at = entries.indexWhere(
        (e) => e.amount == amount && mayBeOn(e.account, one, _cards),
      );
      if (at < 0) continue;
      entries.removeAt(at);
      return true;
    }
    return false;
  }
}
