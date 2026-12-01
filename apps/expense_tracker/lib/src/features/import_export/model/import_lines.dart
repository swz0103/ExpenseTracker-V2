import 'package:domain/data_exchange.dart' show LineKind;

import '../../../core/ledger/ledger.dart';
import '../../../core/messages/import_messages.dart';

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
/// purchase it can find, else income), income taken back is spending.
/// Unnamed, a negative amount is spending, a positive one income; null
/// for no amount.
LineKind? lineKindRead(LineKind? named, int? value) {
  final back = (value ?? 0) < 0;
  return switch (named) {
    LineKind.expense when back => LineKind.refund,
    LineKind.income when back => LineKind.expense,
    final named? => named,
    null when value == null || value == 0 => null,
    null => back ? LineKind.expense : LineKind.income,
  };
}

/// What makes two entries the same for an import's duplicate check.
Object sameEntryKey(Entry e) =>
    (e.date, e.type, e.amount, e.account, e.note, e.to, e.holding, e.shares);

/// How many entries of [entries] are the same as [entry] ([sameEntryKey]):
/// each stands for one line of a file (review 4 F10).
int sameEntriesIn(EntryReader entries, Entry entry) {
  final key = sameEntryKey(entry);
  // Exception to as-of-today: a duplicate check looks at every entry written.
  return entries
      .inMonth(entry.date.year, entry.date.month)
      .where((e) => sameEntryKey(e) == key)
      .length;
}
