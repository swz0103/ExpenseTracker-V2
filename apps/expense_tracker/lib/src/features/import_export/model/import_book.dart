import 'package:core/fx/dated_figures.dart' show FoundOn;
import 'package:core/money/amount_parser.dart'
    show AmountOk, AmountProblem, AmountRefused;
import 'package:domain/data_exchange.dart' show AmountCell, ExchangeColumn;
import 'package:ledger_import_export/calc/import_lines.dart' show SpendingSigns;
import 'package:ledger_import_export/calc/invoices.dart' show hasInvoice;

import '../../../core/ledger/ledger.dart';
import '../../../core/messages/amount_messages.dart' show unreadableColumn;
import '../../../core/messages/import_messages.dart';

// What an import reads and what it found, apart from how it reads: the
// reader (import_reader.dart) and the import (import_export.dart) both
// take these, and neither takes the other's back.

/// The parts of the book an import reads: what is there already, to
/// leave out what it holds and to add what it lacks, and new ids
/// (docs/adr/0013-models-take-what-they-use.md).
final class ImportBook {
  ImportBook({
    required this.accounts,
    required this.categories,
    required this.entries,
    required this.entryQueryService,
    required this.entryValidator,
    required this.marketData,
    required this.recurring,
    required this.inTrash,
    required this.groupInTrash,
    required this.today,
    required this._newId,
  });

  /// The book's today: a day read later than an entry may be dated on it
  /// is refused (r13 F6).
  final DateTime today;

  final AccountReader accounts;
  final CategoryReader categories;
  final EntryReader entries;
  final EntryQueryService entryQueryService;
  final EntryValidator entryValidator;
  final MarketDataReader marketData;

  /// The recurring items an entry read may book.
  final RecurringReader recurring;

  /// Whether an entry of the id given was deleted lately: that id is not given to
  /// an entry read, so putting it back never meets another of that id.
  final bool Function(String id) inTrash;

  /// Whether an entry deleted lately was of the group given: that group
  /// is not given to an entry read, so putting it back never joins it.
  final bool Function(String group) groupInTrash;
  final String Function() _newId;

  Account account(String id) => accounts.resolve(id);

  String newId() => _newId();

  /// Whether the invoice [number] of [day] is in the book already, by
  /// its number or as an invoice entry of that day, [shop] and [amount]
  /// ([hasInvoice]).
  bool holdsInvoice(
    DateTime day,
    String number, {
    required String shop,
    required int amount,
  }) => hasInvoice(entries.inMonth, day, number, shop: shop, amount: amount);
}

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
/// minor units (null when left empty), or why it is not an amount.
(int?, String?) readCellAmount(
  String Function(ExchangeColumn) cell,
  ExchangeColumn<AmountCell> column, [
  String currency = homeCode,
]) => switch (column.cell.read(cell(column), currency)) {
  AmountOk(:final minor) => (minor, null),
  AmountRefused(problem: AmountProblem.empty) => (null, null),
  AmountRefused(:final problem) => (
    null,
    unreadableColumn(column.name, problem),
  ),
};

/// What an import reads from [ledger], its trash walked once.
ImportBook importBookOf(Ledger ledger) {
  final ids = <String>{};
  final groups = <String>{};
  for (final t in ledger.trash.all) {
    ids.add(t.entry.id);
    if (t.entry.group case final group?) groups.add(group);
  }
  return ImportBook(
    accounts: ledger.accounts,
    recurring: ledger.recurring,
    inTrash: ids.contains,
    groupInTrash: groups.contains,
    categories: ledger.categories,
    entries: ledger.entries,
    entryQueryService: ledger.entryQueryService,
    entryValidator: ledger.entryValidator,
    marketData: ledger.marketData,
    today: ledger.today,
    newId: ledger.newId,
  );
}
