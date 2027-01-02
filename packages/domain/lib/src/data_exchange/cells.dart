// Exception to shared words: the words a cell of the app's CSV holds
// are a file format; they keep their spelling whatever the screens say.
import 'package:core/foundation_values.dart' show BusinessDate, Currency;
import 'package:core/money/amount_format.dart' show figures, trimmedDecimals;
import 'package:core/money/amount_parser.dart';
import 'package:core/money/price.dart' show priceScale;

import 'import_day.dart';

/// How a cell of the app's CSV is read and written: what a column holds
/// ([ExchangeColumn.cell]). Each kind reads what it writes back to the
/// same value.
sealed class CellCodec {
  const CellCodec();
}

/// A day: written as 2026-03-05, read by the import's one rule
/// ([readImportDay]).
final class DayCell extends CellCodec {
  const DayCell();

  ImportDay read(String text, {BusinessDate? latest}) =>
      readImportDay(text, latest: latest);

  String write(BusinessDate day) => day.toString();
}

/// An amount in the smallest unit of the currency it is read in: written
/// as typed into a field (`1234.50`, `300`); `1,200` and `NT$ 120` read
/// as written, more decimals than the currency has rounded. What could be
/// read more than one way, such as `1.234,50` or `1 200`, is refused with
/// its reason rather than guessed at.
///
/// An amount may name its currency first, by its code (`USD 12.50`): the
/// app writes one for every amount kept in a currency other than NT\$
/// (`coded`), so its own file says what each amount is in and reads back
/// as it was. [codeOf] finds the code; [read] reads past it, and
/// refuses an amount whose code is not the currency it is read in
/// ([AmountProblem.otherCurrency]): `USD 12.50` is never 13 NT\$.
final class AmountCell extends CellCodec {
  const AmountCell();

  AmountResult read(String text, String currency) {
    final trimmed = text.trim();
    final code = codeOf(trimmed);
    if (code != null && code != currency) {
      return const AmountRefused(AmountProblem.otherCurrency);
    }
    var number = code == null ? trimmed : trimmed.replaceFirst(_code, '');
    // An accountant's negative, `(1,200)` or `1,200-`, with
    // NT$ before it or inside it, `NT$(1,200)` or `(NT$1,200)`:
    // NT$ read past once.
    final bare = number.replaceFirstMapped(_dollar, (m) => m[1]!);
    final stripped = bare != number;
    number = switch (_negative.firstMatch(bare)) {
      final m? => '-${m[1] ?? m[2]}',
      null => bare,
    };
    return parseAmount(
      stripped ? number : number.replaceFirstMapped(_dollar, (m) => m[1]!),
      scale: Currency.scaleOf(currency),
      decimals: Decimals.round,
    );
  }

  /// [minor] in [currency], after its code when [coded]; empty for none.
  String write(int? minor, String currency, {bool coded = false}) {
    if (minor == null) return '';
    final number = figures(minor, Currency.scaleOf(currency), grouped: false);
    return coded ? '$currency $number' : number;
  }

  /// The currency [text] names before its number (one the app offers,
  /// [Currency.supported]); null when it names none.
  static String? codeOf(String text) {
    final code = _code.firstMatch(text.trim())?[1];
    return Currency.supported.contains(code) ? code : null;
  }

  static final _code = RegExp(r'^([A-Z]{3})\s+');
  static final _negative = RegExp(r'^\(([^()\-−]+)\)$|^([^()\-−]+)-$');
  static final _dollar = RegExp(r'^([-−+]?)\s*(?:NT)?\$\s*');
}

/// Words as they are: a name, a note, an id.
final class TextCell extends CellCodec {
  const TextCell();

  String read(String text) => text;

  String write(String? words) => words ?? '';
}

/// A whole count, such as shares or instalments: empty for 0, thousands
/// commas read.
final class CountCell extends CellCodec {
  const CountCell();

  /// The count written; 0 for an empty cell, null for one that is not a
  /// whole number of none or more (a count is never below zero).
  int? read(String text) {
    final digits = text.replaceAll(',', '').trim();
    if (digits.isEmpty) return 0;
    final count = int.tryParse(digits);
    return count == null || count < 0 ? null : count;
  }

