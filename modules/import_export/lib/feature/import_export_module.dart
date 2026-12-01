import 'package:kernel/kernel.dart';

/// The import and export module as the app's composition root takes it
/// in: what it adds to the contribution points, and nothing else. The
/// app reaches the module's feature only through those points
/// (`lib/src/app/modules.dart` is the one place that names it).
abstract final class ImportExportModule {
  /// Who the module's contributions are from.
  static const owner = OwnerId('import_export');

  /// Adds the module's contributions to [contributions]; [host] is what
  /// the app gives every module. The import page and 匯入與匯出's card
  /// stay the app's while an import holds the app's accounts and
  /// categories, so nothing is added yet.
  static void install(Contributions contributions, ModuleHost host) {}
}
