import '../services/budget_service.dart';
import 'budget_rules.dart';

/// The whole budget's status: the one reading 更多, the overview, the home
/// widget and 預算管理 all show (review 48 #6).
extension WholeBudgetStatus on BudgetService {
  /// Where all spending of [year]/[month] stands against what the whole
  /// budget allows it: within, near its warning share, or over; null when
  /// it allows nothing (none set).
  BudgetStatus? wholeStatus(int year, int month) {
    final whole = wholeBudget(year, month);
    if (whole == null) return null;
    return budgetStatus(
      spent: whole.spent,
      limit: whole.allowed,
      warningPercent: whole.warning,
    );
  }
}