  String write(int count) => count == 0 ? '' : '$count';
}

/// What a share was traded at, in NT\$: a plain decimal to the step a quote
/// is written in ([priceScale]), such as `96.35`; empty for none. Commas
/// and `NT\$` are read as in an amount, more decimals rounded to the step.
final class PriceCell extends CellCodec {
  const PriceCell();

  /// The price written; 0 for an empty cell, null for one that is no
  /// number.
  double? read(String text) {
    if (text.trim().isEmpty) return 0;
    final steps = parseAmount(
      text.trim().replaceFirstMapped(AmountCell._dollar, (m) => m[1]!),
      scale: _decimals,
      decimals: Decimals.round,
    ).minorOrNull;
    return steps == null ? null : steps / priceScale;
  }

  String write(double? price) =>
      price == null ? '' : trimmedDecimals(price, _decimals, grouped: false);

  /// The decimals of a step of [priceScale]: 4 for 1/10,000.
  static final _decimals = '$priceScale'.length - 1;
}

/// Yes or no: written 是 or left empty.
final class FlagCell extends CellCodec {
  const FlagCell();

  /// Whether the cell says yes; null for words that say neither.
  bool? read(String text) => switch (text.trim().toLowerCase()) {
    '' || '否' || 'false' || '0' || 'n' || 'no' => false,
    '是' || 'true' || '1' || 'y' || 'yes' => true,
    _ => null,
  };

  String write(bool yes) => yes ? _yes : '';

  static const _yes = '是';
}

/// Labels: written 家用、早餐; read split at 、 or ; when the cell has
/// them, so a tag may hold a space, else at spaces, as typed by hand.
/// A tag written twice is read once, where first written,
/// as an entry carries each tag once.
///
/// A tag holding 、, ; or ； is written with a \ before each, and a \ of
/// it as \\ ([_escape]), so it reads back whole. A cell with
/// no \ before one of them is read as files written before were.
final class TagsCell extends CellCodec {
  const TagsCell();

  List<String> read(String text) => [
    ...{
      for (final t
          in _isEscaped(text, _separators)
              ? _splitEscaped(text, _separators)
              : text.split(
                  RegExp(text.contains(RegExp('[;；、]')) ? r'[;；、]+' : r'\s+'),
                ))
        if (t.trim().isNotEmpty) t.trim(),
    },
  ];

  /// [tags] joined by 、; a single tag holding a space gets a 、 after it,
  /// so it is read back whole, not split at the space. Each tag escaped
  /// when, written as it is, they would not read back.
  String write(List<String> tags) {
    final plain = _joined(tags);
    if (_same(read(plain), tags)) return plain;
    return _joined([for (final t in tags) _escape(t, _separators)]);
  }

  static String _joined(List<String> tags) {
    final joined = tags.join('、');
    return tags.length == 1 && _space.hasMatch(joined) ? '$joined、' : joined;
  }

  static const _separators = '、;；';
  static final _space = RegExp(r'\s');
}

