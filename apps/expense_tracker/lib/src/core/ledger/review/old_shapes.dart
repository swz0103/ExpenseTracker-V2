import '../models/models.dart';

/// Shapes of records an older book (or today's, for a few) keeps whose
/// meaning is open: the app keeps every figure as it shows it
/// today, and lists each record for the person to look at
/// (`recordsNeedingReview`). The journal of postings that first made them
/// visible is gone; what each shape is stays as it was told
/// there ([OldShapes]).
enum OldShape {
  /// Spending or income in a foreign account with no worth at home:
  /// today its foreign amount counts as the same number of NT$.
  foreignWithoutHome,

  /// A transfer between currencies that does not say what arrived: today
  /// the same number arrives.
  crossCurrencyWithoutReceived,

  /// Income (not a refund) under a spending category: today it counts as
  /// income.
  incomeUnderSpendingCategory,

  /// Spending, or a refund, under an income category: today it counts as
  /// spending under that name.
  spendingUnderIncomeCategory,

  /// A transfer whose fee is paid in a foreign currency: today the fee's
  /// number counts as NT$ of spending.
  foreignTransferFee,

  /// A sale or a capital reduction taking more shares than were held,
  /// kept by an older version: today the holdings leave it out and its
  /// money still moves. Told by the holdings, not by [OldShapes].
  oversoldTrade,

  /// A buy, sale or reduction naming no stock: as [oversoldTrade].
  tradeWithoutStock,

  /// A trade paid from or into a foreign account: today its NT$ figures
  /// move the foreign account by the same number.
  foreignTrade,

  /// A record naming an account the book does not keep: today it is read
  /// as an empty NT$ bank account, counted nowhere.
  missingAccount,

  /// A purchase in instalments on an account that is not a card: today
  /// it is billed by that account's billing days all the same.
  instalmentsOffCard,
}

/// The old shapes of a book's entries ([of]), read against its accounts
/// and categories: an entry's shapes rest on it, the kind and currency of
/// the accounts it names, and which side each category name it names is
/// on.
final class OldShapes {
  OldShapes({
    required Iterable<Account> accounts,
    required Iterable<Category> categories,
  }) : _accounts = {for (final a in accounts) a.id: a} {
    for (final c in categories) {
      (c.income ? _income : _spending).add(c.name);
    }
  }

  final Map<String, Account> _accounts;

  /// The category names on each side.
  final _income = <String>{};
  final _spending = <String>{};

  /// The account [id], or, for one the book does not keep, an empty NT$
  /// bank account, as the app reads it.
  Account _account(String id) =>
      _accounts[id] ?? Account(id, id, AccountKind.bank, 0);

  /// The old shapes [e] has, in the order they are found.
  Set<OldShape> of(Entry e) => {
    ?_missing(e.account),
    // A reconciliation adjustment, the shape old books hold too,
    // moves the balance against equity, never a category.
    if (!e.isReconciliation)
      ...switch (e.type) {
        EntryType.expense => _ofSpending(e),
        EntryType.income => _ofIncome(e),
        EntryType.transfer => _ofTransfer(e),
        EntryType.buy || EntryType.sell || EntryType.dividend => _ofTrade(e),
      },
  };

  Iterable<OldShape> _ofSpending(Entry e) => [
    if (e.installments > 1 && _account(e.account).kind != AccountKind.card)
      OldShape.instalmentsOffCard,
    ..._parts(e),
    ?_worth(e),
  ];

  Iterable<OldShape> _ofIncome(Entry e) => [
    ?_category(e.category, income: !e.isRefund),
    // A refund gives back by its purchase's split.
    if (e.isRefund && e.amountParts.length > 1) ..._parts(e),
    ?_worth(e),
  ];

  Iterable<OldShape> _ofTransfer(Entry e) {
    final from = _account(e.account);
    final to = e.to ?? '';
    return [
      ?_missing(to),
      if (e.fee > 0) ?_category(e.feeAs ?? feeCategory, income: false),
      if (e.fee > 0 && from.foreign) OldShape.foreignTransferFee,
      if (from.currency != _account(to).currency && e.received == null)
        OldShape.crossCurrencyWithoutReceived,
    ];
  }

  Iterable<OldShape> _ofTrade(Entry e) => [
    if (_account(e.account).foreign) OldShape.foreignTrade,
    if (e.holding == null && (e.type != EntryType.dividend || e.isReduction))
      OldShape.tradeWithoutStock,
  ];

  OldShape? _missing(String account) =>
      _accounts.containsKey(account) ? null : OldShape.missingAccount;

  /// The shape of [name] standing on the other side than [income] says,
  /// and not on its own.
  OldShape? _category(String name, {required bool income}) {
    final own = income ? _income : _spending;
    final other = income ? _spending : _income;
    if (own.contains(name) || !other.contains(name)) return null;
    return income
        ? OldShape.incomeUnderSpendingCategory
        : OldShape.spendingUnderIncomeCategory;
  }

  Iterable<OldShape> _parts(Entry e) => [
    for (final (name, _) in e.amountParts) ?_category(name, income: false),
  ];

  OldShape? _worth(Entry e) => _account(e.account).foreign && e.home == null
      ? OldShape.foreignWithoutHome
      : null;
}
