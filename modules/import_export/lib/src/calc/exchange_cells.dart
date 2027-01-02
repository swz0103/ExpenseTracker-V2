import 'package:core/foundation_values.dart' show BusinessDate;
import 'package:domain/data_exchange.dart';
import 'package:ledger_entries/model.dart';

// The cells of a file's line that need no book: the kind and mark a line
// is written with, the order a book is written out in, and a line's day.

/// The kind of line [e] is written as.
LineKind lineKindOf(Entry e) => switch (e) {
  Entry(isRefund: true) => LineKind.refund,
  Entry(type: EntryType.expense) => LineKind.expense,
  Entry(type: EntryType.income) => LineKind.income,
  Entry(type: EntryType.transfer) => LineKind.transfer,
  Entry(type: EntryType.buy) => LineKind.buy,
  Entry(type: EntryType.sell) => LineKind.sell,
  Entry(type: EntryType.dividend, split: true) => LineKind.split,
  Entry(type: EntryType.dividend, shares: < 0) => LineKind.cut,
  Entry(type: EntryType.dividend, shares: > 0) => LineKind.stock,
  Entry(type: EntryType.dividend) => LineKind.cash,
};

/// How the file writes an entry's [mark].
LineMark? lineMarkOf(EntryMark? mark) => switch (mark) {
  null => null,
  EntryMark.reward => LineMark.reward,
  EntryMark.annualFee => LineMark.annualFee,
  EntryMark.invoice => LineMark.invoice,
  EntryMark.readAsSpending => LineMark.readAsSpending,
  EntryMark.reconciliation => LineMark.reconciliation,
  // Only on 過往投資, which a file of the records does not hold.
  EntryMark.undated => null,
};

/// The entry's mark a file's [mark] names.
EntryMark? entryMarkOf(LineMark? mark) => switch (mark) {
  null => null,
  LineMark.reward => EntryMark.reward,
  LineMark.annualFee => EntryMark.annualFee,
  LineMark.invoice => EntryMark.invoice,
  LineMark.readAsSpending => EntryMark.readAsSpending,
  LineMark.reconciliation => EntryMark.reconciliation,
};

/// How the file writes an account's [kind].
FileAccountKind fileAccountKindOf(AccountKind kind) => switch (kind) {
  AccountKind.cash => FileAccountKind.cash,
  AccountKind.bank => FileAccountKind.bank,
  AccountKind.wallet => FileAccountKind.wallet,
  AccountKind.card => FileAccountKind.card,
  AccountKind.loan => FileAccountKind.loan,
  AccountKind.receivable => FileAccountKind.receivable,
};

/// The kind of account a file's [kind] names.
AccountKind? accountKindOf(FileAccountKind? kind) => switch (kind) {
  null => null,
  FileAccountKind.cash => AccountKind.cash,
  FileAccountKind.bank => AccountKind.bank,
  FileAccountKind.wallet => AccountKind.wallet,
  FileAccountKind.card => AccountKind.card,
  FileAccountKind.loan => AccountKind.loan,
  FileAccountKind.receivable => AccountKind.receivable,
};

/// [entries] in the order a file holds them: by day, a refund after the
/// spending of its day, and otherwise in the order given, so the same
/// book writes the same file and a file read back writes itself again.
List<Entry> exportOrder(Iterable<Entry> entries) {
  final placed = [...entries.indexed]
    ..sort((a, b) {
      final byDay = a.$2.date.compareTo(b.$2.date);
      if (byDay != 0) return byDay;
      final refunds = (a.$2.isRefund ? 1 : 0) - (b.$2.isRefund ? 1 : 0);
      return refunds != 0 ? refunds : a.$1.compareTo(b.$1);
    });
  return [for (final (_, e) in placed) e];
}

/// The day [read], as a UTC midnight; null when it was refused.
DateTime? utcDayOf(ImportDay read) => switch (read) {
  DayRead(date: BusinessDate(:final year, :final month, :final day)) =>
    DateTime.utc(year, month, day),
  DayRefused() => null,
};
