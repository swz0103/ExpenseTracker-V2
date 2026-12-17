import 'package:flutter_test/flutter_test.dart';
import 'package:kernel/kernel.dart';
import 'package:ledger_import_export/src/feature/import_export_card.dart';
import 'package:ledger_import_export/src/feature/import_export_module.dart';
import 'package:shell/points.dart';

import '../support/fake_book.dart';
import '../support/fake_reads.dart';

void main() {
  test('the module adds 匯入與匯出 to 設定, found by its topics', () {
    final contributions = Contributions();
    ImportExportModule.install(
      contributions,
      const ModuleHost(),
      reads: (book) => FakeReads(FakeBook()),
      looks: FakeLooks().looks,
    );
    expect(ImportExportModule.owner, const OwnerId('import_export'));
    final item = contributions.of(ShellPoints.settings).single;
    expect(item.page, ImportExportSettings.page);
    expect(item.page, const SettingsPageKey('importExport'));
    expect(item.key, 'importExport');
    expect(item.topics, ImportExportSection.topics);
    expect(item.topics, hasLength(3));
  });
}
