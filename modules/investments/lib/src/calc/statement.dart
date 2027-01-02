import 'dart:math' as math;

import 'package:core/time/calendar_day.dart' show rocYearOffset;
import 'package:domain/data_exchange.dart' show readCsv;
import 'package:domain/pdf.dart' show PdfWords;

import '../model/words.dart' show StatementWords;
import 'stock_names.dart' show stockCodeIn;

// A broker's statement (對帳單), as a PDF's words or a CSV's cells: the
// rows under its headings that buy or sell shares. Nothing is guessed: a
// row whose figures do not say a whole trade is counted, not read.

/// A buy or a sale as a statement has it.
final class StatementTrade {
  const StatementTrade({
    required this.day,
    required this.sell,
    required this.name,
    required this.code,
    required this.shares,
    required this.amount,
    this.price,
    this.fee = 0,
    this.tax = 0,
    this.dayTrade = false,
    this.credit = false,
    this.agrees = true,
    this.settles,
  });

  /// Midnight UTC of the day.
  final DateTime day;
  final bool sell;

  /// The stock as the statement calls it; empty when by its code alone.
  final String name;

  /// Its code, when the statement says it.
  final String? code;
  final int shares;

  /// What the shares came to, before the fee and the tax.
  final int amount;

  /// What a share cost, as the statement writes it; null when it does not.
  /// The [amount] over the [shares] is not it: that lost what was under a
  /// dollar.
  final double? price;
  final int fee;
  final int tax;

  /// A sale closing a position of the same day (沖賣).
  final bool dayTrade;

  /// Whether the broker lent money for it (融資): what is paid for it is
  /// then not what the shares came to.
  final bool credit;

  /// Whether the shares, the price, the charges and what was paid in the
  /// end say the same.
  final bool agrees;

  /// Midnight UTC of the day a statement of one day says it is settled on;
  /// null when it does not say.
  final DateTime? settles;

  /// What makes two rows the same trade.
  Object get key => (day, sell, code ?? name, shares, amount, fee, tax);
}

/// What was read of one or more statements.
final class Statement {
  const Statement(this.trades, {this.unread = 0});

  /// The trades, oldest first.
  final List<StatementTrade> trades;

  /// How many rows of trades could not be read.
  final int unread;

  /// Several files as one: a trade in more than one of them, as where a
  /// year's and a month's both have it, is one; twice in one file is two.
  static Statement together(Iterable<Statement> files) {
    final most = <Object, List<StatementTrade>>{};
    for (final file in files) {
      final here = <Object, List<StatementTrade>>{};
      for (final trade in file.trades) {
        (here[trade.key] ??= []).add(trade);
      }
      here.forEach((key, trades) {
        if (trades.length > (most[key]?.length ?? 0)) most[key] = trades;
      });
    }
    return Statement(
      _byDay([for (final trades in most.values) ...trades]),
      unread: files.fold(0, (sum, file) => sum + file.unread),
    );
  }
}

/// [trades] by day, those of one day in the order written.
List<StatementTrade> _byDay(List<StatementTrade> trades) {
  final at = [for (var i = 0; i < trades.length; i++) i]
    ..sort((a, b) {
      final byDay = trades[a].day.compareTo(trades[b].day);
      return byDay != 0 ? byDay : a - b;
    });
  return [for (final i in at) trades[i]];
}

/// What a column says.
enum _Column { day, kind, code, name, shares, price, fee, tax, amount, paid }

/// What brokers head each column with, spaces left out.
const _headings = {
  _Column.day: StatementWords.day,
  _Column.kind: StatementWords.kind,
  _Column.code: StatementWords.code,
  _Column.name: StatementWords.name,
  _Column.shares: StatementWords.shares,
  _Column.price: StatementWords.price,
  _Column.fee: StatementWords.fee,
  _Column.tax: StatementWords.tax,
  _Column.amount: StatementWords.amount,
  _Column.paid: StatementWords.paid,
};

