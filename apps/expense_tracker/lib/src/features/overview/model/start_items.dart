import '../../../core/ledger/ledger.dart';
import '../../../core/messages/start_messages.dart';

/// What the card 開始使用 lists, in its order (N2, 2026-12-20).
enum StartItem {
  entry(StartWords.firstEntry, StartWords.toFirstEntry),
  accounts(StartWords.usualAccounts, StartWords.toAccounts),
  backup(StartWords.autoBackup, StartWords.toBackup),
  budget(StartWords.monthBudget, StartWords.toBudget);

  const StartItem(this.label, this.action);

  final String label;

  /// The word of the button that goes to where it is done.
  final String action;
}

/// How long a book counts as new.
const newBookFor = Duration(days: 30);

/// A book with nothing recorded, or its first entry under [newBookFor]
/// before [today]. An older one is in use: its owner knows the way, and is
/// not told how to start, whatever they never set.
bool isNewBook(EntryReader entries, DateTime today) {
  final first = entries.firstDate;
  return first == null || today.difference(first) < newBookFor;
}

/// Whether an account of money held has had its balance set: it starts at
/// other than 0, or has a 對帳調整. 帳戶 sets what an account starts at
/// while it has no records, and past them writes a 對帳調整 dated today
/// instead (D130), so either is a balance set (R140-2). Entries recorded
/// do not set one (R136-5).
bool balanceSet(AccountReader accounts, EntryReader entries) => accounts.open
    .where((a) => !a.kind.isDebt && a.kind != AccountKind.receivable)
    .any(
      (a) =>
          a.opening != 0 ||
          // Exception to as-of-today: a 對帳調整 is dated the day it is
          // written, and any one, whatever its day, is a balance set.
          entries.ofAccount(a.id).any((e) => e.isReconciliation),
    );

/// The accounts a new book comes with, by what the person sees of them.
final _starters = {for (final a in starterAccounts()) (a.name, a.kind)};

/// Whether the accounts are the person's own yet: a balance set, or an
/// account paid from that the book did not come with, added or renamed.
/// The app keeps no 常用帳戶 to look at: 記一筆 goes by what was used last.
bool usualAccountsSet(AccountReader accounts, EntryReader entries) =>
    balanceSet(accounts, entries) ||
    accounts.open.any(
      (a) =>
          a.kind != AccountKind.loan &&
          a.kind != AccountKind.receivable &&
          !_starters.contains((a.name, a.kind)),
    );

/// Each thing the card lists and whether it is done, read off the book and
/// the backup settings each time: nothing is ticked by hand or kept apart,
/// so the card never says done of what was taken away again. [backupOn] is
/// null while that cannot be told, and 開啟自動備份 is then left out.
Map<StartItem, bool> startItems({
  required EntryReader entries,
  required AccountReader accounts,
  required BudgetReader budgets,
  required bool? backupOn,
}) => {
  StartItem.entry: entries.firstDate != null,
  StartItem.accounts: usualAccountsSet(accounts, entries),
  StartItem.backup: ?backupOn,
  StartItem.budget: budgets.all.any((b) => b.limit > 0),
};
