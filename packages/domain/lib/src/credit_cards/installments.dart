import 'package:core/foundation_values.dart';

import 'card_billing.dart';

/// A purchase of [total] paid in [count] installments: equal parts rounded
/// down, the whole remainder in the first one, as Taiwan card issuers bill
/// it.
List<int> installmentShares(int total, int count) {
  if (count < 1 || total < 0) {
    throw const CreditCardException(CreditCardError.invalidInput);
  }
  final each = total ~/ count;
  return [total - each * (count - 1), for (var i = 1; i < count; i++) each];
}

/// The day each of [count] instalments of a purchase posted on [postedOn]
/// is billed: the close of the statement it falls in, then the close of
/// each statement after it, one instalment a statement. Moved closes,
/// statements joined across a change of billing days and the days in
/// effect after a change are all the schedule's own (review 104 #3: never
/// a day of the month carried over from before a change). The one
/// schedule the balances and the card's statements bill instalments by.
///
/// A plan that would run past the last month a date may be in (an import
/// near the year 9999) bills the rest on the last close there rather than
/// failing, so the balances of the whole book still read (review 106 #3).
List<BusinessDate> installmentBillingDays(
  CardSchedule schedule,
  BusinessDate postedOn,
  int count,
) => schedule.statementCloses(postedOn, count);

/// What refunds of a purchase in instalments do to what its card is
/// billed (refund vs instalments): each refund cancels, on its own day,
/// as much of the instalments not billed by then as it gives back,
/// billed at once so it nets with the refund, and each later instalment
/// shrinks by its share of what was cancelled (shared by the largest
/// remainder over what each had left, so none grows). A purchase
/// refunded in full is settled on the refund's day. [schedule] is the
/// purchase's billing days and shares in order; [refunds] each refund's
/// day and amount, in the order kept, worked through by day. The answer
/// is, for each refund in the order given, the changes it makes to what
/// is billed on each day (more billed positive), which come to nothing.
/// The one rule the balances and the card's statements follow.
List<List<(BusinessDate, int)>> refundedInstalments(
  List<(BusinessDate, int)> schedule,
  List<(BusinessDate, int)> refunds,
) {
  final days = [for (final (day, _) in schedule) day];
  final shares = [for (final (_, share) in schedule) share];
  final order = List<int>.generate(refunds.length, (i) => i)
    ..sort((a, b) {
      final byDay = refunds[a].$1.compareTo(refunds[b].$1);
      return byDay != 0 ? byDay : a.compareTo(b);
    });
  final changes = List<List<(BusinessDate, int)>>.filled(
    refunds.length,
    const [],
  );
  for (final i in order) {
    final (day, amount) = refunds[i];
    final later = [
      for (var k = 0; k < days.length; k++)
        if (days[k].compareTo(day) > 0 && shares[k] > 0) k,
    ];
    final unbilled = later.fold(0, (sum, k) => sum + shares[k]);
    final cancelled = amount < unbilled ? amount : unbilled;
    if (cancelled <= 0) continue;
    final kept = Money(
      Currency.units,
      BigInt.from(unbilled - cancelled),
    ).allocate([for (final k in later) BigInt.from(shares[k])]);
    final lines = <(BusinessDate, int)>[(day, cancelled)];
    for (final (j, k) in later.indexed) {
      final left = kept[j].minorUnits.toInt();
      if (left != shares[k]) lines.add((days[k], left - shares[k]));
      shares[k] = left;
    }
    changes[i] = lines;
  }
  return changes;
}
