import 'package:expense_tracker/src/core/ledger/ledger.dart';

/// The eight reads over the whole book as worked out before review 32
/// 1.2, one pass over every entry each: what the month counts must equal
/// (month_tallies_test), and what the gate measures them against.
final class WholeBookReads {
  WholeBookReads(this.ledger);

  final Ledger ledger;

  DateTime get today => ledger.today;
  List<Entry> get all => ledger.entries.all;

  Map<String, DateTime> lastUsedOn() {
    final last = <String, DateTime>{};
    for (final e in countedOn(all, today)) {
      for (final id in [e.account, ?e.to]) {
        final seen = last[id];
        if (seen == null || e.date.isAfter(seen)) last[id] = e.date;
      }
    }
    return last;
  }

  List<String> merchants() {
    final counts = <String, int>{
      for (final e in all)
        if (e.merchant.isNotEmpty) e.merchant: 0,
    };
    for (final e in countedOn(all, today)) {
      if (e.merchant.isEmpty) continue;
      counts[e.merchant] = (counts[e.merchant] ?? 0) + 1;
    }
    return counts.keys.toList()
      ..sort((a, b) => counts[b]!.compareTo(counts[a]!));
  }

  Map<String, Entry> lastAt() {
    final latest = <String, Entry>{};
    for (final e in countedOn(all, today)) {
      if (e.merchant.isEmpty || e.type != EntryType.expense) continue;
      final kept = latest[e.merchant];
      if (kept == null || !e.date.isBefore(kept.date)) latest[e.merchant] = e;
    }
    return latest;
  }

  List<Entry> usual({int most = 6, bool income = false}) {
    final since = today.subtract(const Duration(days: 90));
    final counts = <(String, String, String), int>{};
    final latest = <(String, String, String), Entry>{};
    final kind = income ? EntryType.income : EntryType.expense;
    for (final e in countedOn(all, today)) {
      if (e.type != kind ||
          e.refundOf != null ||
          e.date.isBefore(since) ||
          e.parts.isNotEmpty ||
          e.installments > 1 ||
          e.home != null) {
        continue;
      }
      final key = (e.category, e.merchant, e.account);
      counts[key] = (counts[key] ?? 0) + 1;
      final kept = latest[key];
      if (kept == null || !e.date.isBefore(kept.date)) latest[key] = e;
    }
    final keys = [
      for (final MapEntry(:key, :value) in counts.entries)
        if (value >= 3) key,
    ]..sort((a, b) => counts[b]!.compareTo(counts[a]!));
    return [for (final key in keys.take(most)) latest[key]!];
  }

  List<Entry> usualTransfers({int most = 4}) {
    final since = today.subtract(const Duration(days: 90));
    final counts = <(String, String, int), int>{};
    final latest = <(String, String, int), Entry>{};
    for (final e in countedOn(all, today)) {
      final to = e.to;
      if (e.type != EntryType.transfer ||
          to == null ||
          e.date.isBefore(since) ||
          ledger.account(e.account).kind == AccountKind.receivable ||
          ledger.account(to).kind == AccountKind.receivable) {
        continue;
      }
      final key = (e.account, to, e.amount);
      counts[key] = (counts[key] ?? 0) + 1;
      final kept = latest[key];
      if (kept == null || !e.date.isBefore(kept.date)) latest[key] = e;
    }
    final keys = [
      for (final MapEntry(:key, :value) in counts.entries)
        if (value >= 2) key,
    ]..sort((a, b) => counts[b]!.compareTo(counts[a]!));
    return [for (final key in keys.take(most)) latest[key]!];
  }

  List<(String, int, int)> tagStats() {
    final counts = <String, int>{};
    final sums = <String, int>{};
    for (final e in countedOn(all, today)) {
      for (final tag in e.tags) {
        counts[tag] = (counts[tag] ?? 0) + 1;
        sums[tag] = (sums[tag] ?? 0) + e.spending;
      }
    }
    return [
      for (final MapEntry(:key, :value) in counts.entries)
        (key, value, sums[key] ?? 0),
    ]..sort((a, b) => b.$2.compareTo(a.$2));
  }

  /// merchantsBetween is the old reading, kept for any stretch of days.
  List<(String, int, int)> merchantStats() =>
      ledger.reportService.merchantsBetween(
        ledger.reportService.firstDay,
        today,
      )..sort((a, b) {
        final byVisits = b.$2.compareTo(a.$2);
        return byVisits != 0 ? byVisits : b.$3.compareTo(a.$3);
      });

  List<String> tags() {
    final used = [for (final (tag, _, _) in tagStats()) tag];
    final known = {for (final e in all) ...e.tags};
    return [...used, ...known.difference(used.toSet())];
  }

  // Review 86, R86-3: 標籤與商家's and the tag page's reads, one pass over
  // every entry each on every build before; what the kept reads must
  // equal.

  String? latestTag() {
    Entry? latest;
    for (final e in countedOn(all, today)) {
      if (e.tags.isEmpty || e.isRefund) continue;
      if (latest == null || e.date.isAfter(latest.date)) latest = e;
    }
    return latest?.tags.first;
  }

  List<(int, List<String>)> tagsByYear() {
    // A refund's day only for a tag on refunds alone (review 88, R88-4).
    final last = <String, DateTime>{};
    final refunded = <String, DateTime>{};
    for (final e in all) {
      for (final tag in e.tags) {
        final days = e.isRefund ? refunded : last;
        last.putIfAbsent(tag, () => DateTime.utc(0));
        final seen = days[tag];
        if (seen == null || e.date.isAfter(seen)) days[tag] = e.date;
      }
    }
    for (final tag in last.keys) {
      if (last[tag] == DateTime.utc(0)) last[tag] = refunded[tag]!;
    }
    // Ties of days in the order first written (review 88, R88-7).
    final written = [...last.keys];
    final tags = last.keys.toList()
      ..sort((a, b) {
        final byDay = last[b]!.compareTo(last[a]!);
        return byDay != 0
            ? byDay
            : written.indexOf(a).compareTo(written.indexOf(b));
      });
    final years = <int, List<String>>{};
    for (final tag in tags) {
      (years[last[tag]!.year] ??= []).add(tag);
    }
    return [for (final MapEntry(:key, :value) in years.entries) (key, value)];
  }

  /// The old tagSummaryOf, as a list of what it showed.
  List<Object>? tagSummary(String tag) {
    final entries = [
      for (final e in all)
        if (e.tags.contains(tag)) e,
    ]..sort(newestFirst(ledger.entries));
    if (entries.isEmpty) return null;
    final counted = countedOn(entries, today).toList();
    final bought = [
      for (final e in counted)
        if (!e.isRefund) e,
    ];
    final span = bought.isNotEmpty
        ? bought
        : counted.isNotEmpty
        ? counted
        : entries;
    var spent = 0;
    var income = 0;
    final byCategory = <String, int>{};
    for (final e in counted) {
      spent += e.spending;
      income += e.earning;
      for (final (name, value) in e.spendingParts) {
        byCategory[name] = (byCategory[name] ?? 0) + value;
      }
    }
    return [
      tag,
      span.last.date,
      span.first.date,
      spent,
      income,
      [for (final MapEntry(:key, :value) in byCategory.entries) (key, value)]
        ..sort((a, b) => b.$2.compareTo(a.$2)),
      [for (final e in entries) e.id],
    ];
  }

  List<String> visitsTo(String merchant) => [
    for (final e in [
      for (final e in all)
        if (e.merchant == merchant) e,
    ]..sort(newestFirst(ledger.entries)))
      e.id,
  ];
}
