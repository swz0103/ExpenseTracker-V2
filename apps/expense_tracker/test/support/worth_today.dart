import 'package:expense_tracker/src/core/ledger/ledger.dart';

/// The parts of the one net worth (`BalanceService.netWorth`) the tests
/// read: what was `assets`, `cardDebt` and `loanDebt` before the one source
/// left [BalanceService.netWorth] the only sum of what is held and owed.
extension WorthOnDay on BalanceService {
  /// What every counted account holds at the end of [day], plus the
  /// shares then held: the held side of [netWorth].
  int heldOn(DateTime day) => netWorth(day).held;

  /// What [netWorth] counts owed at the end of [day] on the accounts of
  /// [kind], as a positive amount.
  int owedOnKind(DateTime day, AccountKind kind, AccountReader accounts) {
    var total = 0;
    for (final MapEntry(key: id, value: owed) in netWorth(day).owedBy.entries) {
      if (accounts.byId(id)?.kind == kind) total += owed;
    }
    return total;
  }
}
