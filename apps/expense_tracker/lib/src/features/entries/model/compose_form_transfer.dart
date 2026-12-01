import 'package:design/words/words.dart';

import '../../../core/ledger/ledger.dart';
import 'compose_form.dart';

// A transfer: its two ends, and what each holds once it is made.

extension TransferFields on ComposeForm {
  /// The category a transfer's fee is spending under: a payment into a
  /// loan pays interest (D131, [interestCategory]); any other, the
  /// [feeCategory] it always had (null).
  String? get feeAs =>
      ledger.account(to).kind == AccountKind.loan ? interestCategory : null;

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

/// Gives [ledger] the category [made]'s fees are spending under when it
/// has none: a loan repayment's 利息 (D131), the first time one is saved.
void giveFeeCategory(Ledger ledger, List<Entry> made) {
  if (made.any((e) => e.feeAs == interestCategory) &&
      ledger.categories.byName(interestCategory).id.isEmpty) {
    ledger.categoryCommands.addCategory(interestCategoryRecord());
  }
}
