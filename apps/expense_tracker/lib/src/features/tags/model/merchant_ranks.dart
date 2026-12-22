import 'package:core/percent/percent.dart' show divideRounded;

/// What 常去的商家 is put in order by, and its bars measure.
enum RankBy { visits, spending }

/// A merchant of 常去的商家: how often it was paid and what was spent
/// there; no visit yet when it is only on 預定 entries (R94-5).
final class MerchantRank {
  const MerchantRank(this.name, this.visits, this.spent);

  final String name;
  final int visits;
  final int spent;

  /// What a visit came to on average; none before the first.
  int? get each => visits == 0 ? null : divideRounded(spent, visits);

  /// How long its bar is, 0 to 1, beside [most], the longest.
  double shareOf(MerchantRank most, RankBy by) {
    final (part, whole) = switch (by) {
      RankBy.visits => (visits, most.visits),
      RankBy.spending => (spent, most.spent),
    };
    return part <= 0 || whole <= 0 ? 0 : part / whole;
  }
}

/// Every merchant of [names], the first by [by] first. [stats] are those
/// paid, each with its visits and spending, the most visited first
/// (`NameService.merchantStats`); [names] those and the ones only on 預定
/// entries (`NameService.merchants`), which stay last.
List<MerchantRank> merchantRanks(
  List<(String, int, int)> stats,
  List<String> names,
  RankBy by,
) {
  final paid = [
    for (final (name, visits, spent) in stats)
      MerchantRank(name, visits, spent),
  ];
  if (by == RankBy.spending) {
    // Where each stood by visits breaks a tie: a sort of more than 32 is
    // not stable.
    final place = {for (final (i, m) in paid.indexed) m: i};
    paid.sort((a, b) {
      final bySpent = b.spent.compareTo(a.spent);
      return bySpent != 0 ? bySpent : place[a]!.compareTo(place[b]!);
    });
  }
  return [
    ...paid,
    for (final name in names.skip(stats.length)) MerchantRank(name, 0, 0),
  ];
}
