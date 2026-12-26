import 'package:core/foundation_values.dart' show BusinessDate;
import 'package:core/money/typed_text.dart' show plainText;
import 'package:domain/data_exchange.dart';
import 'package:ledger_accounts/model.dart' show Account;
import 'package:ledger_entries/model.dart';

import '../model/words.dart';
import 'exchange_cells.dart' show utcDayOf;

/// A cell of a line of a file, by its column ([ExchangeHeader.cell]).
typedef LineCell = String Function(ExchangeColumn column);

/// What a line says before its account is found: its `day`, the `kind`
/// its 類型 names (null when blank or missing), whether a `dayTrade`, and
/// its `mark`.
typedef LineHead = ({
  DateTime day,
  LineKind? kind,
  bool dayTrade,
  LineMark? mark,
});

/// A line of the file read, its entry still to make: matched to the book
/// once the whole file is read.
final class ReadLine {
  const ReadLine({
    required this.line,
    required this.cell,
    required this.day,
    required this.account,
    required this.from,
    required this.amount,
    required this.note,
    required this.kind,
    required this.into,
    required this.named,
    required this.mark,
    required this.dayTrade,
    required this.fileId,
    required this.id,
    required this.blank,
  });

  /// Its number in the file.
  final int line;
  final LineCell cell;
  final DateTime day;

  /// The account it names, found: its id, and itself.
  final String account;
  final Account from;
  final int amount;
  final String note;

  /// What it is read as; [named] is what its 類型 says.
  final LineKind kind;
  final LineKind? named;

  /// A transfer's receiving account, found as the line was read.
  final String? into;
  final LineMark? mark;
  final bool dayTrade;

  /// The 編號 written, and the id its entry takes.
  final String fileId;
  final String id;

  /// Whether it has no 類型.
  final bool blank;
}

/// The head of the line of [cell] ([LineHead]), or why the line is left
/// out before its account is looked for, by the book's [today]: one rule
/// for the reading and for the look at every line's accounts before it
/// (review 121, R121-6), so a line left out asks nothing.
(LineHead?, String?) lineHead(LineCell cell, DateTime today) {
  final latest = latestEntryDay(today);
  final read = ExchangeColumn.date.cell.read(
    cell(ExchangeColumn.date),
    latest: BusinessDate.of(latest),
  );
  if (read case DayRefused(problem: DayProblem.tooLate)) {
    // A transfer the app wrote, 編號 kept, as the settlement before an
    // account is archived may be dated beyond the limit (review 38 1).
    final kind = ExchangeColumn.kind.cell.read(cell(ExchangeColumn.kind));
    return (
      null,
      importTooLateWords(
        latest,
        transfer:
            kind is KindNamed &&
            kind.kind == LineKind.transfer &&
            cell(ExchangeColumn.id).isNotEmpty,
      ),
    );
  }
  if (read case DayRefused(:final problem)) {
    return (null, dayProblemWords(problem));
  }
  final LineKind? kind;
  switch (ExchangeColumn.kind.cell.read(cell(ExchangeColumn.kind))) {
    case KindUnknown(:final words):
      return (null, ImportLineWords.unknownKind(words));
    case KindNamed(kind: final named):
      kind = named;
  }
  final dayTrade = ExchangeColumn.dayTrade.cell.read(
    cell(ExchangeColumn.dayTrade),
  );
  if (dayTrade == null) return (null, importDayTradeWords);
  switch (ExchangeColumn.mark.cell.read(cell(ExchangeColumn.mark))) {
    case MarkUnknown(:final words):
      return (null, importMarkWords(words));
    case MarkNamed(:final mark):
      return (
        (day: utcDayOf(read)!, kind: kind, dayTrade: dayTrade, mark: mark),
        null,
      );
  }
}

