import 'package:flutter/foundation.dart' show visibleForTesting;

import '../cache/query_cache.dart';
import 'tracked_readers.dart';
import '../models/models.dart';
import '../repositories/account_repository.dart';
import '../repositories/category_repository.dart';
import '../repositories/entry_repository.dart';
import 'balance_service.dart';
import 'month_groups.dart' show TagSums;
import 'month_tallies.dart';

import 'package:core/time/utc_days.dart';

/// Sums the screens show: a month's or any stretch of days' income and
/// spending, by category, merchant and tag, and what a person still owes.
final class ReportService {
  ReportService({
    required EntryReader entries,
    required AccountReader accounts,
    required CategoryReader categories,
    required this._balances,
    required this._cache,
    required this._today,
  }) : _entries = TrackedEntryReader(entries, _cache),
       _accounts = TrackedAccountReader(accounts, _cache),
       _categories = TrackedCategoryReader(categories, _cache);

  final EntryReader _entries;

  /// The whole-book counts, a month at a time.
  late final _tallies = MonthTallies(_entries);
  final AccountReader _accounts;
  final CategoryReader _categories;
  final BalanceService _balances;
  final QueryCache _cache;
  final DateTime Function() _today;

  /// The entries of [year]/[month] that count today ([countsOn]): a
  /// 預定 entry, dated later, counts once its day comes (D25).
  Iterable<Entry> _inMonth(int year, int month) =>
      countedOn(_entries.inMonth(year, month), _today());

  /// Income of a month, dividends included.
  int income(int year, int month) =>
      _tallies.sumsOf(year, month, _today()).income;

  /// Spending of a month, less refunds, with transfer fees; with
  /// [account], only what was spent from it, as its card says (D20):
  /// transfers out, card payments and money lent are not spending.
  int expense(int year, int month, {String? account}) => account == null
      ? _tallies.sumsOf(year, month, _today()).expense
      : _inMonth(year, month)
            .where((e) => e.account == account)
            .fold(0, (total, e) => total + e.spending);

  /// What [entries] earned and spent, of those that count today
  /// ([countedOn]): the sums of a list as shown, where a 預定 entry is
  /// listed, marked, and counted once its day comes (D25).
  ({int income, int expense}) totalsOf(Iterable<Entry> entries) {
    var income = 0;
    var expense = 0;
    for (final e in countedOn(entries, _today())) {
      income += e.earning;
      expense += e.spending;
    }
    return (income: income, expense: expense);
  }

  /// What [entries] moved into and out of [account], each as a positive
  /// amount in its currency, of those that count today ([countedOn]):
  /// each one's change of the account's balance ([BalanceService.effect]).
  /// The sums of a list narrowed to one account; for a person paid for,
  /// what is left of the whole book's is what 代墊與借貸 shows, past
  /// the amount they owed from the start (R159-1).
  ({int inflow, int outflow}) flowOfEntries(
    Iterable<Entry> entries,
    String account,
  ) {
    var inflow = 0;
    var outflow = 0;
    final counted = countedOn(entries, _today());
    for (final e in counted) {
      final change = _balances.effect(e, account);
      if (change > 0) {
        inflow += change;
      } else {
        outflow -= change;
      }
    }
    return (inflow: inflow, outflow: outflow);
  }

  /// Dividends of a month, after the premium withheld.
  int dividends(int year, int month) =>
      _tallies.sumsOf(year, month, _today()).dividends;

  /// What [day] spent, of its entries that count today ([countedOn]); with
  /// [asOf], those that count on that day instead: what the book will
  /// show then, a 預定 entry counted once its day comes (the home widget's
  /// days ahead, R113-1).
  int spentOn(DateTime day, {DateTime? asOf}) => countedOn(
    _entries.onDay(day),
    asOf ?? _today(),
  ).fold(0, (total, e) => total + e.spending);

  /// The entries from [from] to [to], both counted, that count today
  /// ([countsOn]).
  Iterable<Entry> _between(DateTime from, DateTime to) =>
      countedOn(_allBetween(from, to), _today());

  /// The entries from [from] to [to], both counted, read a month at a
  /// time from the month index rather than through every entry.
  Iterable<Entry> _allBetween(DateTime from, DateTime to) sync* {
    for (final m in monthStarts(from, to)) {
      // Exception to as-of-today: read only through _between, which takes it
      // through countedOn.
      for (final e in _entries.inMonth(m.year, m.month)) {
        if (!e.date.isBefore(from) && !e.date.isAfter(to)) yield e;
      }
    }
  }

  /// Spending by category name from [from] to [to], summed from every
  /// entry of those days: what the journal's figures are compared with
  /// (`journal/parity.dart`); the screens read the month tallies
  /// (`ReportReads.tallyBetween`, review 93, R93-3).
  Map<String, int> spendingBetween(DateTime from, DateTime to) {
    final totals = <String, int>{};
    for (final e in _between(from, to)) {
      for (final (name, value) in e.spendingParts) {
        totals[name] = (totals[name] ?? 0) + value;
      }
    }
    return totals;
  }

