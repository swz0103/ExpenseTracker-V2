import 'package:kernel/kernel.dart';
import 'package:shell/points.dart';

import '../model/import_reads.dart';
import 'import_export_card.dart';
import 'import_looks.dart';

/// The pages of 設定 the import and export module adds to.
abstract final class ImportExportSettings {
  /// 匯入與匯出.
  static const page = SettingsPageKey('importExport');
}

/// The import and export module as the app's composition root takes it
/// in: what it adds to the contribution points, and nothing else. The
/// app reaches the module's feature only through those points
/// (`lib/src/app/modules.dart` is the one place that names it).
abstract final class ImportExportModule {
  /// Who the module's contributions are from.
  static const owner = OwnerId('import_export');

  /// Adds the module's contributions to [contributions]: 匯入與匯出's
  /// cards on 設定, found by search through their topics. [reads] reads
  /// the import's book from the one a page is given, and [looks] is what
  /// the app draws and does for it; [host] is what the app gives every
  /// module.
  static void install(
    Contributions contributions,
    ModuleHost host, {
    required ImportReads Function(BookView book) reads,
    required ImportLooks looks,
  }) {
    contributions
        .on(ShellPoints.settings)
        .add(
          owner,
          SettingsItem(
            page: ImportExportSettings.page,
            key: 'importExport',
            topics: ImportExportSection.topics,
            order: 0,
            build: (context, page) => ImportExportSection(
              book: ImportExportBook(reads(page.book), page.book, looks),
            ),
          ),
        );
  }
}
