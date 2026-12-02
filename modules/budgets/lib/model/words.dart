/// The words the budgets module says outside its page, in one place
/// (rule B9 for a module).
library;

/// What a budget for all spending is kept under, in place of a
/// category: a name the book keeps as data, written here as the module's
/// one place for its words.
const allSpending = '全部支出';

/// The words of 預算管理's button on 更多.
abstract final class BudgetWords {
  /// The page's name.
  static const title = '預算管理';

  /// The button's line when no whole budget is set.
  static const notSet = '還沒設定';
}
