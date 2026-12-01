import 'package:flutter_test/flutter_test.dart';
import 'package:kernel/kernel.dart';
import 'package:ledger_reports/feature/reports_module.dart';

void main() {
  test('the module installs', () {
    ReportsModule.install(Contributions(), const ModuleHost());
    expect(ReportsModule.owner, const OwnerId('reports'));
  });
}
