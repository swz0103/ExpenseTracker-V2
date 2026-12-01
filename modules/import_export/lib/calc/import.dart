import 'package:core/fx/dated_figures.dart' show FoundOn;
import 'package:core/money/amount_parser.dart'
    show AmountOk, AmountProblem, AmountRefused;
import 'package:domain/data_exchange.dart' show AmountCell, ExchangeColumn;
import 'package:ledger_accounts/model.dart' show Account, Category;
import 'package:ledger_entries/model.dart';

import '../model/import_book.dart';
import '../model/words.dart';
import 'import_lines.dart' show SpendingSigns;

/// What an import found: the entries to add, the accounts and categories
/// they name that the book does not have yet, and the lines left out, as
/// already in the book or unusable.
final class Import {
  const Import(
    this.entries,
    this.skipped, {
    this.accounts = const [],
    this.categories = const [],
    this.problems = const [],
    this.estimated = const {},
    this.signs = SpendingSigns.none,
  });

  final List<Entry> entries;

  /// How the file writes its 支出 amounts (D139), as the preview says
  /// ([plainSpendingWords], [signedSpendingWords]).
  final SpendingSigns signs;

  /// What the preview says of [signs]; null for a file with no 支出.
  String? get signsWords => switch (signs) {
    SpendingSigns.none => null,
    SpendingSigns.plain => plainSpendingWords,
    SpendingSigns.signed => signedSpendingWords,
  };
  final int skipped;
  final List<Account> accounts;
  final List<Category> categories;

  /// The entries, by id, whose worth at home is an estimate at today's
  /// rate (R5, D123), as their row says ([importEstimatedWords]): how
  /// the rate was found, no board of their day or a recent day before it
  /// being kept.
  final Map<String, FoundOn> estimated;

  /// Why each line was left out, such as 「第 3 行：日期看不懂」, as
  /// 略過 N 行 lists them.
  final List<String> problems;

  /// What these entries change the book by, by currency (review 53 4):
  /// income and cash dividends add, spending takes away, each in its
  /// account's currency ([currencyOf] an account of the book; one this
  /// import adds is found among [accounts]). Transfers and trades only
  /// move money between accounts and are left out. NT\$ first, the rest
  /// in the order they first appear.
  Map<String, int> totals(String Function(String account) currencyOf) {
    final made = {for (final a in accounts) a.id: a.currency};
    final sums = <String, int>{homeCode: 0};
    for (final e in entries) {
      final sign = switch (e.type) {
        EntryType.income || EntryType.dividend => 1,
        EntryType.expense => -1,
        _ => 0,
      };
      if (sign == 0) continue;
      final currency = made[e.account] ?? currencyOf(e.account);
      sums[currency] = (sums[currency] ?? 0) + sign * e.amount;
    }
    return {
      for (final MapEntry(:key, :value) in sums.entries)
        if (value != 0 || key == homeCode) key: value,
    };
  }

  /// This import with only the entries at [kept] (their places in
  /// [entries]), and only the new accounts and categories those use.
  Import only(Set<int> kept) {
    final chosen = [
      for (final (i, e) in entries.indexed)
        if (kept.contains(i)) e,
    ];
    final accountsUsed = {
      for (final e in chosen) ...[e.account, ?e.to],
    };
    final categoriesUsed = {
      for (final e in chosen) ...[
        e.category,
        for (final (name, _) in e.parts) name,
      ],
    };
    return Import(
      chosen,
      skipped,
      accounts: [
        for (final a in accounts)
          if (accountsUsed.contains(a.id)) a,
      ],
      categories: [
        for (final c in categories)
          if (categoriesUsed.contains(c.name)) c,
      ],
      problems: problems,
      estimated: {for (final e in chosen) e.id: ?estimated[e.id]},
      signs: signs,
    );
  }
}

/// The amount in [column] of a line, read by [cell], in [currency]: its
/// minor units (null when left empty), or why it is not an amount, as
/// [book] says it.
(int?, String?) readCellAmount(
  ImportBook book,
  String Function(ExchangeColumn) cell,
  ExchangeColumn<AmountCell> column, [
  String currency = homeCode,
]) => switch (column.cell.read(cell(column), currency)) {
  AmountOk(:final minor) => (minor, null),
  AmountRefused(problem: AmountProblem.empty) => (null, null),
  AmountRefused(:final problem) => (
    null,
    unreadableColumnWords(column.name, book.amountProblem(problem)),
  ),
};
