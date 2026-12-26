import '../model/entry.dart';
import '../model/transfer_drafts.dart';

/// What [person] still owes, payment by payment: each of [moves], the
/// oldest first, that raised their balance (a sum paid for them, as it
/// arrived in the account's currency), with what is left of it once
/// whatever lowered the balance (what they paid back, anything else kept on
/// the account) is taken off, as each came. [change] is what a move does to
/// the balance, so what is listed adds up to it whenever it is owed.
///
/// What they owed from the start, [opening], is the oldest sum. A payback
/// goes to the sums it was ticked against ([Entry.settles], 對方還錢;
/// [TransferDrafts.openingSettled] for what was owed from the start, review
/// 62, 5), then to the oldest still owed; what is left over waits for the
/// sums paid for them later. Those paid off are left out. Newest first, and
/// last what they owed from the start and still owe
/// ([TransferDrafts.openingOwed], review 58, 1), dated [today] when nothing
/// has moved since.
List<(Entry, int)> owedSums(
  String person, {
  required int opening,
  required List<Entry> moves,
  required int Function(Entry move) change,
  required DateTime today,
}) {
  final openingId = TransferDrafts.openingOwedId(person);
  // Above nothing: what they paid ahead, for the sums paid for them
  // later. Below: what they owed from the start, the oldest sum.
  var credit = -opening;
  final lent = <String>[];
  final entries = <String, Entry>{};
  final left = <String, int>{};
  if (credit < 0) {
    lent.add(openingId);
    left[openingId] = -credit;
    credit = 0;
  }
  // The oldest sum that may still be owed: those before it are paid off, so
  // each payback starts there (review 62, 10).
  var oldest = 0;
  int take(String id, int most) {
    final taken = most < left[id]! ? most : left[id]!;
    left[id] = left[id]! - taken;
    return taken;
  }

  for (final e in moves) {
    final raised = change(e);
    if (raised > 0) {
      lent.add(e.id);
      entries[e.id] = e;
      left[e.id] = raised;
      if (credit > 0) credit -= take(e.id, credit);
      continue;
    }
    var paid = -raised;
    for (final ticked in e.settles) {
      if (paid == 0) break;
      final id = TransferDrafts.namesOpening(ticked) ? openingId : ticked;
      if (left.containsKey(id)) paid -= take(id, paid);
    }
    while (paid > 0 && oldest < lent.length) {
      paid -= take(lent[oldest], paid);
      if (left[lent[oldest]] == 0) oldest++;
    }
    credit += paid;
  }
  final openingLeft = left[openingId] ?? 0;
  return [
    for (final id in lent.reversed)
      if (id != openingId && left[id]! > 0) (entries[id]!, left[id]!),
    if (openingLeft > 0)
      (
        // Dated for its order only, the oldest: no day is known for it, and
        // TransferDrafts.lentOn gives none (R136-2).
        TransferDrafts.openingOwed(
          person,
          date: moves.isEmpty ? today : moves.first.date,
          amount: openingLeft,
        ),
        openingLeft,
      ),
  ];
}