/// The columns of a line of headings, by where they are; null for a line
/// that heads no trades, which has to say their day as well unless
/// [dayApart].
Map<_Column, T>? _columnsOf<T>(
  Iterable<(String, T)> cells, {
  bool dayApart = false,
}) {
  final found = <_Column, T>{};
  for (final (words, place) in cells) {
    final plain = _plain(words);
    for (final MapEntry(key: column, value: names) in _headings.entries) {
      // The first of a name: a later 手續費 is a part of another's.
      if (names.contains(plain)) found.putIfAbsent(column, () => place);
    }
  }
  final tells =
      (dayApart || found.containsKey(_Column.day)) &&
      found.containsKey(_Column.kind) &&
      found.containsKey(_Column.shares) &&
      (found.containsKey(_Column.name) || found.containsKey(_Column.code)) &&
      (found.containsKey(_Column.price) || found.containsKey(_Column.amount));
  return tells ? found : null;
}

/// A heading's [words] as they are compared.
String _plain(String words) =>
    words.replaceAll(RegExp(r'\s'), '').toUpperCase();

/// The trades on the [pages] of a PDF statement (`linesOf`): the rows
/// under its headings, each word in the column it stands under. The
/// headings hold for the pages after as well. Null when none head trades.
Statement? readStatementPages(List<List<List<PdfWords>>> pages) {
  final reader = _PageReader();
  pages.expand((lines) => lines).forEach(reader.take);
  return reader.read();
}

/// Reads a PDF statement line by line, from the top.
///
/// A statement of one day says it once, in a table of its own over the
/// trades; what was paid may stand a line over the trade it is of, as its
/// heading does over the others.
final class _PageReader {
  final _rows = _Rows();

  /// The line of headings the rows are under, and which is which.
  List<PdfWords>? _headings;
  var _columns = const <_Column, int>{};

  /// What heads the day of all the trades below, until their headings,
  /// and the days it has said.
  PdfWords? _dayOver;
  var _days = <DateTime>{};

  /// What heads the day those are settled on, beside it, and the days it
  /// has said.
  PdfWords? _settledOver;
  var _settled = <DateTime>{};

  /// The last words met that could head what was paid.
  PdfWords? _paidNamed;

  /// What heads what was paid, where that is over the other headings, and
  /// the last such figure no trade has taken yet.
  PdfWords? _paidOver;
  var _paid = '';

  /// How far over the others a heading of the same table may stand.
  static const _headingsHigh = 30.0;

  /// The trades read; null when nothing headed any.
  Statement? read() => _headings == null ? null : _rows.read();

  void take(List<PdfWords> line) {
    final found = _columnsOf([
      for (final (i, words) in line.indexed) (words.text, i),
    ], dayApart: _days.isNotEmpty);
    if (found != null) {
      _begin(line, found);
      return;
    }
    _noteDay(line);
    _notePaid(line);
    if (_headings case final headings?) _takeRow(headings, line);
  }

  /// The rows from here on are under [headings].
  void _begin(List<PdfWords> headings, Map<_Column, int> columns) {
    final paid = _paidNamed;
    final over = paid == null ? null : paid.y - headings.first.y;
    final holds =
        over != null &&
        over > 0 &&
        over <= _headingsHigh &&
        !columns.containsKey(_Column.paid) &&
        !headings.any(paid!.inColumnOf);
    _headings = headings;
    _columns = columns;
    _dayOver = null;
    _settledOver = null;
    _paidOver = holds ? paid : null;
    _paid = '';
  }

  void _noteDay(List<PdfWords> line) {
    PdfWords? headed(List<String> names) =>
        line.where((w) => names.contains(_plain(w.text))).firstOrNull;
    if (headed(StatementWords.tradeDay) case final over?) {
      _dayOver = over;
      _days = {};
      _settledOver = headed(StatementWords.settledDay);
      _settled = {};
      return;
    }
    _days.addAll(_daysUnder(_dayOver, line));
    _settled.addAll(_daysUnder(_settledOver, line));
  }

  static Iterable<DateTime> _daysUnder(PdfWords? over, List<PdfWords> line) =>
      over == null
      ? const []
      : line
            .where(over.inColumnOf)
            .map((words) => _Rows.dayOf(words.text))
            .nonNulls;

