import 'package:core/time/utc_days.dart';

import '../../../core/ledger/ledger.dart';

/// One row of 紀錄: an `entry`, and whether it stands for every entry
/// written as one with it (`merge`: a group's lead, shown as the whole
/// paid with what was paid in it for others).
typedef RecordRow = ({Entry entry, bool merge});

/// What 紀錄 lists of some entries a search and filters narrow: its
/// [rows], and the entries its sums count ([counted]).
final class RecordRows {
  const RecordRows(this.rows, this.counted);

  final List<RecordRow> rows;

  /// Every entry the filters let through, each member of a group included
  /// whether its group shows as one row or not, so the sums above the
  /// list are those of what it lists (R159-1).
  final List<Entry> counted;

  /// The sums above the list: what [counted] earned and spent, or, when
  /// the list is narrowed to one [account], the money that came into and
  /// left it, in its currency. A person paid for is listed by what was
  /// lent and paid back, neither earning nor spending: their sums are
  /// how what they owe moved, as 代墊與借貸 counts it (R159-1).
  ({int income, int expense}) sums(ReportService reports, String? account) {
    if (account == null) return reports.totalsOf(counted);
    final flow = reports.flowOfEntries(counted, account);
    return (income: flow.inflow, expense: flow.outflow);
  }

  /// Each day's [sums]: what the entries listed on it come to, so a
  /// narrowed list heads its days as the balance above is summed.
  Map<DateTime, ({int income, int expense})> daySums(
    ReportService reports,
    String? account,
  ) {
    final days = <DateTime, List<Entry>>{};
    for (final e in counted) {
      (days[e.date] ??= []).add(e);
    }
    return {
      for (final MapEntry(key: day, value: entries) in days.entries)
        day: RecordRows(const [], entries).sums(reports, account),
    };
  }
}

/// The entries 紀錄 lists before its filters, newest first: those of any
/// month that hold [words] when searching, else those of the months the
/// chosen days ([from] to [to]) cover, else those of [month].
Iterable<Entry> recordSource(
  EntryReader entries,
  EntryQueryService queries, {
  required (int, int) month,
  required String words,
  DateTime? from,
  DateTime? to,
}) {
  if (words.isNotEmpty) return queries.search(words);
  if (from != null && to != null) {
    return [
      for (final m in monthStarts(from, monthStart(to)).toList().reversed)
        // Exception to as-of-today: the list shows 預定 entries marked; its
        // totals go through countedOn.
        ...entries.inMonth(m.year, m.month),
    ];
  }
  final (year, m) = month;
  // Exception to as-of-today: the list shows 預定 entries marked; its totals
  // go through countedOn.
  return entries.inMonth(year, m);
}

/// The rows of 紀錄 for [source] (newest first), of the entries [shows]
/// lets through. Every entry is asked on its own, the members of a group
/// too (R159-1: asked of the lead alone, a filter by a person paid for or
/// by 轉帳 hid the transfer that matched, behind a lead that did not):
/// a group whose lead is let through shows as one row, by the lead, as
/// the unfiltered list shows it; one whose lead is not (or is not in
/// [source], as a search that found only the transfer) shows each member
/// let through as a row of its own.
RecordRows recordRows(
  Iterable<Entry> source,
  bool Function(Entry e) shows,
  EntryQueryService queries,
) {
  final counted = [
    for (final e in source)
      if (shows(e)) e,
  ];
  final through = {for (final e in counted) e.id};
  final rows = <RecordRow>[];
  for (final e in counted) {
    if (e.group == null) {
      rows.add((entry: e, merge: false));
      continue;
    }
    final lead = queries.groupLead(e);
    if (lead.id == e.id) {
      rows.add((entry: e, merge: true));
    } else if (!through.contains(lead.id)) {
      rows.add((entry: e, merge: false));
    }
  }
  return RecordRows(rows, counted);
}
