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
/// waited; nothing for one dated ahead.
int daysSince(DateTime today, DateTime day) {
  final days = today.difference(day).inDays;
  return days < 0 ? 0 : days;
}
