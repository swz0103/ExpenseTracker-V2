import 'package:kernel/kernel.dart';

/// The reports module as the app's composition root takes it in: what it
/// adds to the contribution points, and nothing else. The app reaches
/// the module's feature only through those points
/// (`lib/src/app/modules.dart` is the one place that names it).
abstract final class ReportsModule {
  /// Who the module's contributions are from.
  static const owner = OwnerId('reports');

  /// Adds the module's contributions to [contributions]; [host] is what
  /// the app gives every module.
  static void install(Contributions contributions, ModuleHost host) {}
}
