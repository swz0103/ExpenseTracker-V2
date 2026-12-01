import 'package:core/foundation_values.dart' show Currency, Money;
import 'package:core/time/utc_days.dart' show dayOf;

import '../model/entry.dart';
import 'issues.dart';

/// What a refund gives back of the spending it refunds: its worth in
/// NT$, its split by category and its tags.
typedef RefundShare = ({
  /// The refund's worth in whole NT$, for a purchase that has one ([Entry
  /// .home]); null otherwise.
  int? home,

  /// The refund's amount by category, as the purchase's split; empty
  /// when the purchase was not split.
  List<(String, int)> parts,

  /// The category the refund is kept under: the first part's, else the
  /// purchase's.
  String category,

  /// The purchase's tags: a tag's total gives back what it counted.
  List<String> tags,
});

/// What a refund of [amount] gives back of [original], [earlier] being
/// the refunds of it already kept (the one being changed left out): the
/// share of what is still unrefunded, of its worth in NT$ (D62) and of
/// each part of its split (D65), so the refund that gives back the rest
/// takes exactly the rest and a purchase refunded in full leaves nothing
/// behind in any category, tag or month. A worth is rounded once, half
/// away from zero (core's `Money.quantizeRatio`); the parts are shared by
/// the largest remainder (core's `Money.allocate`), so they add up to
/// [amount] and none gives back more than its part has left. One rule
/// for every refund, written from the composer or read from a file.
RefundShare refundShare(
  Entry original,
  int amount, {
  Iterable<Entry> earlier = const [],
}) {
  var amountLeft = original.amount;
  int? homeLeft = original.home;
  final partsLeft = <String, int>{
    for (final (name, value) in original.parts) name: value,
  };
  for (final e in earlier) {
    amountLeft -= e.amount;
    if (homeLeft != null) homeLeft -= e.home ?? 0;
    // A refund kept without a split gave back under its one category.
    for (final (name, value)
        in e.parts.isEmpty ? [(e.category, e.amount)] : e.parts) {
      if (partsLeft.containsKey(name)) {
        partsLeft[name] = partsLeft[name]! - value;
      }
    }
  }
  final home = homeLeft == null
      ? null
      : amountLeft <= 0 || amount >= amountLeft
      ? homeLeft
      : _share(homeLeft, amount, amountLeft);
  final open = [
    for (final MapEntry(:key, :value) in partsLeft.entries)
      if (value > 0) (key, value),
  ];
  final parts = open.isEmpty || amount <= 0
      ? const <(String, int)>[]
      : _allocate(amount, open);
  return (
    home: home,
    parts: parts.length < 2 ? const [] : parts,
    category: parts.isEmpty ? original.category : parts.first.$1,
    tags: original.tags,
  );
}

/// [whole] × [part] / [of], rounded half away from zero.
int _share(int whole, int part, int of) => Money.quantizeRatio(
  Currency.units,
  BigInt.from(whole) * BigInt.from(part),
  BigInt.from(of),
).minorUnits.toInt();

/// [amount] shared over [weights] by the largest remainder, parts of
/// nothing left out.
List<(String, int)> _allocate(int amount, List<(String, int)> weights) {
  final shares = Money(
    Currency.units,
    BigInt.from(amount),
  ).allocate([for (final (_, w) in weights) BigInt.from(w)]);
  return [
    for (final (i, (name, _)) in weights.indexed)
      if (shares[i].minorUnits != BigInt.zero)
        (name, shares[i].minorUnits.toInt()),
  ];
}

/// What a change of a spending makes of the refunds kept of it (D126).
sealed class RefundCarry {
  const RefundCarry();
}

/// The refunds as the changed spending has them: [changed] holds those
/// that differ from what was kept, in the order given; none when every
/// refund stands as it was.
final class RefundsCarried extends RefundCarry {
  const RefundsCarried(this.changed);

  final List<Entry> changed;
}

/// The change takes away what the refunds gave back: refused, for
/// [issue].
final class RefundsRefused extends RefundCarry {
  const RefundsRefused(this.issue);

  final RecordIssue issue;
}

/// The refunds [refunds] of the spending [was] once it is changed to
/// [now] (D126), in the order they were written. Its category and tags
/// go with them, and its account to those that went back where it was
/// paid, or to every one when [now] is on a card ([toCard]), where a
/// card's refunds go. An amount less than they gave back is refused
/// ([RefundedBeyondAmount]); so is a split whose part of a category is
/// less than they gave back under it ([RefundedBeyondPart]). When [was]
/// had no split, each is shared over the new split as [refundShare]
/// shares a new refund. A worth at home, changed with the
/// amount or on its own, is shared again the same way. A move to an
/// account of another currency ([sameCurrency] false) is refused
/// ([RefundedOtherCurrency], D133): the refunds' amounts are of the old
/// currency. So is a day moved later, past any refund's ([RefundedBeforeSpending]);
/// a day left where it was is not refused, even past a refund.
RefundCarry carryRefunds(
  Entry was,
  Entry now,
  List<Entry> refunds, {
  required bool toCard,
  bool sameCurrency = true,
}) {
  if (refunds.isEmpty) return const RefundsCarried([]);
  if (!sameCurrency) return const RefundsRefused(RefundedOtherCurrency());
  // Only a day moved later is refused: a purchase already after a refund
  // (an older book, or a refund dated before it) can still be edited.
  final movedLater = dayOf(now.date).isAfter(dayOf(was.date));
  if (movedLater &&
      refunds.any((r) => dayOf(now.date).isAfter(dayOf(r.date)))) {
    return const RefundsRefused(RefundedBeforeSpending());
  }
  final total = refunds.fold(0, (sum, r) => sum + r.amount);
  if (now.amount < total) return RefundsRefused(RefundedBeyondAmount(total));
  final given = <String, int>{};
  for (final r in refunds) {
    for (final (name, value)
        in r.parts.isEmpty ? [(r.category, r.amount)] : r.parts) {
      given[name] = (given[name] ?? 0) + value;
    }
  }
  final split = {for (final (name, value) in now.parts) name: value};
  // Refunds of a spending not split gave back no parts to keep.
  final reshare = split.isNotEmpty && was.parts.isEmpty;
  if (split.isNotEmpty && !reshare) {
    for (final MapEntry(key: name, value: back) in given.entries) {
      if ((split[name] ?? 0) < back) {
        return RefundsRefused(RefundedBeyondPart(name));
      }
    }
  }
  final homeMoved = now.home != was.home || now.amount != was.amount;
  final done = <Entry>[];
  final changed = <Entry>[];
  for (final r in refunds) {
    final share = refundShare(now, r.amount, earlier: done);
    final next = r.withShare(
      account: r.account == was.account || toCard ? now.account : r.account,
      category: split.isEmpty
          ? now.category
          : reshare
          ? share.category
          : r.category,
      parts: split.isEmpty
          ? const []
          : reshare
          ? share.parts
          : r.parts,
      tags: now.tags,
      home: now.home == null
          ? null
          : homeMoved
          ? share.home
          : r.home,
    );
    done.add(next);
    if (!_sameShare(r, next)) changed.add(next);
  }
  return RefundsCarried(changed);
}

/// Whether [a] and [b] give back the same: account, category, split,
/// tags and worth at home.
bool _sameShare(Entry a, Entry b) =>
    a.account == b.account &&
    a.category == b.category &&
    a.home == b.home &&
    _sameList(a.tags, b.tags) &&
    _sameList(a.parts, b.parts);

bool _sameList<T>(List<T> a, List<T> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}
