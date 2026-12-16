/// Where a sum paid for someone (代墊) stands: the one place that decides
/// open, partly settled or settled, and how long it has waited.
library;

/// The state of one advance.
enum AdvanceStatus {
  /// Nothing of it has come back.
  open,

  /// Some of it has come back, some is still owed.
  partlySettled,

  /// All of it has come back.
  settled,
}

/// Where an advance of [amount] stands with [left] of it still owed.
AdvanceStatus advanceStatus({required int amount, required int left}) {
  if (left <= 0) return AdvanceStatus.settled;
  if (left < amount) return AdvanceStatus.partlySettled;
  return AdvanceStatus.open;
}

/// Whole days from [day] to [today]: how long a sum paid for someone has
/// waited, 0 on the day itself. Null for a day ahead of [today]: such a
/// sum has not waited at all, and is not one lent today, which 0 once
/// made it say (R136-6); its words give it no age, as for a sum with no
/// known day. What people owe leaves out sums dated ahead, so none is
/// expected.
int? daysSince(DateTime today, DateTime day) {
  final days = today.difference(day).inDays;
  return days < 0 || day.isAfter(today) ? null : days;
}
