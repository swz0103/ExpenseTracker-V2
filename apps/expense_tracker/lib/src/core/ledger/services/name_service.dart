import '../cache/query_cache.dart';
import '../models/models.dart';
import '../repositories/category_repository.dart';
import '../repositories/entry_repository.dart';
import 'month_groups.dart' show TagSums;
import 'month_tallies.dart';
import 'tracked_readers.dart';

import 'package:core/time/utc_days.dart';

/// The names in use in the book, one place for each list (ledger-reads):
/// the tags and merchants the 標籤與商家 pages list and open, what
/// 記一筆 offers to pick ([merchantPicks], [tags], [categoriesByUse]) and
/// what a merchant was last used with. Each answer is kept in the
/// ledger's cache under a name of its own (`cache_keys_test`): two lists
/// of merchants kept under one name once answered each other's page.
final class NameService {
  NameService({
    required EntryReader entries,
    required CategoryReader categories,
    required this._cache,
    required this._today,
  }) : _entries = TrackedEntryReader(entries, _cache),
       _categories = TrackedCategoryReader(categories, _cache);

  final EntryReader _entries;

  /// The whole-book counts, a month at a time.
  late final _tallies = MonthTallies(_entries);
  final CategoryReader _categories;
  final QueryCache _cache;
  final DateTime Function() _today;

  /// Every tag with how many entries carry it and their spending, most
  /// used first: of the entries that count today ([countsOn]), so a 預定
  /// entry joins on its day (D71), as the budgets by tag count it.
  List<(String, int, int)> get tagStats =>
      _cache.remember(('tagStats', _today()), _tagStats);

  List<(String, int, int)> _tagStats() =>
      _tallies.tagUses(_today())..sort((a, b) => b.$2.compareTo(a.$2));

  /// The tag first on the latest entry that has one and counts today
  /// ([countsOn]): 標籤與商家's cover. A 預定 entry is not the latest, nor
  /// a refund, which carries its purchase's tags (review 88, R88-4); of a
  /// day's, the first written. Read from the month counts, as
  /// [tagStats] (review 86, R86-3).
  String? get latestTag => _cache.remember((
    'latestTag',
    _today(),
  ), () => _tallies.latestTag(_today()));

  /// Each tag in use under the year of its latest entry (a refund's only
  /// for a tag on refunds alone, review 88, R88-4), latest years
  /// first and, in a year, latest tags first; of a day's, the first
  /// written first. Exception to as-of-today: an index of every tag, to
  /// open each; a tag only on 預定 entries sits under their year.
  List<(int, List<String>)> get tagsByYear =>
      _cache.remember(('tagsByYear', _today()), () {
        final last = _tallies.tagsLastWritten(_today());
        // In the order first written, which breaks a tie of days: a sort
        // of more than 32 is not stable (review 88, R88-7).
        final written = {for (final (i, tag) in last.keys.indexed) tag: i};
        final tags = last.keys.toList()
          ..sort((a, b) {
            final byDay = last[b]!.compareTo(last[a]!);
            return byDay != 0 ? byDay : written[a]!.compareTo(written[b]!);
          });
        final years = <int, List<String>>{};
        for (final tag in tags) {
          (years[last[tag]!.year] ??= []).add(tag);
        }
        return List.unmodifiable([
          for (final MapEntry(:key, :value) in years.entries)
            (key, List<String>.unmodifiable(value)),
        ]);
      });

  /// Every entry carrying [tag], newest first, 預定 ones too (each list
  /// marks them): read from the month counts, already in [newestFirst]
  /// order, the newest month first and each month as the book keeps it,
  /// so nothing to sort (review 93, R93-4).
  List<Entry> tagged(String tag) => _cache.remember((
    'tagged',
    tag,
    _today(),
  ), () => List.unmodifiable(_tallies.tagged(tag, _today())));

  /// [tag] as a project on [today], of its entries that count then
  /// ([countsOn]): its days (of those not refunds; of all that count when
  /// only refunds do; of every one when none counts yet), what was spent
  /// and earned, and spending by category in the order first met in
  /// [tagged]. Null when no entry carries it. Put together from sums kept
  /// a month at a time, so a save sums its month again, not every entry
  /// of the tag (review 152 R152-3).
  ({
    DateTime from,
    DateTime to,
    int spent,
    int income,
    List<(String, int)> byCategory,
  })?
  tagProject(String tag, DateTime today) {
    final sums = _tallies.tagSums(tag, today);
    if (sums == null) return null;
    // A refund carries its purchase's tags, days later: it is summed, but
    // does not stretch the trip (review 88, R88-4).
    final (first, last) = switch (sums) {
      TagSums(firstBought: final f?, lastBought: final l?) => (f, l),
      TagSums(firstCounted: final f?, lastCounted: final l?) => (f, l),
      _ => (sums.first, sums.last),
    };
    return (
      from: last.date,
      to: first.date,
      spent: sums.spent,
      income: sums.income,
      byCategory: [
        for (final MapEntry(:key, :value) in sums.byCategory.entries)
          (key, value),
      ],
    );
  }

  /// The visits to [merchant], a name, newest first, 預定 ones too: read
  /// from the month counts, already in [newestFirst] order (R93-4).
  List<Entry> visitsTo(String merchant) => _cache.remember((
    'visitsTo',
    merchant,
    _today(),
  ), () => List.unmodifiable(_tallies.visits(merchant, _today())));

