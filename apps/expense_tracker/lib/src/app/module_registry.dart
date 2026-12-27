import 'package:kernel/kernel.dart' show Contributions, ModuleHost;

import 'modules.dart';

/// The modules' contributions, installed once and shared
/// by the screens (`ModulePages`).
final class ModuleRegistry {
  /// Installs the modules through [install], the app's composition root
  /// ([installModules]).
  ModuleRegistry([
    void Function(Contributions contributions, ModuleHost host) install =
        installModules,
  ]) {
    install(contributions, const ModuleHost());
  }

  /// What the modules add, to each point.
  final contributions = Contributions();
}
