import '../../../core/ledger/ledger.dart';
import '../../../core/messages/validation_messages.dart';
import 'account_form.dart';
import 'account_form_card.dart';

// What is asked before a new account is kept.

extension SaveDoubt on AccountForm {
  /// What to ask before a new account is kept where a slip of the keys
  /// would put it: a cash, bank or payment account below zero, or a card
  /// owing more than its limit. Null when nothing is in doubt, and for an
  /// account being changed, whose balance a 對帳調整 moves.
  String? get saveDoubt {
    final typed = typedBalance;
    if (old != null || typed == null) return null;
    if (card) {
      final most = typedLimit;
      return most != null && most > 0 && -typed > most ? overLimitWords : null;
    }
    if (kind.isDebt || kind == AccountKind.receivable) return null;
    return typed < 0 ? negativeOpeningWords : null;
  }
}
