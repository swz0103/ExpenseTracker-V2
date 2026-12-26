import 'package:core/foundation_values.dart' show Currency;
import 'package:core/money/amount_format.dart' as amount_format show figures;
import 'package:core/money/typed_text.dart' show halfWidth, searchKey;
import 'package:core/time/work_slice.dart';

import '../cache/query_cache.dart';
import '../cache/topic.dart';
import 'tracked_readers.dart';
import '../models/models.dart';
import '../repositories/account_repository.dart';
import '../repositories/entry_repository.dart';

/// The search over every entry written (ledger-reads): what the words
/// typed find, and each month's text worked out ahead between frames.
final class SearchService {
  SearchService({
    required EntryReader entries,
    required AccountReader accounts,
    required this._cache,
  }) : _entries = TrackedEntryReader(entries, _cache),
       _accounts = TrackedAccountReader(accounts, _cache);

  final EntryReader _entries;
  final AccountReader _accounts;
  final QueryCache _cache;

  /// Each entry's words as a search compares them ([searchKey]: 臺 as 台,
  /// full-width as ASCII, no spaces, review 50 4), one line a field,
  /// kept with the entry itself: an entry never changes, so only one new
  /// or edited is worked out again.
  static final _words = Expando<String>('words');

  static String _wordsOf(Entry e) => _words[e] ??= [
    for (final words in [
      e.note,
      e.merchant,
      e.category,
      ...e.tags,
      for (final (category, _) in e.parts)
        if (category != e.category) category,
    ])
      searchKey(words),
  ].join('\n');

  /// Entries of any month whose note, merchant, category, those it is
  /// split into or tags hold [words], or whose amount is [words], as typed
  /// or as the app writes it ([_figures]); newest first. Without [amounts]
  /// the words alone are looked in: while amounts are hidden, an entry
  /// found by its amount would tell it.
  List<Entry> search(String words, {bool amounts = true}) {
    final byAmount = amounts && couldBeAmount(words);
    return _cache.remember(
      ('search', words, byAmount),
      () => _search(words, byAmount: byAmount),
      reads: const {Topic.entries, Topic.accounts},
    );
  }

  /// Whether [words] are looked for among the amounts too: figures, with
  /// a sign, a point or commas or without, full-width ones as well.
  static bool couldBeAmount(String words) =>
      _amountLike.hasMatch(halfWidth(words).trim());

  /// Whether [words] are [amount] as the currency of [account] writes it:
  /// how a record is found by its amount, for what else has one, such as a
  /// recurring item (A56, G07).
  bool isAmount(String words, int amount, String account) {
    final typed = _figures(words);
    final currency = _accounts.byId(account)?.currency ?? homeCode;
    return typed == '$amount' ||
        typed ==
            amount_format.figures(
              amount,
              Currency.scaleOf(currency),
              grouped: false,
            );
  }

  /// The words last searched for, whether among the amounts too, and what
  /// they found.
  (String, bool, List<Entry>)? _last;

  /// Each month's search text, kept with the month's list it was made
  /// from: a change makes a new list of the months it touches only, so a
  /// search after a save works out the text of those months alone.
  static final _texts = Expando<_MonthText>('searchText');

