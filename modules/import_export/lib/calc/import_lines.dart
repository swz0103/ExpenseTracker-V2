import 'package:domain/data_exchange.dart' show LineKind;
import 'package:ledger_entries/model.dart';

import '../model/words.dart';
import 'month_entries.dart';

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

/// What makes two entries the same for an import's duplicate check.
Object sameEntryKey(Entry e) =>
    (e.date, e.type, e.amount, e.account, e.note, e.to, e.holding, e.shares);

/// How many entries of [entry]'s month ([inMonth]) are the same as
/// [entry] ([sameEntryKey]): each stands for one line of a file (review 4
/// F10).
int sameEntriesIn(MonthEntries inMonth, Entry entry) {
  final key = sameEntryKey(entry);
  // Exception to as-of-today: a duplicate check looks at every entry written.
  return inMonth(
    entry.date.year,
    entry.date.month,
  ).where((e) => sameEntryKey(e) == key).length;
}
