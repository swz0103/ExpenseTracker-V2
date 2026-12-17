import 'package:core/percent/percent.dart' show divideRounded;
import 'package:core/time/utc_days.dart' show monthsAfter, yearBefore;
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:ledger_investments/ledger_investments.dart';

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
      // A dividend is paid off by the later one closest to a year on,
      // 300 to 430 days after it, not taken by an older one (R108-2,
      // R108-3, R109-1): here each one's candidates are ranked whole by
      // how far from 365 days they fall, then the date, and the first
      // still free is taken.
      final cash = [
        for (final e in countedOn(tradesOf(h.code), today))
          if (e.type == EntryType.dividend &&
              !e.isReduction &&
              e.dividendNet > 0)
            e,
      ]..sort((a, b) => a.date.compareTo(b.date));
      final paidOff = <Entry>[];
      final used = <Entry>[];
      bool isPaidOff(Entry e) => paidOff.any((p) => identical(p, e));
      bool isUsed(Entry e) => used.any((p) => identical(p, e));
      for (final earlier in cash) {
        int days(Entry later) => later.date.difference(earlier.date).inDays;
        final ranked =
            [
              for (final later in cash)
                if (days(later) >= 300 && days(later) <= 430) later,
            ]..sort((a, b) {
              final off = (days(a) - 365).abs().compareTo(
                (days(b) - 365).abs(),
              );
              return off != 0 ? off : a.date.compareTo(b.date);
            });
        final free = ranked.where((l) => !isUsed(l)).firstOrNull;
        if (free == null) continue;
        used.add(free);
        paidOff.add(earlier);
      }
      for (final e in countedOn(tradesOf(h.code), today)) {
        if (e.type != EntryType.dividend || e.isReduction) continue;
        if (e.dividendNet <= 0 || !e.date.isAfter(since)) continue;
        // Counted 30 days before it is booked, standing in for the
        // ex-date (R108-6); none then, on its eve (R109-2).
        final early = ledger.holdings.sharesOn(
          h.code,
          DateTime.utc(e.date.year, e.date.month, e.date.day - 30),
        );
        final then = early > 0
            ? early
            : ledger.holdings.sharesOn(
                h.code,
                DateTime.utc(e.date.year, e.date.month, e.date.day - 1),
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

  /// The first guess of [code], this month's included (D156).
  DividendGuess? nextDividend(String code) =>
      expectedDividends().where((g) => g.code == code).firstOrNull;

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
