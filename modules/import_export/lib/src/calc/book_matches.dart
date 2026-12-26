import 'package:domain/data_exchange.dart';
import 'package:ledger_entries/model.dart';

import '../model/import_book.dart';
import 'import_lines.dart';
import 'same_entries.dart';

/// Which of the book's entries a file's lines are (review 105): each is
/// one line's at most.
final class BookMatches {
  BookMatches(this._book);

  final ImportBook _book;

  /// The book's entries by month and [sameEntryKey], each month's made
  /// once: rule 2 looks a line up, not the month through (R155-5).
  late final _same = SameEntries(_book.inMonth);

  /// The book's entries a line of the file is.
  final _claimed = <String>{};

  /// Those of [_claimed] that are the spending a positive 支出 was booked
  /// as: never what a refund without a 退款對象 takes back.
  final _claimedAsSpending = <String>{};

  /// Notes [e] of the book as a line of this file: no other line is it,
  /// and, when [asSpending], no refund without a 退款對象 takes it back.
  void claim(Entry e, {required bool asSpending}) {
    _claimed.add(e.id);
    if (asSpending) _claimedAsSpending.add(e.id);
  }

  /// Whether a line of the file is [e].
  bool claimed(Entry e) => _claimed.contains(e.id);

  /// Whether [e] is the spending a positive 支出 was booked as, by the
  /// book's mark or by a line of this file (review 105, R105-1).
  bool readAsSpending(Entry e) =>
      e.mark == EntryMark.readAsSpending || _claimedAsSpending.contains(e.id);

  /// Rule 2 for [l], a positive 支出 of a signed file or a line marked
  /// 改記支出: the book's spending booked from such a line (D148, marked
  /// [EntryMark.readAsSpending]), the same as it ([sameEntryKey]), not
  /// given back and not yet another line's (review 80, 1); null for none.
  Entry? bookedAsSpending(ReadLine l) {
    // The same shop's first, else one where either names none
    // ([ShopMatch.maybe]).
    final shop = l.cell(ExchangeColumn.merchant);
    Entry? found;
    for (final e in _same.of(l.day, _spendingKey(l)).reversed) {
      if (e.mark == EntryMark.readAsSpending &&
          !claimed(e) &&
          ShopMatch.written.maybe(shop, e.merchant) &&
          _book.refundsOf(e.id).isEmpty) {
        if (ShopMatch.written.same(shop, e.merchant)) return e;
        found ??= e;
      }
    }
    return found;
  }

  /// [l] as the spending it would be booked as: what [sameEntryKey] finds
  /// it by in the book.
  static Object _spendingKey(ReadLine l) => sameEntryKey(
    Entry(
      id: '',
      date: l.day,
      type: EntryType.expense,
      amount: l.amount,
      account: l.account,
      note: l.note,
    ),
  );

  /// The entry of the book [made] is, not yet another line's: one marked
  /// 改記支出 first for a line so marked, else one not so marked. Of
  /// those, one at the same shop first, else one where the line or the
  /// book names none ([ShopMatch.maybe]); never one at another shop.
  Entry? heldAs(Entry made) {
    final same = _same.of(made.date, sameEntryKey(made));
    final shop = made.merchant;
    Entry? held({required bool marked}) {
      Entry? unnamed;
      for (final e in same.reversed) {
        if ((e.mark == EntryMark.readAsSpending) == marked &&
            !claimed(e) &&
            ShopMatch.written.maybe(shop, e.merchant)) {
          if (ShopMatch.written.same(shop, e.merchant)) return e;
          unnamed ??= e;
        }
      }
      return unnamed;
    }

    return made.mark == EntryMark.readAsSpending
        ? held(marked: true) ?? held(marked: false)
        : held(marked: false);
  }

  /// The book's entry that is [made] the other way round, not a line of
  /// the file and not in [taken]: spending for income (a refund
  /// included), income for spending, the same day, amount, account and
  /// note, and the same [shop] ([_shopOf]). Never the purchase [made]
  /// takes back: a refund of the book's purchase is that reading (D139),
  /// not the file read before.
  Entry? heldTheOtherWay(Entry made, String shop, Set<String> taken) {
    final flipped = switch (made.type) {
      EntryType.income => EntryType.expense,
      EntryType.expense => EntryType.income,
      _ => null,
    };
    if (flipped == null) return null;
    final key = sameEntryKey(
      Entry(
        id: '',
        date: made.date,
        type: flipped,
        amount: made.amount,
        account: made.account,
        note: made.note,
      ),
    );
    for (final e in _same.of(made.date, key)) {
      if (!claimed(e) &&
          !taken.contains(e.id) &&
          e.id != made.refundOf &&
          _shopOf(e) == shop) {
        return e;
      }
    }
    return null;
  }

  /// The shop of the book's [e] as a line of a file names it: its own, or
  /// a refund's, which keeps none, its purchase's.
  String _shopOf(Entry e) => switch (e.refundOf) {
    final of? when e.merchant.isEmpty => _book.entry(of)?.merchant ?? '',
    _ => e.merchant,
  };
}
