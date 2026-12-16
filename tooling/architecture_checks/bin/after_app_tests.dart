import 'dart:io';

import 'check_coverage.dart' as check_coverage;
import 'declaration_coverage.dart' as declaration_coverage;
import 'status.dart' as status;

/// What CI reads from the app's coverage once its tests ran, in one
/// process: the 現況 figures ([status]), coverage by class and function
/// ([declaration_coverage]), then the line coverage floor of each package
/// named ([check_coverage]). Each of the three alone compiles
/// package:analyzer again (about 15 s each with `dart run`, review 158
/// R158-4); here it is compiled once. Run from the app:
///
///     dart run ../../tooling/architecture_checks/bin/after_app_tests.dart \
///       apps/expense_tracker
///
/// Fails when any of them does: [declaration_coverage] sets [exitCode]
/// and lets the floors still be read, [check_coverage] exits on a floor
/// broken.
void main(List<String> args) {
  status.main();
  declaration_coverage.main(const []);
  check_coverage.main(args);
}
