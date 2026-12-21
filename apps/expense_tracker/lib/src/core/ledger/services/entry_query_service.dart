import 'package:ledger_entries/rules.dart'
    show RefundCarry, RefundsCarried, carryRefunds;

import '../cache/query_cache.dart';
import 'month_groups.dart';
import 'month_tallies.dart';
import 'tracked_readers.dart';
import '../models/models.dart';
import '../repositories/account_repository.dart';
import '../repositories/entry_repository.dart';

/// Questions asked of single entries and of the entries as a whole:
/// what is usual, an entry's group, trades and refunds. The
/// names in use, what a merchant was last used with among them, are
/// `NameService`'s; the search is `SearchService`'s.
final class EntryQueryService {
  EntryQueryService({
    required EntryReader entries,
    required AccountReader accounts,
    required this._cache,
    required this._today,
  }) : _entries = TrackedEntryReader(entries, _cache),
       _accounts = TrackedAccountReader(accounts, _cache);

  final EntryReader _entries;

  /// The whole-book counts, a month at a time.
  late final _tallies = MonthTallies(_entries);
  final AccountReader _accounts;
  final QueryCache _cache;
  final DateTime Function() _today;

  /// The last day each account was used on, as the one an entry is of or
  /// the one it moves money to, among the entries that count today; an
  /// account never used is not in it. Worked out once per change of the
  /// entries and per day.
  Map<String, DateTime> get lastUsedOn => _cache.remember((
    'lastUsedOn',
    _today(),
  ), () => _tallies.lastUsedOn(_today()));

  /// How far back what was done lately reaches: [usual], [usualTransfers].
  static const _recent = Duration(days: 90);

  /// The entries that count today from [_recent] ago, alike under [kind]
  /// (and [keep] of the key) at least [least] times, the most often
  /// first, at most [most]: each as its latest, of the latest day the
  /// last written. Put together from each month's groups, not a pass over
  /// 90 days (review 152 R152-2); as often, in the order each was first
  /// written.
  List<Entry> _alike(
    Alike kind, {
    bool Function(Object key)? keep,
    required int least,
    required int most,
  }) {
    final today = _today();
    final found = _tallies.alikeSince(kind, today.subtract(_recent), today);
    final keys = [
      for (final MapEntry(:key, :value) in found.entries)
        if (value.count >= least && (keep?.call(key) ?? true)) key,
    ]..sort((a, b) => found[a]!.first.compareTo(found[b]!.first));
    keys.sort((a, b) => found[b]!.count.compareTo(found[a]!.count));
    return [for (final key in keys.take(most)) found[key]!.latest];
  }

  /// Spending recorded alike at least three times in the last 90 days
  /// (the same category, merchant and account), the most often first, at
  /// most [most]: each as its latest entry, which 記一筆 offers to start
  /// from with one tap. Refunds, splits, instalments and a home's share
  /// are left out ([Alike.keyOf]).
  ///
  /// With [income], income instead, refunds left out. Only entries that
  /// count today ([countsOn]): a 預定 entry is not recent.
  List<Entry> usual({int most = 6, bool income = false}) => _cache.remember(
    ('usual', _today(), most, income),
    () => _alike(income ? Alike.income : Alike.spending, least: 3, most: most),
  );

  /// Transfers made alike again and again lately, the most made first:
  /// the same two accounts and amount, two times or more in 90 days.
  /// Money lent and paid back has its own tab and is left out, and so is
  /// a 預定 transfer ([countsOn]), which is not recent.
  List<Entry> usualTransfers({int most = 4}) => _cache.remember(
    ('usualTransfers', _today(), most),
    () => _alike(
      Alike.transfers,
      // The accounts' kinds read now, not kept with the months: an
      // account's kind may change with no entry changed.
      keep: (key) => switch (key) {
        (final String from, final String to, _) =>
          _accounts.resolve(from).kind != AccountKind.receivable &&
              _accounts.resolve(to).kind != AccountKind.receivable,
        _ => false,
      },
      least: 2,
      most: most,
    ),
  );

  /// Every entry written as one with [entry]: a spending first, then
  /// what was paid in it for others; [entry] alone when it has no group.
  List<Entry> groupOf(Entry entry) {
    final group = entry.group;
    if (group == null) return [entry];
    // Exception to as-of-today: a group's members are looked up, 預定 or not.
    final members = _entries.inGroup(group);
    if (members.isEmpty) return [entry];
    return [...members]..sort(
      (a, b) => (a.type == EntryType.expense ? 0 : 1).compareTo(
        b.type == EntryType.expense ? 0 : 1,
      ),
    );
  }

  /// The entry that stands for its group in a list: the spending, or the
  /// first of the group when it has none.
  Entry groupLead(Entry entry) => groupOf(entry).first;

  /// One of a group that its lead stands for in a list.
  bool isGroupTail(Entry entry) =>
      entry.group != null && groupLead(entry).id != entry.id;

  /// Every trade and dividend of [code], newest first.
  List<Entry> tradesOf(String code) =>
      // Exception to as-of-today: a holding's list shows every trade, 預定
      // ones marked.
      [...tradesInBookOrder(code)]..sort(newestFirst(_entries));

  /// Every entry of [code] (its trades and dividends) in the order the
  /// book keeps them, which is how a replay orders those of one day:
  /// read from the stock's index, which follows each change.
  List<Entry> tradesInBookOrder(String code) =>
      // Exception to as-of-today: every one written; the caller takes
      // them through countedOn.
      _entries.ofHolding(code);

  /// Whether any trade or dividend, planned ones too, is on [account]:
  /// read from the account's own index, not the whole book (review 138
  /// R138-6). Not from the stocks' index: a trade with no stock code, as
  /// an old file or an import may hold though `MissingHolding` turns one
  /// away now, is in none of it, and the account would read as never
  /// traded on (review 146 LOW-6).
  // Exception to as-of-today: a planned trade too says the account trades.
  bool tradesOn(String account) => _entries
      .ofAccount(account)
      .any((e) => e.isInvestment && e.account == account);

  /// The spending [refund] gives back, while the book holds it; null for
  /// an entry that is not a refund, or none.
  Entry? originalOf(Entry? refund) => switch (refund?.refundOf) {
    final String id => _entries.byId(id),
    null => null,
  };

  /// What keeping [spending] in place of the entry of its id makes of
  /// the refunds the book keeps of it, those of [except] left out (they
  /// are being written too): carried along, or refused (D126,
  /// [carryRefunds]). Nothing to carry for a new entry or anything but
  /// spending.
  RefundCarry refundsAfter(Entry spending, {Set<String> except = const {}}) {
    final was = _entries.byId(spending.id);
    if (was == null ||
        was.type != EntryType.expense ||
        spending.type != EntryType.expense) {
      return const RefundsCarried([]);
    }
    return carryRefunds(
      was,
      spending,
      [
        for (final r in _entries.refundsOf(spending.id))
          if (!except.contains(r.id)) r,
      ],
      toCard: _accounts.byId(spending.account)?.kind == AccountKind.card,
      sameCurrency:
          _accounts.byId(was.account)?.currency ==
          _accounts.byId(spending.account)?.currency,
    );
  }

  /// How much of [original] has been refunded.
  int refunded(Entry original) => original.amount - refundable(original);

  /// How much of [original] is left to refund.
  int refundable(Entry original) =>
      original.amount - _entries.refundedTotal(original.id);
}
