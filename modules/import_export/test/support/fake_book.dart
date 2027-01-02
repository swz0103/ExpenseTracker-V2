import 'package:core/fx/dated_figures.dart' show FoundOn;
import 'package:core/money/amount_parser.dart' show AmountProblem;
import 'package:ledger_accounts/model.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_entries/rules.dart';
import 'package:ledger_import_export/src/model/import_book.dart';

/// A book of a few lists, as an import reads it: the app's rules stand
/// in as each entry's shape ([entryShapeIssues]) and shares held by the
/// trades before it.
final class FakeBook implements ImportBook {
  FakeBook({
    List<Account>? accounts,
    List<Category>? categories,
    List<Entry>? entries,
    DateTime? today,
    this.amountsHidden = false,
    this.rates = const {},
    this.trashed = const {},
    this.recurring = const {},
    this.refused = const {},
  }) : accounts =
           accounts ??
           [
             Account('cash', '現金', AccountKind.cash, 0),
             Account('card', '國泰卡', AccountKind.card, 0),
             Account('usd', '美元', AccountKind.bank, 0, currency: 'USD'),
             Account('loan', '房貸', AccountKind.loan, 0),
             Account('broker', '證券', AccountKind.bank, 0),
           ],
       categories =
           categories ??
           [
             Category('飲食日常', 'food', 1),
             Category(feeCategory, 'other', 1),
             Category('薪資收入', 'salary', 1, income: true),
             Category(otherIncomeCategory, 'income', 1, income: true),
           ],
       entries = entries ?? [],
       today = today ?? DateTime.utc(2026, 10, 15);

  @override
  final List<Account> accounts;
  @override
  final List<Category> categories;
  @override
  final List<Entry> entries;
  @override
  final DateTime today;

  @override
  final bool amountsHidden;

  /// The rate of each currency, and how it was found.
  final Map<String, (double, FoundOn)> rates;
  final Set<String> trashed;
  final Set<String> recurring;

  /// The shops whose entries the book refuses.
  final Set<String> refused;
  var _ids = 0;

  @override
  String newId() => 'n${_ids++}';

  /// As the app's ledger resolves an id it has not (an account the import
  /// adds, shown in the preview): a stand-in of that id.
  @override
  Account account(String id) => accounts.firstWhere(
    (a) => a.id == id,
    orElse: () => Account(id, id, AccountKind.bank, 0),
  );

  @override
  bool holdsAccount(String id) => accounts.any((a) => a.id == id);

  @override
  Category categoryNamed(String name) => categories.firstWhere(
    (c) => c.name == name,
    orElse: () => Category.unknown(name),
  );

  @override
  bool isCategoryNameFree(String name) => name != investmentCategory;

  @override
  List<Category> categoriesFor({required bool income}) => [
    for (final c in categories)
      if (c.income == income) c,
  ];

  @override
  Entry? entry(String id) {
    for (final e in entries) {
      if (e.id == id) return e;
    }
    return null;
  }

  @override
  List<Entry> inGroup(String group) => [
    for (final e in entries)
      if (e.group == group) e,
  ];

  @override
  Iterable<List<Entry>> get newestMonths {
    final months = {
      for (final e in entries) (e.date.year, e.date.month): true,
    }.keys.toList()..sort((a, b) => b.$1 != a.$1 ? b.$1 - a.$1 : b.$2 - a.$2);
    return [for (final (y, m) in months) inMonth(y, m)];
  }

  /// As the ledger keeps it ([ImportBook.inMonth]): newest day first,
  /// the later written first within a day.
  @override
  List<Entry> inMonth(int year, int month) {
    final month0 =
        [
          for (final (i, e) in entries.indexed)
            if (e.date.year == year && e.date.month == month) (i, e),
        ]..sort((a, b) {
          final byDay = b.$2.date.compareTo(a.$2.date);
          return byDay != 0 ? byDay : b.$1.compareTo(a.$1);
        });
    return [for (final (_, e) in month0) e];
  }

