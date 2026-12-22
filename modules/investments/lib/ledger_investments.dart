/// The ledger_investments module's entry for the app (ADR-0016): its reads,
/// values, calculations and words. No page: pages come in through the
/// contribution points, installed from `feature.dart`.
library;

export 'src/calc/returns.dart';
export 'src/calc/short_names.dart' show shortNameOf;
export 'src/model/investments_book.dart';
export 'src/model/trade_reads.dart';
