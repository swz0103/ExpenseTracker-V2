import 'package:flutter_test/flutter_test.dart';
import 'package:kernel/kernel.dart';
import 'package:ledger_import_export/feature/import_export_module.dart';

void main() {
  test('the module installs', () {
    ImportExportModule.install(Contributions(), const ModuleHost());
    expect(ImportExportModule.owner, const OwnerId('import_export'));
  });
}
