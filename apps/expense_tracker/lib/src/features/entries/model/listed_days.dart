import 'package:core/time/utc_days.dart';

import '../../../core/ledger/ledger.dart' show EntryReader;

/// The last day the record list reaches: [today], or the day of the
/// latest entry written ahead (預定), so a later month with entries in it
/// can be reached by the month and by the days chosen.
DateTime lastListedDay(EntryReader entries, DateTime today) {
  final day = dayOf(today);
  // Exception to as-of-today: where the list ends, 預定 entries included;
  // nothing is summed.
  final newest = entries.newestMonths.firstOrNull?.firstOrNull?.date;
  return newest != null && newest.isAfter(day) ? dayOf(newest) : day;
}