  List<Entry> _search(String typed, {required bool byAmount}) {
    // What is typed read as the entries' words are ([searchKey]), and as
    // an amount with full-width figures in ASCII (review 50 4).
    final lower = searchKey(typed);
    final words = _figures(typed);
    final last = _last;
    final List<Entry> found;
    if (last != null &&
        _cache.readsOf(('search', last.$1, last.$2)) != null &&
        lower.contains(searchKey(last.$1)) &&
        !byAmount) {
      // Typing on, with nothing changed since: whatever text holds the
      // longer words holds the words before, and these are not looked for
      // among the amounts, so what they find is among what those found.
      found = [
        for (final e in last.$3)
          if (_wordsOf(e).contains(lower)) e,
      ];
    } else {
      // Each account's currency, looked up once rather than per entry.
      final currencies = {for (final a in _accounts.all) a.id: a.currency};
      final scales = [
        for (final MapEntry(:key, :value) in currencies.entries)
          '$key:${Currency.scaleOf(value)}',
      ].join('\n');
      found = [];
      // Exception to as-of-today: a search runs over every entry written.
      // Newest month first, each newest first: the order shown.
      for (final month in _entries.newestMonths) {
        final text = _texts[month] ??= _MonthText(month);
        final texts = text.words;
        if (!byAmount) {
          for (var i = 0; i < month.length; i++) {
            if (texts[i].contains(lower)) found.add(month[i]);
          }
          continue;
        }
        final (plain, figures) = text.amounts(currencies, scales);
        for (var i = 0; i < month.length; i++) {
          if (texts[i].contains(lower) ||
              plain[i] == words ||
              figures[i] == words) {
            found.add(month[i]);
          }
        }
      }
    }
    _last = (typed, byAmount, found);
    return found;
  }

  /// Works out, ahead of the first search, each month's search text
  /// ([_MonthText]), newest month first as a search reads them: each
  /// entry's words a [slice] of time at a time, [goOn] awaited
  /// between slices (the app runs each between frames, once the book is
  /// on the screen), and no more once it answers false. Made at the first
  /// letter typed, these held the screen about 0.5 s at 100,000 entries
  /// (WP4-F, PRF-03). A month changed meanwhile is a new list: its text is
  /// worked out again at the search, the others' are kept.
  Future<void> prepareSearch(
    Future<bool> Function() goOn, {
    Duration slice = workSlice,
  }) async {
    if (!await goOn()) return;
    // The months as they stand now: a change makes new lists, never
    // changes these. Exception to as-of-today: a search runs over every
    // entry written.
    final months = _entries.newestMonths.toList();
    final watch = Stopwatch()..start();
    for (final month in months) {
      if (_texts[month] != null) continue;
      for (final e in month) {
        if (watch.elapsed >= slice) {
          if (!await goOn()) return;
          watch.reset();
        }
        _wordsOf(e);
      }
      _texts[month] ??= _MonthText(month);
    }
  }

  /// Words that could be an amount as written, in whole or with decimals.
  static final _amountLike = RegExp(r'^[\d.,\-−]*$');

  /// [typed] as the amounts are compared: without the sign and the commas
  /// the app writes them with, 「−12,000」 being 12000. Commas anywhere else
  /// are left, so half of a figure finds no other: 「12,00」 is not 1200.
  static String _figures(String typed) {
    final words = halfWidth(typed).trim().replaceFirst(RegExp('^[-−]'), '');
    return _grouped.hasMatch(words) ? words.replaceAll(',', '') : words;
  }

  static final _grouped = RegExp(r'^\d{1,3}(,\d{3})+(\.\d*)?$');
}

/// A month's entries as a search reads them, in the month's order: each
/// one's words lower-cased, and, once words that could be an amount are
/// searched for, its amount written plainly and in its currency's
/// figures; worked out once for the month's list.
final class _MonthText {
  _MonthText(this._month)
    : words = [for (final e in _month) SearchService._wordsOf(e)];

  final List<Entry> _month;
  final List<String> words;

  /// Each amount, plainly and in figures, with the accounts' currencies'
  /// scales they were written in.
  (String, List<String>, List<String>)? _amounts;

  /// Each entry's amount, plainly and in its currency's figures, as
  /// [scales] (each account's) write them.
  (List<String>, List<String>) amounts(
    Map<String, String> currencies,
    String scales,
  ) {
    final kept = _amounts;
    if (kept != null && kept.$1 == scales) return (kept.$2, kept.$3);
    final plain = [for (final e in _month) '${e.amount}'];
    final figures = [
      for (final e in _month)
        amount_format.figures(
          e.amount,
          Currency.scaleOf(currencies[e.account] ?? homeCode),
          grouped: false,
        ),
    ];
    _amounts = (scales, plain, figures);
    return (plain, figures);
  }
}