  /// Spending by merchant from [from] to [to], largest first, with how
  /// many times each was paid, summed from every entry of those days:
  /// what the tests check [merchantStats] against; the screens read that
  /// (review 86, R86-8).
  @visibleForTesting
  List<(String, int, int)> merchantsBetween(DateTime from, DateTime to) {
    final amounts = <String, int>{};
    final counts = <String, int>{};
    for (final e in _between(from, to)) {
      if (e.type != EntryType.expense || e.merchant.isEmpty) continue;
      amounts[e.merchant] = (amounts[e.merchant] ?? 0) + e.spending;
      counts[e.merchant] = (counts[e.merchant] ?? 0) + 1;
    }
    final rows = [
      for (final MapEntry(:key, :value) in amounts.entries)
        (key, counts[key] ?? 0, value),
    ];
    rows.sort((a, b) => b.$3.compareTo(a.$3));
    return rows;
  }

  /// Spending by tag from [from] to [to], largest first, summed from
  /// every entry of those days: what the tests check [tagStats] against;
  /// the screens read that (review 86, R86-8).
  @visibleForTesting
  List<(String, int)> tagsBetween(DateTime from, DateTime to) {
    final totals = <String, int>{};
    for (final e in _between(from, to)) {
      if (e.spending == 0) continue;
      for (final tag in e.tags) {
        totals[tag] = (totals[tag] ?? 0) + e.spending;
      }
    }
    final rows = [
      for (final MapEntry(:key, :value) in totals.entries) (key, value),
    ];
    rows.sort((a, b) => b.$2.compareTo(a.$2));
    return rows;
  }

  /// The day of the first entry, where the book starts.
  DateTime get firstDay => _entries.firstDate ?? _today();

  /// What [person] still owes, payment by payment: each entry that
  /// raised their account's balance (a sum paid for them, as it arrived
  /// in the account's currency), with what is left of it once whatever
  /// lowered the balance (what they paid back, anything else kept on the
  /// account) is taken off, as each came. What they owed from the start
  /// is the oldest sum. A payback goes to the sums it was ticked against
  /// ([Entry.settles], 對方還錢; [TransferDrafts.openingSettled] for what
  /// was owed from the start, review 62, 5), then to the oldest still
  /// owed; what is left over waits for the sums paid for them later.
  /// Those paid off are left out. Newest first, and last what they owed
  /// from the start and still owe ([TransferDrafts.openingOwed], review
  /// 58, 1). Each entry counts what it does to the balance
  /// ([BalanceService.effect]), so what is listed adds up to the balance
  /// whenever it is owed. The entries in [without] are left out, as a
  /// payback being changed sees the book without itself (review 62, 2).
  List<(Entry, int)> owedBy(String person, {Set<String> without = const {}}) =>
      without.isEmpty
      ? _cache.remember((
          'owedBy',
          person,
          _today(),
        ), () => _owedBy(person, without))
      : _owedBy(person, without);

  List<(Entry, int)> _owedBy(String person, Set<String> without) {
    final moves = [
      for (final e in _balances.entriesOf(person).reversed)
        if (countsOn(e.date, _today()) && !without.contains(e.id)) e,
    ];
    final openingId = TransferDrafts.openingOwedId(person);
    // Above nothing: what they paid ahead, for the sums paid for them
    // later. Below: what they owed from the start, the oldest sum.
    var credit = -_accounts.resolve(person).opening;
    final lent = <String>[];
    final entries = <String, Entry>{};
    final left = <String, int>{};
    if (credit < 0) {
      lent.add(openingId);
      left[openingId] = -credit;
      credit = 0;
    }
    // The oldest sum that may still be owed: those before it are paid
    // off, so each payback starts there (review 62, 10).
    var oldest = 0;
    int take(String id, int most) {
      final taken = most < left[id]! ? most : left[id]!;
      left[id] = left[id]! - taken;
      return taken;
    }

    for (final e in moves) {
      final change = _balances.effect(e, person);
      if (change > 0) {
        lent.add(e.id);
        entries[e.id] = e;
        left[e.id] = change;
        if (credit > 0) credit -= take(e.id, credit);
        continue;
      }
      var paid = -change;
      for (final ticked in e.settles) {
        if (paid == 0) break;
        final id = TransferDrafts.namesOpening(ticked) ? openingId : ticked;
        if (left.containsKey(id)) paid -= take(id, paid);
      }
      while (paid > 0 && oldest < lent.length) {
        paid -= take(lent[oldest], paid);
        if (left[lent[oldest]] == 0) oldest++;
      }
      credit += paid;
    }
    final openingLeft = left[openingId] ?? 0;
    return [
      for (final id in lent.reversed)
        if (id != openingId && left[id]! > 0) (entries[id]!, left[id]!),
      if (openingLeft > 0)
        (
          // Dated for its order only, the oldest: no day is known for it,
          // and TransferDrafts.lentOn gives none (R136-2).
          TransferDrafts.openingOwed(
            person,
            date: moves.isEmpty ? _today() : moves.first.date,
            amount: openingLeft,
          ),
          openingLeft,
        ),
    ];
  }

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
  /// used alike, by spending, largest first ([merchantsBetween] from the
  /// first day to today).
  List<(String, int, int)> get merchantStats => _cache.remember(
    ('merchantStats', _today()),
    () => List.unmodifiable(
      _tallies.merchantSpending(_today())
        ..sort((a, b) => b.$3.compareTo(a.$3))
        ..sort((a, b) => b.$2.compareTo(a.$2)),
    ),
  );

  /// Every merchant spent at, most used first ([merchantStats]), then
  /// those with no spending yet and some on 預定 entries, in the order
  /// first written: the names the 商家 tab lists and opens (review 94,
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
}
