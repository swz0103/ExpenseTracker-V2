import 'package:core/percent/percent.dart' show divideRounded;
import 'package:core/time/utc_days.dart' show monthsAfter, yearBefore;
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:ledger_investments/calc/returns.dart';

/// The investments' returns as worked out before review 32 1.1, from every
/// entry each time: what the kept ones must equal (returns_test), and
/// what the gate measures them against.
final class WholeBookReturns {
  WholeBookReturns(this.ledger);

  final Ledger ledger;

  DateTime get today => ledger.today;

  List<Entry> tradesOf(String code) => [
    for (final e in ledger.entries.all)
      if (e.holding == code) e,
  ]..sort(newestFirst(ledger.entries));

  double? rate({String? code}) {
    final codes = code == null
        ? {
            for (final e in countedOn(ledger.entries.all, today))
              if (e.isInvestment) e.holding,
          }
        : {code};
    for (final c in codes) {
      if (c == null) continue;
      if (ledger.holdings.startedWith(c)) return null;
    }
    final flows = <(DateTime, int)>[
      for (final e in countedOn(ledger.entries.all, today))
        if (e.isInvestment && codes.contains(e.holding))
          if (e.settlement case final cash when cash != 0) (e.date, cash),
    ];
    final held = [
      for (final h in ledger.holdings.all)
        if (codes.contains(h.code)) h.value,
    ].fold(0, (sum, v) => sum + v);
    if (held > 0) flows.add((today, held));
    return xirr(flows);
  }

  List<DividendGuess> expectedDividends() {
    final since = yearBefore(today);
    final found = <DividendGuess>[];
    for (final h in ledger.holdings.all) {
      if (h.shares <= 0) continue;
      // Told apart from Returns' own pairing (R108-2, R108-3): here each
      // cash dividend, in date order, pays off the oldest one still unpaid
      // at least 300 days before it; there each one, oldest first, takes
      // the earliest later one still free. Both pair as many as can be,
      // the oldest first, so the dividends paid off are the same.
      final cash = [
        for (final e in countedOn(tradesOf(h.code), today))
          if (e.type == EntryType.dividend &&
              !e.isReduction &&
              e.dividendNet > 0)
            e,
      ]..sort((a, b) => a.date.compareTo(b.date));
      final paidOff = <Entry>[];
      bool isPaidOff(Entry e) => paidOff.any((p) => identical(p, e));
      for (final later in cash) {
        for (final earlier in cash) {
          if (isPaidOff(earlier)) continue;
          if (earlier.date.add(const Duration(days: 300)).isAfter(later.date)) {
            continue;
          }
          paidOff.add(earlier);
          break;
        }
      }
      for (final e in countedOn(tradesOf(h.code), today)) {
        if (e.type != EntryType.dividend || e.isReduction) continue;
        if (e.dividendNet <= 0 || !e.date.isAfter(since)) continue;
        // Counted 30 days before it is booked, standing in for the
        // ex-date (R108-6).
        final then = ledger.holdings.sharesOn(
          h.code,
          DateTime.utc(e.date.year, e.date.month, e.date.day - 30),
        );
        if (then <= 0) continue;
        if (isPaidOff(e)) continue;
        final next = DateTime.utc(e.date.year + 1, e.date.month);
        found.add((
          code: h.code,
          name: h.name,
          month: next,
          amount: divideRounded(e.dividendNet * h.shares, then),
        ));
      }
    }
    return found..sort((a, b) => a.month.compareTo(b.month));
  }

  /// The first guess of [code] after this month, the first 預計配息
  /// shows (R108-4).
  DividendGuess? nextDividend(String code) => expectedDividends()
      .where(
        (g) =>
            g.code == code &&
            (g.month.year > today.year ||
                (g.month.year == today.year && g.month.month > today.month)),
      )
      .firstOrNull;

  List<int> payingMonths(String code) {
    final since = monthsAfter(today, -24);
    return {
      for (final e in countedOn(tradesOf(code), today))
        if (e.type == EntryType.dividend &&
            !e.isReduction &&
            e.dividendNet > 0 &&
            e.date.isAfter(since))
          e.date.month,
    }.toList()..sort();
  }
}
