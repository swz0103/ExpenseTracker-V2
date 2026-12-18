import '../models/models.dart';

/// Shapes of records an older book (or today's, for a few) keeps whose
/// meaning is open (D47): the app keeps every figure as it shows it
/// today, and lists each record for the person to look at
/// (`recordsNeedingReview`). The journal of postings that first made them
/// visible is gone (ADR-0014); what each shape is stays as it was told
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
  Set<OldShape> of(Entry e) {
    final shapes = <OldShape>{};
    void money(String id) {
      if (!_accounts.containsKey(id)) shapes.add(OldShape.missingAccount);
    }

    void category(String name, {required bool income}) {
      final own = income ? _income : _spending;
      final other = income ? _spending : _income;
      if (own.contains(name) || !other.contains(name)) return;
      shapes.add(
        income
            ? OldShape.incomeUnderSpendingCategory
            : OldShape.spendingUnderIncomeCategory,
      );
    }

    final from = _account(e.account);
    void worth() {
      if (from.foreign && e.home == null) {
        shapes.add(OldShape.foreignWithoutHome);
      }
    }

    money(e.account);
    // A reconciliation adjustment, of D130's shape old books hold too,
    // moves the balance against equity, never a category (D154).
    if (e.isReconciliation) return shapes;
    switch (e.type) {
      case EntryType.expense:
        if (e.installments > 1 && from.kind != AccountKind.card) {
          shapes.add(OldShape.instalmentsOffCard);
        }
        for (final (name, _) in e.amountParts) {
          category(name, income: false);
        }
        worth();
      case EntryType.income:
        category(e.category, income: !e.isRefund);
        // A refund gives back by its purchase's split (D65).
        if (e.isRefund && e.amountParts.length > 1) {
          for (final (name, _) in e.amountParts) {
            category(name, income: false);
          }
        }
        worth();
      case EntryType.transfer:
        money(e.to ?? '');
        if (e.fee > 0) category(e.feeAs ?? feeCategory, income: false);
        if (e.fee > 0 && from.foreign) {
          shapes.add(OldShape.foreignTransferFee);
        }
        if (from.currency != _account(e.to ?? '').currency &&
            e.received == null) {
          shapes.add(OldShape.crossCurrencyWithoutReceived);
        }
      case EntryType.buy || EntryType.sell || EntryType.dividend:
        if (from.foreign) shapes.add(OldShape.foreignTrade);
        if (e.holding == null &&
            (e.type != EntryType.dividend || e.isReduction)) {
          shapes.add(OldShape.tradeWithoutStock);
        }
    }
    return shapes;
  }
}
