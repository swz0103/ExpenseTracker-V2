import 'dart:collection' show SplayTreeMap;

import 'package:ledger_entries/model.dart';

import '../model/import_book.dart';
import 'book_matches.dart';
import 'import_lines.dart';

/// What of the spending of the book and of a file is still to give back,
/// and which of it a refund that names none takes back (rule 3 of the
/// matching).
final class FileRefunds {
  FileRefunds(this._book, this._matches);

  final ImportBook _book;
  final BookMatches _matches;

  /// The entries read by their 編號 in the file, for a later refund.
  final byFileId = <String, Entry>{};

  /// The entries of the file so far, in the order made.
  final _made = <Entry>[];

  /// Refunds already given against spending in this file, by its id.
  final _refunded = <String, int>{};

  /// The refunds read, by the id of the spending each gives back to, in
  /// the order read: not a pass over the lines read a refund (R86-2).
  final _refundsRead = <String, List<Entry>>{};

  /// The spending a refund without a 退款對象 may take back, by account
  /// (`(account, null)`) and by account and shop (`(account, shop)`):
  /// the book's, then this file's as each is read, the oldest day first
  /// and in that order within a day. Made once, on the first such refund,
  /// so a file of refunds is not a pass over the book a line (review 86,
  /// R86-2).
  Map<(String, String?), _ByDay>? _spendingIndex;

  /// Notes [e], made of a line of the file.
  void add(Entry e) {
    if (e.refundOf case final of?) {
      _refunded[of] = (_refunded[of] ?? 0) + e.amount;
      (_refundsRead[of] ??= []).add(e);
    }
    _made.add(e);
    if (_spendingIndex case final index? when isSpending(e)) _place(index, e);
  }

  /// Spending a refund may take back.
  static bool isSpending(Entry e) => e.type == EntryType.expense && !e.isRefund;

  /// The refunds of [spending] in the book and in this file.
  List<Entry> of(Entry spending) => [
    ..._book.refundsOf(spending.id),
    ...?_refundsRead[spending.id],
  ];

  /// How much of [spending] is left to give back.
  int left(Entry spending) {
    final inBook = _book.entry(spending.id) == null
        ? spending.amount
        : _book.refundable(spending);
    return inBook - (_refunded[spending.id] ?? 0);
  }

  /// The latest spending on [account], at [shop] unless null, up to [day]
  /// with [amount] left to give back; of one day's, the first written, the
  /// book's before this file's. Each day's in turn, the latest first,
  /// stopping at the first found.
  Entry? latest(String account, String? shop, DateTime day, int amount) {
    final spent = _index[(account, shop)];
    if (spent == null) return null;
    for (
      var at = spent.containsKey(day) ? day : spent.lastKeyBefore(day);
      at != null;
      at = spent.lastKeyBefore(at)
    ) {
      for (final e in spent[at]!) {
        // Never the spending a positive 支出 was booked as (review 105,
        // R105-1): that line's, not a purchase to take back.
        if (!_matches.readAsSpending(e) && left(e) >= amount) return e;
      }
    }
    return null;
  }

  /// The book's purchases at [shop] the line of [day], [account], [amount]
  /// and [note] would have been booked as ([sameEntryKey]), with no mark
  /// and nothing given back of them yet, in the order written.
  List<Entry> twins(
    String account,
    String shop,
    DateTime day,
    int amount,
    String note,
  ) {
    final spent = _index[(account, shop)]?[day];
    if (spent == null) return const [];
    final key = sameEntryKey(
      Entry(
        id: '',
        date: day,
        type: EntryType.expense,
        amount: amount,
        account: account,
        note: note,
      ),
    );
    return [
      for (final e in spent)
        if (e.mark == null &&
            sameEntryKey(e) == key &&
            _book.entry(e.id) != null &&
            _book.refundsOf(e.id).isEmpty &&
            (_refunded[e.id] ?? 0) == 0)
          e,
    ];
  }

  Map<(String, String?), _ByDay> get _index =>
      _spendingIndex ??= _indexSpending();

  /// The book's spending and this file's so far, by day, the order written
  /// kept within a day.
  Map<(String, String?), _ByDay> _indexSpending() {
    final index = <(String, String?), _ByDay>{};
    // Exception to as-of-today: a refund may take back spending of any
    // day written.
    for (final e in _book.entries.followedBy(_made)) {
      if (isSpending(e)) _place(index, e);
    }
    return index;
  }

  /// [spending] put in [index] under its account and its shop, after the
  /// spending of its day already there.
  static void _place(Map<(String, String?), _ByDay> index, Entry spending) {
    for (final key in [
      (spending.account, null),
      (spending.account, spending.merchant),
    ]) {
      ((index[key] ??= _ByDay())[spending.date] ??= []).add(spending);
    }
  }
}

/// Spending by its day, the days in order: one list of [FileRefunds]'
/// index of what a refund may take back.
typedef _ByDay = SplayTreeMap<DateTime, List<Entry>>;
