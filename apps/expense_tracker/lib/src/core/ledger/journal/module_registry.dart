import 'package:kernel/kernel.dart'
    show BookReader, Contributions, ModuleHost, Valuer;

import 'valuation.dart' show valueAsTheApp;

/// The modules' contributions, installed once (review 62 #9) and shared by
/// the screens (`ModulePages`) and the journal's reader (`JournalKeeper`).
///
/// A module is installed with a [ModuleHost] whose valuer and reader stand
/// for whichever book is open: the journal binds them ([bind]) each time
/// it reads, so what was installed before any book was open values the
/// book open now.
final class ModuleRegistry {
  /// Installs the modules through [install], the app's composition root
  /// (app/modules.dart), or only the app's own valuer.
  ModuleRegistry([
    void Function(Contributions contributions, ModuleHost host) install =
        valueAsTheApp,
  ]) {
    install(
      contributions,
      ModuleHost(
        valuer: (unit, amount, asOf) => _valuer?.call(unit, amount, asOf),
        reader: () => _reader!(),
      ),
    );
  }

  /// What the modules add, to each point.
  final contributions = Contributions();

  Valuer? _valuer;
  BookReader Function()? _reader;

  /// Values and reads through [valuer] and [reader], the open book's,
  /// from now on.
  void bind({required Valuer valuer, required BookReader Function() reader}) {
    _valuer = valuer;
    _reader = reader;
  }
}