  /// Every merchant with how many entries name it and their spending,
  /// most used first: worked out once per change of the entries. Those
  /// used alike, by spending, largest first (`ReportService.merchantsBetween` from the
  /// first day to today).
  List<(String, int, int)> get merchantStats => _cache.remember(
    ('merchantStats', _today()),
    () => List.unmodifiable(
      // In one sort: of more than 32, a second is not sure to leave those
      // used alike in the order of the first.
      _tallies.merchantSpending(_today())..sort((a, b) {
        final byVisits = b.$2.compareTo(a.$2);
        return byVisits != 0 ? byVisits : b.$3.compareTo(a.$3);
      }),
    ),
  );

  /// Every merchant spent at, most used first ([merchantStats]), then
  /// those with no spending yet and some on 預定 entries, in the order
  /// first written: the names 標籤與商家 lists and opens (review 94,
  /// R94-5), as [tags] for tags. A name with no spending, 預定 or not (an
  /// imported salary's 公司), is not shown as 0 visits (review 97,
  /// R97-2); one with income and a 預定 purchase is (review 100, R100-5).
  List<String> get merchants => _cache.remember(('merchants', _today()), () {
    final used = [for (final (name, _, _) in merchantStats) name];
    final counted = used.toSet();
    final planned = _plannedSpendingAt();
    return List<String>.unmodifiable([
      ...used,
      for (final name in _tallies.merchantUses(_today()).keys)
        if (!counted.contains(name) && planned.contains(name)) name,
    ]);
  });

  /// Every merchant written on any entry, the order first written: the
  /// names a rename merges into and 合併到 offers (review 100, R100-5).
  List<String> get merchantNames => _cache.remember((
    'merchantNames',
    _today(),
  ), () => List<String>.unmodifiable(_tallies.merchantUses(_today()).keys));

  /// The merchants of the spending on 預定 entries: read from the months
  /// from today's on, the newest first, those of the past left unread.
  Set<String> _plannedSpendingAt() {
    final today = _today();
    final found = <String>{};
    // Exception to as-of-today: only what is still to come is wanted.
    for (final month in _entries.newestMonths) {
      // A month is newest first: its first entry is its latest.
      if (month.isEmpty) continue;
      if (!month.first.date.isAfter(today)) break;
      for (final e in month) {
        if (countsOn(e.date, today)) break;
        if (e.type == EntryType.expense && e.merchant.isNotEmpty) {
          found.add(e.merchant);
        }
      }
    }
    return found;
  }

  /// Every tag in use, most used first ([tagStats]), then those only on
  /// 預定 entries: the names offered to pick from.
  List<String> get tags => _cache.remember(('tags', _today()), () {
    final used = [for (final (tag, _, _) in tagStats) tag];
    final counted = used.toSet();
    // A tag only on a 預定 entry is still one to pick, in the order
    // first written.
    return [
      ...used,
      for (final tag in _tallies.tagsWritten(_today()))
        if (!counted.contains(tag)) tag,
    ];
  });

  /// Open spending or [income] categories, the most used over this month
  /// and the last first, so a new entry or recurring item starts on the
  /// likely one; a 預定 entry is a use once its day comes. Worked out once
  /// a day per change of the entries or categories.
  List<String> categoriesByUse({required bool income}) =>
      _cache.remember(('categoriesByUse', income, _today()), () {
        // Each month's counts kept with its list: a save counts its
        // month again, not the month before (review 152 R152-2).
        final counts = <String, int>{};
        for (final back in const [0, 1]) {
          final month = monthStart(_today(), -back);
          final uses = _tallies.usesOf(
            month.year,
            month.month,
            _today(),
            income: income,
          );
          for (final MapEntry(:key, :value) in uses.entries) {
            counts[key] = (counts[key] ?? 0) + value;
          }
        }
        final names = [
          for (final c in _categories.forEntries(income: income)) c.name,
        ];
        return List<String>.unmodifiable(
          names..sort((a, b) => (counts[b] ?? 0).compareTo(counts[a] ?? 0)),
        );
      });

  /// Known merchants, most used first: a 預定 entry is a use once its
  /// day comes ([countsOn]), and its merchant is known from the start.
  /// What 記一筆 offers to pick, unlike [merchants], 標籤與商家's.
  List<String> get merchantPicks =>
      _cache.remember(('merchantPicks', _today()), _merchantPicks);

  List<String> _merchantPicks() {
    // Every merchant written is offered to pick, in the order first
    // written; only the uses that count are counted.
    final counts = _tallies.merchantUses(_today());
    return counts.keys.toList()
      ..sort((a, b) => counts[b]!.compareTo(counts[a]!));
  }

  /// The category last used with [merchant], if any.
  String? categoryAt(String merchant) => lastAt(merchant)?.category;

  /// The latest spending at [merchant] that counts today ([countsOn]), if
  /// any: what a new entry there starts from (its category and account).
  /// A 預定 entry is not the latest until its day.
  Entry? lastAt(String merchant) => _cache.remember((
    'lastAt',
    _today(),
  ), () => _tallies.latestSpending(_today()))[merchant];
}
