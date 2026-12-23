/// The ledger_captures module's entry for the app (ADR-0016): its reads, values,
/// calculations and words. No page: pages come in through the contribution
/// points, installed from `feature.dart`.
library;

export 'src/calc/capture_draft.dart';
export 'src/calc/mail.dart';
export 'src/calc/mail_reader.dart';
export 'src/calc/pdf/pdf_file.dart' show Inflate;
export 'src/calc/sure_drafts.dart';
export 'src/calc/notice.dart';
export 'src/model/capture_sources.dart';
export 'src/model/captures_book.dart';
export 'src/model/mail_access.dart';
export 'src/model/notice_access.dart';
export 'src/model/words.dart';