  void _notePaid(List<PdfWords> line) {
    for (final words in line) {
      if (StatementWords.paid.contains(_plain(words.text))) _paidNamed = words;
    }
    if (_paidOver case final over?) {
      final under = line.where(over.inColumnOf).firstOrNull;
      if (under != null) _paid = under.text;
    }
  }

  void _takeRow(List<PdfWords> headings, List<PdfWords> line) {
    final cells = <int, String>{};
    for (final words in line) {
      if (_paidOver?.inColumnOf(words) ?? false) continue;
      final under = _under(headings, words);
      cells[under] = '${cells[under] ?? ''}${words.text}';
    }
    String cell(_Column column) => column == _Column.paid && _paidOver != null
        ? _paid
        : cells[_columns[column]] ?? '';
    if (_columns.containsKey(_Column.day)) {
      _rows.take(cell);
    } else if (_rows.takeOn(
      _days.singleOrNull,
      cell,
      settles: _settled.singleOrNull,
    )) {
      _paid = '';
    }
  }
}

/// Which of [headings] the [words] stand under: the one they share the
/// most of their width with, else the nearest.
int _under(List<PdfWords> headings, PdfWords words) {
  var best = 0;
  var most = double.negativeInfinity;
  for (final (i, heading) in headings.indexed) {
    // Below nothing, how far apart the two are.
    final shared =
        math.min(heading.right, words.right) -
        math.max(heading.left, words.left);
    if (shared > most) (best, most) = (i, shared);
  }
  return best;
}

/// The trades of a statement saved as CSV; null when no line of it heads
/// trades.
Statement? readStatementCsv(String text) {
  Map<_Column, int>? columns;
  final rows = _Rows();
  for (final row in readCsv(text)) {
    final found = _columnsOf([for (final (i, cell) in row.indexed) (cell, i)]);
    if (found != null) {
      columns = found;
      continue;
    }
    if (columns == null) continue;
    final at = columns;
    rows.take(
      (column) =>
          at[column] == null ? '' : row.elementAtOrNull(at[column]!) ?? '',
    );
  }
  return columns == null ? null : rows.read();
}

/// The rows of a statement as they are read.
final class _Rows {
  final _trades = <StatementTrade>[];
  var _unread = 0;

  Statement read() => Statement(_byDay(_trades), unread: _unread);

  /// Takes the row whose cells [cell] gives; one that begins with no day,
  /// such as a sum, is none.
  void take(String Function(_Column column) cell) {
    final day = dayOf(cell(_Column.day));
    if (day != null) _keep(_tradeOn(day, cell));
  }

  /// Takes the row whose cells [cell] gives, of a table whose rows do not
  /// say their [day]; null when that is not known, and no trade is read
  /// then. It [settles] on the day said beside that. Returns whether it is
  /// one: a sum says of no stock how it was traded.
  bool takeOn(
    DateTime? day,
    String Function(_Column column) cell, {
    DateTime? settles,
  }) {
    final kind = cell(_Column.kind).trim();
    final isRow =
        kind.isNotEmpty &&
        !_sum.hasMatch(kind) &&
        const [
          _Column.name,
          _Column.code,
          _Column.shares,
        ].any((column) => cell(column).trim().isNotEmpty);
    if (isRow) {
      _keep(day == null ? null : _tradeOn(day, cell, settles: settles));
    }
    return isRow;
  }

  static final _sum = RegExp(StatementWords.sum);

  /// Keeps [trade]; null counts as a row that could not be read.
  void _keep(StatementTrade? trade) {
    if (trade != null) {
      _trades.add(trade);
    } else {
      _unread++;
    }
  }

