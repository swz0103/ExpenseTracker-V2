import 'package:domain/pdf.dart' show PdfWords;
import 'package:ledger_entries/model.dart' show homeCode;

import '../model/words.dart';

/// A line of a card's bill, as the bank wrote it: null for an [amount] or
/// a day that cannot be read, and all of it in the bank's own [words].
final class BillLine {
  const BillLine({
    required this.amount,
    required this.day,
    required this.shop,
    required this.words,
    this.lastFour,
    this.abroad = false,
    this.charge = false,
    this.whole,
  });

  /// In NT$; below nothing for money given back.
  final int? amount;

  /// The day the money was spent; of one of several instalments, the day
  /// this one was charged.
  final DateTime? day;

  /// The shop, or what the bank charges for ([charge]), without which
  /// instalment it is or which purchase it is for.
  final String shop;

  final String? lastFour;

  /// Whether it was in another currency: what it came to in NT$ was not
  /// yet known on the day.
  final bool abroad;

  /// Whether it is the bank's own, such as a fee or interest.
  final bool charge;

  /// Of one of several instalments, the purchase they pay for.
  final ({DateTime day, int amount})? whole;

  final String words;
}

/// A card's bill: its `lines`, without what was paid on the last one, and
/// how much more its total says than they add up to (`off`); null where a
/// figure that takes is missing.
typedef CardBill = ({List<BillLine> lines, int? off});

/// The bill on the [pages] of 國泰世華's file ([BillWords]), sent on [sent];
/// null for a file laid out some other way.
CardBill? billOn(List<List<List<PdfWords>>> pages, {required DateTime sent}) {
  final table = _Table(sent);
  final lines = [for (final page in pages) ...page];
  for (final (i, line) in lines.indexed) {
    table.read(line, below: i + 1 < lines.length ? lines[i + 1] : const []);
  }
  return table.bill;
}

/// Where the columns of the bill's table stand: under the words at their
/// heads, wherever a page puts them.
typedef _Heads = ({
  PdfWords day,
  PdfWords what,
  PdfWords? amount,
  PdfWords? posted,
  PdfWords? card,
  PdfWords? country,
  PdfWords? currency,
});

/// The instalments' own table, further on: the day and the whole of each
/// purchase, by its name and which instalment it is at.
typedef _PlanHeads = ({PdfWords day, PdfWords what, PdfWords total});

final class _Table {
  _Table(this._sent);

  final DateTime _sent;

  _Heads? _heads;
  _PlanHeads? _plans;
  var _seen = false;
  final _lines = <_Row>[];
  final _wholes = <String, ({DateTime day, int amount})>{};
  int? _before;
  int? _total;
  var _paid = 0;

  void read(List<PdfWords> line, {required List<PdfWords> below}) {
    if (_named(line, BillWords.day) case final day?) {
      _startAt(day, line, below);
    } else if (_plans case final heads?) {
      _readPlan(line, heads);
    } else if (_heads case final heads?) {
      _readRow(line, heads);
    }
  }

  /// A row of heads: of the purchases, of the instalments, or of a table
  /// that is not read.
  void _startAt(PdfWords day, List<PdfWords> line, List<PdfWords> below) {
    _heads = null;
    _plans = null;
    if (_named(line, BillWords.what) case final what?) {
      _seen = true;
      _heads = (
        day: day,
        what: what,
        amount: _named(line, BillWords.amount),
        currency: _named(line, BillWords.currency),
        posted: _named(below, BillWords.posted),
        card: _named(below, BillWords.card),
        country: _named(below, BillWords.country),
      );
    } else if ((_named(line, BillWords.plan), _named(line, BillWords.whole))
        case (final what?, final total?)) {
      _plans = (day: day, what: what, total: total);
    }
  }

