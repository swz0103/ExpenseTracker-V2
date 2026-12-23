/// The ledger_recap module's entry for the app (ADR-0016): its reads,
/// calculations and words. No page: pages come in through the
/// contribution points, installed from `feature.dart`.
library;

export 'src/calc/recap.dart' show hasRecap;
export 'src/model/recap_reads.dart';
export 'src/model/words.dart';
