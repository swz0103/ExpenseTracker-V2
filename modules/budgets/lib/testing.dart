/// The ledger_budgets module's entry for tests outside it (ADR-0016): what the
/// app's tests check that the app's `lib/` does not use. The app's `lib/` never
/// imports it.
library;

export 'src/calc/budget_month.dart';
