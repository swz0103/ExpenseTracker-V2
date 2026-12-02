import '../../../core/ledger/ledger.dart';
import '../../../core/messages/validation_messages.dart';
import 'account_form.dart';

// A loan's own count of its periods paid on its form (D144): 目前已繳幾期,
// or 剩餘期數 typed instead, kept with the terms from the day it is given.

extension LoanPeriodsFields on AccountForm {
  _Periods get _state =>
      _periodsOf[this] ??= _Periods(_startPeriods(ledger, old));

  /// 目前已繳幾期 as typed, or the periods left when [periodsAsLeft];
  /// empty leaves the count to the payments.
  String get periods => _state.typed;
  set periods(String typed) => _state.typed = typed;
  bool get periodsAsLeft => _state.asLeft;

  /// Types the count as the periods left instead, or back, the typed
  /// count turned the other way while the months are known.
  void turnPeriods() {
    final paid = typedPeriods;
    _state.asLeft = !_state.asLeft;
    final term = typedMonths;
    if (paid != null && term != null) {
      periods = '${periodsAsLeft ? term - paid : paid}';
    }
  }

  /// The count as typed, whichever way; null when it is no number.
  int? get periodsTyped => AccountForm.wholeOf(periods);

  /// The periods paid as typed; null while none is typed or what is
  /// typed is no count from nothing to the months ([periodsProblem]).
  int? get typedPeriods {
    final n = periodsTyped;
    final term = typedMonths;
    if (n == null || n < 0 || (term != null && n > term)) return null;
    if (!periodsAsLeft) return n;
    return term == null ? null : term - n;
  }

  /// What is wrong with the count as typed; null when it is fine or empty.
  String? get periodsProblem =>
      loan && periods.trim().isNotEmpty && typedPeriods == null
      ? LoanFormWords.periodsBad
      : null;

  /// The count the payments give, shown while none is typed.
  int get inferredPeriods => switch (old) {
    final old? =>
      ledger.balanceService
          .loanProgress(old, terms: loanTerms, start: start)
          .periodsPaid,
    null => 0,
  };

  /// The count kept with the terms: as it was when left as opened, none
  /// once emptied, else the one typed, from today.
  LoanAnchor? get keptAnchor {
    final account = old;
    final kept = account == null ? null : ledger.loanOf(account.id)?.anchor;
    if (!periodsAsLeft && periods.trim() == _state.atOpen) return kept;
    if (periods.trim().isEmpty) return null;
    final paid = typedPeriods;
    return paid == null ? kept : (periods: paid, asOf: ledger.today);
  }
}

/// What the count's field holds: as it opened, as typed, and which way.
final class _Periods {
  _Periods(this.atOpen) : typed = atOpen;

  final String atOpen;
  String typed;
  bool asLeft = false;
}

/// The count's field of each form, kept beside it.
final _periodsOf = Expando<_Periods>();

/// [old]'s own count of periods paid as of today (D144); empty when it
/// has none, its count then worked out from its payments.
String _startPeriods(Ledger ledger, Account? old) {
  if (old == null || ledger.loanOf(old.id)?.anchor == null) return '';
  return '${ledger.balanceService.loanProgress(old).periodsPaid}';
}
