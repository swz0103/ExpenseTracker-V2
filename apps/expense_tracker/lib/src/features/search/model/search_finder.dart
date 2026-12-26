import 'package:core/money/typed_text.dart' show searchKey;
import 'package:domain/data_exchange.dart' show shopName;

import '../../../core/ledger/ledger.dart'
    show Entry, NameService, Recurring, RecurringReader, SearchService;
import '../../../core/navigation/nav.dart' show AppRoute, SearchKind;

/// A record found: an `entry`, and whether it stands for every entry
/// written as one with it (`merge`), as 紀錄 lists it.
typedef FoundRecord = ({Entry entry, bool merge});

/// A merchant found: its name, how often it was visited and what was
/// spent there, none of either for one only on 預定 entries.
typedef FoundMerchant = ({String name, int visits, int spent});

/// A setting found: its name, the page of 設定 it is on, and the way to
/// it.
typedef FoundSetting = ({String name, String page, AppRoute route});

/// What a search found, each kind in the order it is listed.
final class SearchFound {
  const SearchFound(
    this.words, {
    this.records = const [],
    this.merchants = const [],
    this.recurring = const [],
    this.settings = const [],
    this.amountsLeftOut = false,
  });

  /// What was looked for, as typed; empty while nothing is.
  final String words;
  final List<FoundRecord> records;
  final List<FoundMerchant> merchants;
  final List<Recurring> recurring;
  final List<FoundSetting> settings;

  /// Whether [words] could be an amount, but were not looked for among
  /// the amounts as those are hidden.
  final bool amountsLeftOut;

  /// How many of [kind] were found.
  int count(SearchKind kind) => switch (kind) {
    SearchKind.all =>
      records.length + merchants.length + recurring.length + settings.length,
    SearchKind.records => records.length,
    SearchKind.merchants => merchants.length,
    SearchKind.recurring => recurring.length,
    SearchKind.settings => settings.length,
  };
}

/// Looks for the same words in the records, the merchants, the recurring
/// items and the settings, each by the rule its own page finds by: the
/// records as 紀錄 does and the settings as 設定 does (both handed in), a
/// name as 記一筆's merchants are picked ([searchKey]).
final class SearchFinder {
  const SearchFinder({
    required this.records,
    required this.settings,
    required this.names,
    required this.recurring,
    required this.amountsHidden,
    required this.costs,
  });

  /// The records that hold some words, as 紀錄 lists them, newest first;
  /// those of that very amount too with `amounts`.
  final List<FoundRecord> Function(String words, {required bool amounts})
  records;

  /// The settings of this phone found by some words.
  final List<FoundSetting> Function(String words) settings;
  final NameService names;
  final RecurringReader recurring;

  /// Whether 隱藏金額 is on. A record found by its amount tells it, so
  /// amounts are then not looked through.
  final bool Function() amountsHidden;

  /// Whether some words are what a recurring item comes to.
  final bool Function(String words, Recurring item) costs;

  SearchFound find(String typed) {
    final words = typed.trim();
    final key = searchKey(words);
    if (key.isEmpty) return const SearchFound('');
    final hidden = amountsHidden();
    bool named(Iterable<String> names) =>
        names.any((name) => searchKey(name).contains(key));
    return SearchFound(
      words,
      records: records(words, amounts: !hidden),
      merchants: [
        for (final merchant in _merchants)
          if (named([merchant.name])) merchant,
      ],
      recurring: _runningFirst([
        for (final item in recurring.all)
          // By its amount too, as a record is found (A56, G07).
          if (named([item.name, item.merchant, item.category]) ||
              !hidden && costs(words, item))
            item,
      ]),
      settings: settings(words),
      amountsLeftOut: hidden && SearchService.couldBeAmount(words),
    );
  }

  /// A word to look for from the book itself: the merchant visited most
  /// whose name is short enough for a button (2026-12-25); null when it
  /// has none.
  String? get example =>
      [for (final (name, _, _) in names.merchantStats.take(20)) shopName(name)]
          .where((name) => name.length <= _short)
          .firstOrNull;
  static const _short = 8;

  /// The merchants 標籤與商家 lists, most used first, then those only on
  /// 預定 entries.
  Iterable<FoundMerchant> get _merchants sync* {
    final visited = names.merchantStats;
    for (final (name, visits, spent) in visited) {
      yield (name: name, visits: visits, spent: spent);
    }
    for (final name in names.merchants.skip(visited.length)) {
      yield (name: name, visits: 0, spent: 0);
    }
  }

  /// [items] with those paused after the rest, each in its order.
  static List<Recurring> _runningFirst(List<Recurring> items) => [
    for (final item in items)
      if (item.active) item,
    for (final item in items)
      if (!item.active) item,
  ];
}