/// The kind of account [name] says, as an imported file names it
/// ([importAccountKindWords], review 53 7).
AccountKind accountKindNamed(String name) {
  for (final (words, kind) in importAccountKindWords) {
    if (words.any(name.contains)) return kind;
    // A name ending in 卡 is a card, once no wallet's word is in it.
    if (kind == AccountKind.wallet && name.endsWith(importCardEnding)) {
      return AccountKind.card;
    }
  }
  return AccountKind.bank;
}

/// The kind of a line the file [named] (null for none) with the amount
/// [value]: a negative amount turns a named kind round (review 53 5), as
/// a bank writes a reversal: spending taken back is a refund (of a
/// purchase of the same shop, else income), income taken back is
/// spending. In a [signed] file, whose spending is written negative
/// ([SpendingSigns.signed], D139), it is a positive 支出 that is
/// spending taken back. Unnamed, a negative amount is spending, a
/// positive one income; null for no amount.
LineKind? lineKindRead(LineKind? named, int? value, {bool signed = false}) {
  final back = (value ?? 0) < 0;
  return switch (named) {
    LineKind.expense when signed => back ? LineKind.expense : LineKind.refund,
    LineKind.expense when back => LineKind.refund,
    LineKind.income when back => LineKind.expense,
    final named? => named,
    null when value == null || value == 0 => null,
    null => back ? LineKind.expense : LineKind.income,
  };
}

/// What a positive amount of a file with no 類型 column is (D155): the
/// person says, in the preview, before anything is imported. As income,
/// a negative amount is spending, as before; as spending, every line is
/// read as a 支出 of a plain file (D139): a negative one taken back.
enum UntypedReading { income, spending }

/// How many 支出 lines of a file, at least, must be negative for it to
/// read as [SpendingSigns.signed] (review 70, 2): a small file of one
/// purchase and its returns typed negative is plain, not a bank's way.
const signedSpendingAtLeast = 3;

/// How a file writes its 支出 amounts (D139), told in the import preview.
enum SpendingSigns {
  /// No 支出 line with an amount.
  none,

  /// Most are positive: a negative one is spending taken back.
  plain,

  /// Most are negative, as many bank exports write every outflow: the
  /// minus is the file's way, and a positive one is spending taken back.
  signed;

  /// The way of a file whose 支出 lines with an amount are [negative] of
  /// [count]: signed only on evidence, more than half of them and at
  /// least [signedSpendingAtLeast]; a tie reads as plain.
  static SpendingSigns of(int negative, int count) => count == 0
      ? none
      : negative >= signedSpendingAtLeast && negative * 2 > count
      ? signed
      : plain;

  /// The other reading, as the preview's tap switches it (review 70, 2):
  /// plain and signed swap, none stays.
  SpendingSigns get flipped => switch (this) {
    none => none,
    plain => signed,
    signed => plain,
  };
}

/// What makes two entries the same for an import's duplicate check, but
/// the shop ([sameShop]). The note as a file's line reads it ([textRead]):
/// one the book keeps with a mark that cannot be seen is the same as the
/// line the app's own export of it reads back as.
Object sameEntryKey(Entry e) {
  _keysMade++;
  return (
    e.date,
    e.type,
    e.amount,
    e.account,
    textRead(e.note),
    e.to,
    e.holding,
    e.shares,
  );
}

/// [words] as a line of a file reads them back (`ExchangeHeader.cell`):
/// what cannot be seen taken out, and the spaces around them.
String textRead(String words) =>
    words.isEmpty ? words : plainText(words).trim();

/// Whether a line naming the shop [line] may be the book's entry at the
/// shop [held], for the duplicate check: the same shop, or one of them
/// naming none, as a file written before shops were (or a bank's that
/// writes none) does. Two shops named and not the same are two
/// purchases, however alike the rest.
bool sameShop(String line, String held) {
  final (a, b) = (textRead(line), textRead(held));
  return a.isEmpty || b.isEmpty || a == b;
}

var _keysMade = 0;

/// How many [sameEntryKey]s were made since the program began: the
/// duplicate check's work, counted for its gate (each book entry's key
/// made once per import, each line's once or twice; review 155, R155-5).
int get sameEntryKeysMade => _keysMade;
