import '../../../core/ledger/ledger.dart';

/// The categories of a reconciliation adjustment, D130's shape, which
/// tells it (with [reconcileNote]) for neither spending nor income
/// ([Entry.isReconciliation], D154): an expense when the book had more
/// than was counted, an income when less.
const reconcileSpending = feeCategory;
const reconcileIncome = otherIncomeCategory;

/// What the person counts in [account]: its balance as the bank or the
/// wallet shows it, or for a card or loan what is owed, as a positive
/// amount.
int countedBalance(Account account, int counted) =>
    account.kind.isDebt ? -counted : counted;

/// The book's balance of [account] as the person would count it: what is
/// owed, as a positive amount, for a card or loan.
int shownBalance(BalanceService balances, Account account) {
  final balance = balances.balance(account.id);
  return account.kind.isDebt ? -balance : balance;
}

/// The entry that brings [account]'s balance to what the person
/// [counted] (as [shownBalance] shows it), dated today, of D130's shape: an
/// expense when the book has more than is there, an income when less,
/// neither counted as spending or income (D154). Null when they agree.
/// Accounts in NT$ only: an adjustment elsewhere would need the day's rate.
Entry? reconcile(
  BalanceService balances,
  Account account,
  int counted, {
  required String id,
  required DateTime today,
}) {
  if (account.foreign) return null;
  final difference =
      countedBalance(account, counted) - balances.balance(account.id);
  if (difference == 0) return null;
  final found = difference > 0;
  return Entry(
    id: id,
    date: today,
    type: found ? EntryType.income : EntryType.expense,
    amount: difference.abs(),
    account: account.id,
    category: found ? reconcileIncome : reconcileSpending,
    note: reconcileNote,
    // Told by its mark from now on, whatever its note (D154).
    mark: EntryMark.reconciliation,
  );
}
