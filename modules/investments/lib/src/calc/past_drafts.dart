import 'dart:math' show max;

import 'package:ledger_entries/model.dart';

import 'statement.dart';
import 'stock_names.dart';

/// A trade to add to 過往投資, as an [Entry] no account of the person's
/// moves for: of [code], on [day], or on a day not remembered when null,
/// which [undated] then says where to put; its [price] is kept where the
/// [amount] does not tell it.
Entry pastTrade({
  required String id,
  required EntryType type,
  required String code,
  required int shares,
  required DateTime? day,
  required DateTime Function() undated,
  int amount = 0,
  int fee = 0,
  int tax = 0,
  bool split = false,
  bool dayTrade = false,
  double? price,
}) => Entry(
  id: id,
  date: day ?? undated(),
  type: type,
  amount: amount,
  account: pastInvestmentsId,
  category: type == EntryType.dividend ? dividendCategory : investmentCategory,
  holding: code,
  shares: shares,
  fee: fee,
  tax: tax,
  split: split,
  dayTrade: dayTrade,
  price: price,
  mark: day == null ? EntryMark.undated : null,
);

/// A row of a statement as the page lists it: what stock it is taken for,
/// and whether the book has it already.
final class StatementRow {
  const StatementRow(this.trade, {required this.code, required this.known});

  final StatementTrade trade;

  /// The stock's code: the statement's own, or the one its name is
  /// listed under; null while it is not found.
  final String? code;

  /// Whether the book has this trade already.
  final bool known;

  /// Whether it is ticked to begin with: new, of a stock known, its
  /// figures agreeing.
  bool get ready => !known && code != null && trade.agrees;
}

/// The rows of [found] against the book: each stock's code by [names], or
/// by [told], what the person said a name is; and which of them the book
/// has, given the trades it holds of a stock ([tradesOf]). Each trade of
/// the book stands for one row.
List<StatementRow> statementRows(
  Statement found, {
  required StockNames names,
  required Map<String, String> told,
  required List<Entry> Function(String code) tradesOf,
}) {
  final left = <String, List<Entry>>{};
  return [
    for (final trade in found.trades)
      () {
        final code = trade.code ?? told[trade.name] ?? names.codeOf(trade.name);
        if (code == null) return StatementRow(trade, code: null, known: false);
        final trades = left[code] ??= [...tradesOf(code)];
        final at = trades.indexWhere((e) => _same(e, trade));
        if (at >= 0) trades.removeAt(at);
        return StatementRow(trade, code: code, known: at >= 0);
      }(),
  ];
}

/// Whether the book's [e] is [trade]: the same day, way and shares, for
/// the same sum but for a hundredth of it, as one typed with its fee in
/// the price or a rounded price is. One whose day was not remembered is
/// told by its shares and sum.
bool _same(Entry e, StatementTrade trade) =>
    e.type == (trade.sell ? EntryType.sell : EntryType.buy) &&
    (e.isUndated || e.date == trade.day) &&
    e.shares == trade.shares &&
    (e.amount - trade.amount).abs() * 100 <= max(100, trade.amount);

/// The entries of the [rows] ticked, each under an id [newId] gives.
List<Entry> statementEntries(
  Iterable<StatementRow> rows, {
  required String Function() newId,
}) => [
  for (final StatementRow(:trade, :code) in rows)
    if (code != null)
      pastTrade(
        id: newId(),
        type: trade.sell ? EntryType.sell : EntryType.buy,
        code: code,
        shares: trade.shares,
        day: trade.day,
        undated: () => trade.day,
        amount: trade.amount,
        price: trade.price,
        fee: trade.fee,
        tax: trade.tax,
        dayTrade: trade.dayTrade,
      ),
];
