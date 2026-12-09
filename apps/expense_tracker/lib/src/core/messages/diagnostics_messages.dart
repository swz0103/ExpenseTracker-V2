import 'package:design/words/words.dart';

/// What the person is told of faults nobody foresaw
/// (unhandled_errors.dart).
abstract final class DiagnosticsMessages {
  /// The one note the person gets, in a release build, when a fault
  /// nobody foresaw happens: that it happened, and where it was kept.
  static const unforeseenNote = '發生未預期的錯誤，已記在「設定 › 關於 › 診斷」';
}

/// Saving the diagnostics, from wherever it is offered, and its answer.
const diagnosticsExport = '匯出診斷';
const diagnosticsExported = '已匯出診斷資料';

/// The name of the diagnostics file saved from 關於.
const diagnosticsReportName = '${Words.fileNameStart}診斷紀錄.txt';
