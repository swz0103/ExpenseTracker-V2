import 'package:flutter/foundation.dart' show visibleForTesting;

import '../cache/query_cache.dart';
import 'tracked_readers.dart';
import '../models/models.dart';
import '../repositories/account_repository.dart';
import '../repositories/entry_repository.dart';
import 'balance_service.dart';
import 'month_tallies.dart';

import 'package:core/time/utc_days.dart';

/// Sums the screens show: a month's or any stretch of days' income and
/// spending, by category, merchant and tag, and what a person still owes.
/// The names in use (tags, merchants, categories by use) are
/// `NameService`'.
final class ReportService {
  ReportService({
    required EntryReader entries,
    required AccountReader accounts,
    required this._balances,
    required this._cache,
    required this._today,
  }) : _entries = TrackedEntryReader(entries, _cache),
       _accounts = TrackedAccountReader(accounts, _cache);

  final EntryReader _entries;

  /// The whole-book counts, a month at a time.
  late final _tallies = MonthTallies(_entries);
  final AccountReader _accounts;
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
  /// entry of those days: what the tests check the month tallies the
  /// screens read against (`ReportReads.tallyBetween`, review 93, R93-3).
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
  /// what the tests check `NameService.merchantStats` against; the screens read that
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
  /// every entry of those days: what the tests check `NameService.tagStats` against;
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
}