  void _readRow(List<PdfWords> line, _Heads heads) {
    final what = _under(line, heads.what);
    final amount = _amountOf(_under(line, heads.amount));
    final day = _under(line, heads.day);
    if (!_monthDay.hasMatch(day)) {
      switch (what) {
        case BillWords.before:
          _before = amount;
        case BillWords.paid:
          // What was paid on the last bill stands over it.
          _paid = _lines.length;
        case BillWords.total:
          _total = amount;
          _heads = null;
      }
      return;
    }
    final currency = _under(line, heads.currency);
    _lines.add((
      amount: amount,
      day: _dayOf(day),
      posted: _dayOf(_under(line, heads.posted)),
      what: what,
      card: _under(line, heads.card),
      abroad: currency.isNotEmpty && currency != homeCode,
      charge: _under(line, heads.country).isEmpty,
      words: [for (final w in line) w.text.trim()].join(' '),
    ));
  }

  void _readPlan(List<PdfWords> line, _PlanHeads heads) {
    final day = _yearMonthDay.firstMatch(_under(line, heads.day));
    final amount = _amountOf(_under(line, heads.total));
    if (day == null || amount == null) return;
    final year = _firstYear + int.parse(day[1]!);
    final month = int.parse(day[2]!);
    final date = int.parse(day[3]!);
    _wholes[_under(
      line,
      heads.what,
    ).replaceFirstMapped(_planPart, (m) => ' ${m[1]}/${m[2]}')] = (
      day: DateTime.utc(year, month, date),
      amount: amount,
    );
  }

  CardBill? get bill {
    if (!_seen) return null;
    final all = [for (final row in _lines) row.amount, _before];
    return (
      lines: [for (final row in _lines.skip(_paid)) _lineOf(row)],
      off: switch (_total) {
        final total? when !all.contains(null) => all.fold<int>(
          total,
          (left, amount) => left - amount!,
        ),
        _ => null,
      },
    );
  }

  BillLine _lineOf(_Row row) {
    final part = _part.firstMatch(row.what);
    var shop = part == null
        ? row.what
        : row.what.substring(0, part.start).trimRight();
    if (row.charge) shop = shop.replaceFirst(_whichFor, '').trimRight();
    return BillLine(
      amount: row.amount,
      day: part == null ? row.day : row.posted ?? row.day,
      shop: shop,
      lastFour: _four.hasMatch(row.card) ? row.card : null,
      abroad: row.abroad,
      charge: row.charge,
      whole: _wholes[row.what],
      words: row.words,
    );
  }

  /// The last [written] day (`12/05`) before the bill was sent: it says no
  /// year. Null for one that is none of the calendar's.
  DateTime? _dayOf(String written) {
    final found = _monthDay.firstMatch(written);
    if (found == null) return null;
    final month = int.parse(found[1]!);
    final date = int.parse(found[2]!);
    for (final year in [_sent.year, _sent.year - 1]) {
      final day = DateTime.utc(year, month, date);
      if (day.month == month && !day.isAfter(_sent)) return day;
    }
    return null;
  }

  static PdfWords? _named(List<PdfWords> line, String head) =>
      line.where((w) => w.text.trim() == head).firstOrNull;

  /// What [line] has under [head]; nothing where it has no such column.
  static String _under(List<PdfWords> line, PdfWords? head) => [
    if (head != null)
      for (final words in line)
        if (words.inColumnOf(head)) words.text.trim(),
  ].join(' ');

  static int? _amountOf(String written) => _amount.hasMatch(written)
      ? int.tryParse(written.replaceAll(',', ''))
      : null;

  /// The year before the first of the Republic's, which bills count from.
  static const _firstYear = 1911;

  static final _amount = RegExp(r'^-?\d[\d,]*$');
  static final _four = RegExp(r'^\d{4}$');
  static final _monthDay = RegExp(r'^(\d{2})/(\d{2})$');
  static final _yearMonthDay = RegExp(r'^(\d{2,3})/(\d{2})/(\d{2})$');

  /// Which instalment of how many, at the end of a line's words.
  static final _part = RegExp(r'\s*\d{1,2}/\d{1,2}$');
  static final _planPart = RegExp(r'\s*(\d{1,2})-(\d{1,2})$');

  /// Which purchase a fee is for, after its name.
  static final _whichFor = RegExp(r'\s*[-－].*$');
}

/// A row of the table as it stands.
typedef _Row = ({
  int? amount,
  DateTime? day,
  DateTime? posted,
  String what,
  String card,
  bool abroad,
  bool charge,
  String words,
});
