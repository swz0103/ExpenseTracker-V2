/// The ledger_reports module's entry for tests outside it (ADR-0016): what the
/// app's tests check that the app's `lib/` does not use. The app's `lib/` never
/// imports it.
library;

export 'src/calc/comparison.dart';
export 'src/calc/report.dart';
export 'src/calc/report_period.dart';
export 'src/feature/category_bubbles.dart';
export 'src/feature/category_trends.dart';
export 'src/feature/report_blocks.dart';
export 'src/feature/reports.dart';
