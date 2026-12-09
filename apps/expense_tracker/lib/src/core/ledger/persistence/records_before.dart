import '../models/models.dart';
import 'write_batch.dart';

/// What the journal's keeper remembers of each entry kept, which a change
/// to it no longer says: the purchase a refund gives back, and the stock
/// a trade or dividend is of. Taken as the book opens ([take]) and kept
/// up to date with each change ([change]).
final class RecordsBefore {
  /// The purchase each refund kept gives back, by the refund's id.
  final _refundTo = <String, String>{};

  /// The stock each entry kept is of, by id.
  final _codeOf = <String, String>{};

  /// Takes up [entries], the book's as it opened. Exception to
  /// as-of-today: every entry kept, whatever its day.
  void take(Iterable<Entry> entries) {
    _refundTo.clear();
    _codeOf.clear();
    for (final e in entries) {
      if (e.refundOf case final of?) _refundTo[e.id] = of;
      if (e.holding case final code?) _codeOf[e.id] = code;
    }
  }

  /// Takes up [batch], just kept, and answers what it changes beyond its
  /// own records.
  ///
  /// `refunds`: the refunds it did not change whose postings it changes.
  /// What a refund of a purchase in instalments cancels rests on the
  /// purchase and on its other refunds (r14 F2): so every refund
  /// ([refundsOf]) of a purchase changed or taken away, and every other
  /// refund of the purchase a refund changed or taken away gave back,
  /// before and after.
  ///
  /// `codes`: the stocks its records were of before it, a record taken
  /// away or moved to another stock compared on the one it left (a cash
  /// dividend, or an old sale oversold, posts nothing on the stock's own
  /// holding to tell it by; review 126 MED-1).
  ({List<String> refunds, Set<String> codes}) change(
    WriteBatch batch,
    Iterable<Entry> Function(String id) refundsOf,
  ) {
    final changed = <String>{
      for (final e in batch.entries) e.id,
      for (final (collection, key) in batch.dropped)
        if (collection == Collection.entry) key,
    };
    final purchases = <String>{};
    final codes = <String>{};
    for (final id in changed) {
      purchases.add(id);
      if (_refundTo.remove(id) case final was?) purchases.add(was);
      if (_codeOf.remove(id) case final code?) codes.add(code);
    }
    for (final e in batch.entries) {
      if (e.refundOf case final of?) {
        _refundTo[e.id] = of;
        purchases.add(of);
      }
      if (e.holding case final code?) _codeOf[e.id] = code;
    }
    return (
      refunds: [
        for (final p in purchases)
          for (final r in refundsOf(p))
            if (!changed.contains(r.id)) r.id,
      ],
      codes: codes,
    );
  }
}