  static StatementTrade? _tradeOn(
    DateTime day,
    String Function(_Column column) cell, {
    DateTime? settles,
  }) {
    final sell = _sells(cell(_Column.kind));
    final shares = _figure(cell(_Column.shares));
    final price = _figure(cell(_Column.price));
    final told = _figure(cell(_Column.amount));
    final (code, name) = _stockOf(cell(_Column.code), cell(_Column.name));
    if (sell == null ||
        shares == null ||
        shares <= 0 ||
        shares != shares.roundToDouble() ||
        (code == null && name.isEmpty)) {
      return null;
    }
    // A hair more, so 1,000 × 41.3 does not lose the dollar it comes to.
    final worked = price == null ? null : (shares * price + 1e-6).floor();
    final amount = told != null && told > 0 ? told.round() : worked;
    if (amount == null || amount <= 0) return null;
    final fee = (_figure(cell(_Column.fee)) ?? 0).round();
    final tax = (_figure(cell(_Column.tax)) ?? 0).round();
    final paid = _figure(cell(_Column.paid))?.abs().round();
    return StatementTrade(
      day: day,
      sell: sell,
      name: name,
      code: code,
      shares: shares.toInt(),
      amount: amount,
      price: price != null && price > 0 ? price : null,
      fee: fee,
      tax: tax,
      dayTrade: sell && cell(_Column.kind).contains(StatementWords.sameDay),
      credit: cell(_Column.kind).contains(StatementWords.lent),
      settles: settles,
      agrees:
          (worked == null || (worked - amount).abs() <= 1) &&
          (paid == null ||
              paid == 0 ||
              paid == (sell ? amount - fee - tax : amount + fee)),
    );
  }

  /// Whether [kind] is a sale (集賣, 普賣, 零股賣出), or a buy; null for
  /// neither, and for shares borrowed (券賣, 券買), which are not held.
  static bool? _sells(String kind) {
    final plain = kind.trim().toUpperCase();
    if (plain.contains(StatementWords.borrowed)) return null;
    final buys = plain.contains(StatementWords.buys) || plain == 'B';
    final sells = plain.contains(StatementWords.sells) || plain == 'S';
    return buys == sells ? null : sells;
  }

  /// The code and the name of a stock, told apart or in one cell, such as
  /// 0050 元大台灣50 or 元大台灣50(0050).
  static (String?, String) _stockOf(String code, String name) {
    final own = stockCodeIn(code);
    final words = name.trim();
    final first = _codeFirst.firstMatch(words.toUpperCase());
    final last = _codeLast.firstMatch(words.toUpperCase());
    if (first != null && first.end < words.length) {
      return (own ?? first[1], words.substring(first.end).trim());
    }
    if (last != null) {
      return (own ?? last[1], words.substring(0, last.start).trim());
    }
    if (stockCodeIn(words) case final alone?) return (own ?? alone, '');
    return (own, words);
  }

  static final _codeFirst = RegExp(
    r'^(00\d{2,4}[A-Z]?|[1-9]\d{3}[A-Z]?)(?:\s+|[-_/]|(?=[^\x00-\x7f]))',
  );
  static final _codeLast = RegExp(
    r'[(（/\s](00\d{2,4}[A-Z]?|[1-9]\d{3}[A-Z]?)[)）]?$',
  );

  /// The figure [cell] begins with, such as 1,250 in 1,250(收); null for
  /// none.
  static double? _figure(String cell) {
    final match = _number.stringMatch(cell.replaceAll(RegExp(r'[,\s$]'), ''));
    return match == null ? null : double.parse(match);
  }

  static final _number = RegExp(r'-?\d+(?:\.\d+)?');

  /// The day [cell] is, in the years of the Republic (114/03/10) or the
  /// common ones, with or without marks; null for none.
  static DateTime? dayOf(String cell) {
    final match =
        _marked.firstMatch(cell.trim()) ?? _plainDay.firstMatch(cell.trim());
    if (match == null) return null;
    final written = int.parse(match[1]!);
    final year = written < 1000 ? written + rocYearOffset : written;
    final (month, day) = (int.parse(match[2]!), int.parse(match[3]!));
    final date = DateTime.utc(year, month, day);
    return date.month == month && date.day == day ? date : null;
  }

  static final _marked = RegExp(StatementWords.dayMarked);
  static final _plainDay = RegExp(r'^(\d{3,4})(\d{2})(\d{2})$');
}