  @override
  List<Entry> refundsOf(String id) => [
    for (final e in entries)
      if (e.refundOf == id) e,
  ];

  @override
  int refundable(Entry original) =>
      original.amount - refundsOf(original.id).fold(0, (s, e) => s + e.amount);

  @override
  Entry? lastAt(String shop) {
    for (final e in entries.reversed) {
      if (e.merchant == shop) return e;
    }
    return null;
  }

  @override
  String? categoryAt(String shop) => lastAt(shop)?.category;

  @override
  RecordIssue? validate(
    Entry entry, {
    required bool holdings,
    Iterable<Account> opening = const [],
    ({Entry original, int left})? refunding,
  }) {
    if (refunding != null && refunding.original.account != entry.account) {
      return const RefundOtherCurrency();
    }
    if (refunding != null && entry.amount > refunding.left) {
      return RefundExceedsRemaining(refunding.left);
    }
    if (refused.contains(entry.merchant)) {
      return const MissingAmount(trade: false);
    }
    // A split whose parts do not make the amount, as the ledger refuses.
    final parts = entry.parts.fold(0, (sum, p) => sum + p.$2);
    if (entry.parts.isNotEmpty && parts != entry.amount) {
      return SplitTotalMismatch(entry.amount - parts);
    }
    // The book's rules of a transfer that need its accounts, which the
    // import leaves to the book.
    Account? named(String? id) =>
        [...accounts, ...opening].where((a) => a.id == id).firstOrNull;
    final from = named(entry.account);
    final to = named(entry.to);
    if (entry.type == EntryType.transfer) {
      // As the ledger refuses (entryIssues): a test never takes in a
      // transfer the app would leave out.
      if (entry.account == entry.to) return const SameAccountTransfer();
      if (from?.kind == AccountKind.card) return const CardTransferOut();
      if (entry.fee > 0 && from != null && from.currency != homeCode) {
        return const ForeignTransferFee();
      }
      if (to?.kind == AccountKind.card && entry.fee > 0) {
        return const CardPaymentFee();
      }
      // Into an account of another currency, an account added by this
      // import among them ([opening]), without what it received.
      if (to != null &&
          to.currency != (from?.currency ?? homeCode) &&
          entry.received == null) {
        return const MissingReceivedAmount();
      }
    }
    if (entry.installments > 1 && from?.kind != AccountKind.card) {
      return const InstallmentsOffCard();
    }
    final issues = entryShapeIssues(entry);
    return issues.isEmpty ? null : issues.first;
  }

  @override
  TradeCheck tradeRun() => _Shares(entries);

  @override
  FoundOn? rateFoundOn(String currency, DateTime day) => rates[currency]?.$2;

  @override
  int? toHomeOn(int amount, String currency, DateTime day) {
    final rate = rates[currency]?.$1;
    return rate == null ? null : (amount * rate / 100).round();
  }

  @override
  bool holdsRecurring(String id) => recurring.contains(id);

  @override
  bool inTrash(String id) => trashed.contains(id);

  @override
  bool groupInTrash(String group) => trashed.contains(group);

  @override
  String explain(RecordIssue issue) => 'issue:${issue.runtimeType}';

  @override
  String amountProblem(AmountProblem problem) => 'amount:${problem.name}';
}

/// Shares held by code, by the book's trades and those added.
final class _Shares implements TradeCheck {
  _Shares(List<Entry> entries) {
    entries.where((e) => e.isInvestment).forEach(add);
  }

  final _held = <String, int>{};

  @override
  bool holds(Entry entry) => (_held[entry.holding] ?? 0) >= entry.shares.abs();

  @override
  void add(Entry entry) {
    final code = entry.holding!;
    final sign = entry.type == EntryType.sell || entry.isReduction ? -1 : 1;
    _held[code] = (_held[code] ?? 0) + sign * entry.shares.abs();
  }
}