bool _same(List<Object> a, List<Object> b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// [text] with a \ before each \ and each of [separators] it holds, so it
/// is read whole between them ([_splitEscaped]).
String _escape(String text, String separators) {
  final out = StringBuffer();
  for (final c in text.split('')) {
    if (c == r'\' || separators.contains(c)) out.write(r'\');
    out.write(c);
  }
  return out.toString();
}

/// Whether [text] was written escaped ([_escape]): it holds a \ before
/// one of [separators].
bool _isEscaped(String text, String separators) {
  for (var i = 0; i + 1 < text.length; i++) {
    if (text[i] == r'\' && separators.contains(text[i + 1])) return true;
  }
  return false;
}

/// [text] split at each of [separators] without a \ before it, each piece
/// with its escapes read: a \ or a separator after a \ kept as words.
/// [split] false reads the escapes only, the separators kept.
List<String> _splitEscaped(
  String text,
  String separators, {
  bool split = true,
}) {
  final pieces = <String>[];
  final piece = StringBuffer();
  for (var i = 0; i < text.length; i++) {
    final c = text[i];
    if (c == r'\' &&
        i + 1 < text.length &&
        (text[i + 1] == r'\' || separators.contains(text[i + 1]))) {
      piece.write(text[++i]);
    } else if (split && separators.contains(c)) {
      pieces.add(piece.toString());
      piece.clear();
    } else {
      piece.write(c);
    }
  }
  return [...pieces, piece.toString()];
}

/// What a category cell says: one category, or a split.
sealed class CategoryRead {
  const CategoryRead();
}

/// One category by its [name] (empty when the cell is).
final class OneCategory extends CategoryRead {
  const OneCategory(this.name);

  final String name;
}

/// A split: each part's category and amount, in the order written.
final class SplitCategory extends CategoryRead {
  const SplitCategory(this.parts);

  final List<(String, int)> parts;
}

/// A split whose amounts cannot be read.
final class SplitUnreadable extends CategoryRead {
  const SplitUnreadable();
}

/// A category, or a split as 名稱=金額;名稱=金額 in the account's
/// currency. A name holding an = is a name, unless every part of the cell
/// is 名稱=金額.
///
/// A name holding ; or ； is written with a \ before each, and a \ of it
/// as \\ ([_escape]), when written as it is it would not read back.
/// A cell with no \ before one of them is read as files written
/// before were; a split among them whose names hold ; or ；, each name
/// running on to the next part that ends in =金額, is read as that split.
final class CategoryCell extends CellCodec {
  const CategoryCell();

  /// [text] read for spending in [currency]; [split] false reads it as
  /// one name whatever it holds (income has no split). A single part is
  /// no split: the whole cell is the name, as written.
  CategoryRead read(String text, String currency, {bool split = true}) {
    final escaped = _isEscaped(text, _separators);
    final name = escaped
        ? _splitEscaped(text, _separators, split: false).single
        : text;
    if (!split) return OneCategory(name);
    final pieces = escaped
        ? _splitEscaped(text, _separators)
        : _runs(text.split(RegExp('[;；]')), _separatorsOf(text));
    if (pieces == null || pieces.length < 2 || !pieces.every(_part.hasMatch)) {
      return OneCategory(name);
    }
    final parts = <(String, int)>[];
    for (final piece in pieces) {
      final at = piece.lastIndexOf('=');
      final part = const AmountCell()
          .read(piece.substring(at + 1), currency)
          .minorOrNull;
      if (part == null || part <= 0) return const SplitUnreadable();
      parts.add((piece.substring(0, at).trim(), part));
    }
    return SplitCategory(parts);
  }

  /// [category], or [parts] in [currency] when there are any; the names
  /// escaped when, written as they are, they would not read back.
  String write(String category, List<(String, int)> parts, String currency) {
    if (parts.isEmpty) {
      final plain = [
        read(category, currency),
        read(category, currency, split: false),
      ].every((read) => read is OneCategory && read.name == category);
      return plain ? category : _escape(category, _separators);
    }
    String joined(String Function(String) name) => [
      for (final (n, part) in parts)
        '${name(n)}=${const AmountCell().write(part, currency)}',
    ].join(';');
    final plain = joined((n) => n);
    final back = read(plain, currency);
    if (back is SplitCategory && _same(back.parts, parts)) return plain;
    return joined((n) => _escape(n, _separators));
  }

  /// The separators of [text], in order.
  static List<String> _separatorsOf(String text) => [
    for (final c in text.split(''))
      if (_separators.contains(c)) c,
  ];

  /// The [pieces] of a cell written before escaping, as they are when each
  /// is 名稱=金額; else each run of pieces up to one ending in =金額 put
  /// back together with the separators [between] them, its name then
  /// holding them. Null when the last run ends in no amount.
  static List<String>? _runs(List<String> pieces, List<String> between) {
    if (pieces.every(_part.hasMatch)) return pieces;
    final runs = <String>[];
    final run = StringBuffer();
    for (final (i, piece) in pieces.indexed) {
      run.write(piece);
      if (_part.hasMatch(piece)) {
        runs.add(run.toString());
        run.clear();
      } else if (i < between.length) {
        run.write(between[i]);
      }
    }
    return run.isEmpty ? runs : null;
  }

  static const _separators = ';；';
  static final _part = RegExp(r'=\s*[\d,.]+\s*$');
}

/// The kinds a line of the app's CSV can be, each by the word written.
enum LineKind {
  expense('支出'),
  income('收入'),
  transfer('轉帳'),
  buy('買進'),
  sell('賣出'),
  // A cash dividend.
  cash('股息'),
  // A stock dividend.
  stock('配股'),
  split('分割'),
  // A capital reduction.
  cut('減資'),
  refund('退款');

  const LineKind(this.word);

  /// What the file says for it.
  final String word;
}

/// What a kind cell says.
sealed class KindRead {
  const KindRead();
}

/// A kind named, or none written ([kind] null).
final class KindNamed extends KindRead {
  const KindNamed(this.kind);

  final LineKind? kind;
}

/// Words that name no kind.
final class KindUnknown extends KindRead {
  const KindUnknown(this.words);

  final String words;
}

/// A line's kind: written by its word ([LineKind.word]); read by it or by
/// the other words people and brokers write.
final class KindCell extends CellCodec {
  const KindCell();

  KindRead read(String text) {
    if (text.isEmpty) return const KindNamed(null);
    final kind = _read[text] ?? _read[text.toLowerCase()];
    return kind == null ? KindUnknown(text) : KindNamed(kind);
  }

  String write(LineKind kind) => kind.word;

  static final _read = {
    for (final k in LineKind.values) k.word: k,
    // As a 收/支 column writes them.
    '支': LineKind.expense,
    '收': LineKind.income,
    'expense': LineKind.expense,
    'income': LineKind.income,
    'transfer': LineKind.transfer,
    '買入': LineKind.buy,
    'buy': LineKind.buy,
    'sell': LineKind.sell,
    // Exception to glossary: a word brokers write, read on import.
    '現金股利': LineKind.cash,
    'dividend': LineKind.cash,
    // Exception to glossary: a word brokers write, read on import.
    '股票股利': LineKind.stock,
    'refund': LineKind.refund,
  };
}

/// What an entry is besides its kind, for the figures that count it,
/// as the file writes it.
enum LineMark {
  /// A card's cashback.
  reward('回饋'),

  /// A card's annual fee.
  annualFee('年費'),

  /// A spending read from an e-invoice.
  invoice('發票'),

  /// A positive 支出 booked as spending by the person's choice.
  readAsSpending('改記支出'),

  /// A reconciliation adjustment, neither spending nor income.
  reconciliation('對帳調整');

  const LineMark(this.word);

  final String word;
}

/// What a mark cell says.
sealed class MarkRead {
  const MarkRead();
}

/// A mark, or none ([mark] null).
final class MarkNamed extends MarkRead {
  const MarkNamed(this.mark);

  final LineMark? mark;
}

/// Words that name no mark.
final class MarkUnknown extends MarkRead {
  const MarkUnknown(this.words);

  final String words;
}

/// An entry's mark ([LineMark]), by its word; empty for none.
final class MarkCell extends CellCodec {
  const MarkCell();

  MarkRead read(String text) {
    if (text.isEmpty) return const MarkNamed(null);
    for (final mark in LineMark.values) {
      if (mark.word == text) return MarkNamed(mark);
    }
    return MarkUnknown(text);
  }

  String write(LineMark? mark) => mark?.word ?? '';
}

/// The kinds of account a file names, each by the word written.
enum FileAccountKind {
  cash('現金'),
  bank('銀行帳戶'),
  wallet('電子支付'),
  card('信用卡'),
  loan('貸款'),
  receivable('代墊與應收');

  const FileAccountKind(this.word);

  final String word;
}

/// An account's kind ([FileAccountKind]), by its word; empty for one its
/// name says.
final class AccountKindCell extends CellCodec {
  const AccountKindCell();

  /// The kind written; null for none, or words that name none.
  FileAccountKind? read(String text) =>
      FileAccountKind.values.where((k) => k.word == text).firstOrNull;

  String write(FileAccountKind? kind) => kind?.word ?? '';
}

/// How a sale is costed: 平均成本 for the average price, empty for first
/// in, first out.
final class CostCell extends CellCodec {
  const CostCell();

  /// Whether the sale is costed at the average price.
  bool read(String text) => text.contains(_averageWord);

  String write({required bool average}) => average ? _average : '';

  static const _average = '平均成本';
  static const _averageWord = '平均';
}
