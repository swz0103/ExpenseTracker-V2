import 'package:design/words/words.dart';

import '../../../core/ledger/ledger.dart';
import 'compose_form.dart';

// A transfer: its two ends, and what each holds once it is made.

extension TransferFields on ComposeForm {
  /// The category a transfer's fee is spending under: a payment into a
  /// loan pays interest (D131, [loanInterestOf]); any other, the
  /// [feeCategory] it always had (null). A transfer opened again keeps
  /// what its fee was under while it goes to the same account with the
  /// same fee: an old payment's bank fee is not turned into interest
  /// (review 62, 6).
  String? get feeAs {
    if (editing case final old?
        when old.type == EntryType.transfer && old.to == to && old.fee == fee) {
      return old.feeAs;
    }
    return ledger.account(to).kind == AccountKind.loan
        ? loanInterestOf(ledger).name
        : null;
  }

  /// What the fee is called: 利息 on a payment into a loan, else 手續費.
  String get feeLabel => feeAs == null ? Words.fee : Words.interest;

  /// What the account paid from holds once the transfer is made: less
  /// the amount and any fee.
  int get fromAfter =>
      ledger.balanceService.balance(account) - amount - (takesFee ? fee : 0);

  /// What the account paid into holds once the transfer is made: more
  /// what arrives, in its own currency when they differ.
  int get toAfter =>
      ledger.balanceService.balance(to) +
      (crossing ? receivedValue ?? 0 : amount);

  /// Pays from [id] instead; an amount received was in the other end's
  /// terms, so it is worked out again.
  void setFrom(String id) {
    account = id;
    received = null;
  }

  /// Pays into [id] instead, as [setFrom] does.
  void setTo(String id) {
    to = id;
    received = null;
  }
}

/// The spending category of a loan's interest in [ledger]
/// ([loanInterestCategory]): its name, and the category to make with the
/// save when the book has none yet.
({String? name, Category? add}) loanInterestOf(Ledger ledger) =>
    loanInterestCategory((name) {
      final found = ledger.categories.byName(name);
      return found.id.isEmpty ? null : found;
      // Exception to as-of-today: the latest interest of any day names its category.
    }, ledger.entries.all.reversed);

/// The categories [made]'s fees go under that [ledger] has none of yet:
/// a loan repayment's interest the first time one is saved (D131), made
/// in the same save (review 62, 8).
List<Category> feeCategoriesOf(Ledger ledger, List<Entry> made) {
  final add = loanInterestOf(ledger).add;
  return add != null && made.any((e) => e.feeAs == add.name) ? [add] : const [];
}
