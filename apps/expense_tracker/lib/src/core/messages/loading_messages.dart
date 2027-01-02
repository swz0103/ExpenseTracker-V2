import 'package:design/display/amount.dart' show CountUnit, countOf;
import 'package:design/words/words.dart';

import 'problem_messages.dart';
import '../ledger/persistence/quarantine.dart';
import '../ledger/persistence/renamed_starters.dart';
import '../ledger/persistence/upgrade_backup.dart';

// What opening the book tells the person: rows set aside, and a book that
// could not be opened at all; and the diagnostics either one exports.

/// The title of the notice of rows set aside as the book opened.
String quarantineTitle(int count) =>
    '有 ${countOf(count, CountUnit.entries)}資料讀不出來，已先隔離';

/// What the notice says of [rows]: what happened to them, and what is
/// safe to do.
String quarantineBody(List<QuarantinedRow> rows) {
  final newer = rows.where((r) => r.reason == QuarantineReason.newer).length;
  final lines = [
    '其他資料都正常，這些原樣留在手機上',
    if (newer > 0) '$newer 筆來自較新的 App，更新後就能打開',
    if (newer < rows.length) '可以從備份還原，或匯出診斷資料回報',
  ];
  return lines.join('\n');
}

/// The words of each reason a row is set aside.
String quarantineReason(QuarantinedRow row) => switch (row.reason) {
  QuarantineReason.unreadable => '讀不出來',
  QuarantineReason.newer => '由較新版本寫入（第 ${row.version} 版）',
  QuarantineReason.invalid => '內容不完整',
};

/// The words of each kind of row.
String _shelf(String shelf) => switch (shelf) {
  'account' => Words.account,
  'category' => Words.category,
  'entry' => Words.records,
  'budget' => '預算',
  'recurring' => Words.recurring,
  'trash' => '最近刪除',
  _ => shelf,
};

const quarantineRestore = '還原備份';
const quarantineContinue = '繼續使用';

/// The notice of a category renamed by an earlier version, what is kept
/// under its first name put under it as the book opened.
const reconnectedTitle = '改名的分類已接回';

/// What the notice says of [found]: what went where, and what that moves.
String reconnectedBody(List<Reconnected> found) => [
  for (final (id: _, :name, :into, :records) in found)
    records == 0
        ? '「$name」已改名為「$into」，App 自動記的之後會算在「$into」'
        : '「$name」已改名為「$into」，還記在「$name」的 '
              '${countOf(records, CountUnit.entries)}紀錄，現在算在「$into」',
  if (found.any((f) => f.records > 0)) '過去月份的分類金額會跟著變，紀錄的金額和日期都沒有改',
].join('\n');

/// The book could not be opened at all.
const loadFailedTitle = '帳本打不開';
const loadFailedBody = '資料沒有被改動。請再試一次，或從備份還原。';
const loadFailedRetry = Words.retry;
const loadFailedRestore = '從備份還原';

/// The ledger's file is damaged: told apart from a wrong password,
/// with what was done to it and what is safe to do.
const damagedTitle = '帳本檔案損毀';
const damagedBody = '檔案已另外留著，請從備份還原';

/// A book kept by an earlier version is not brought up to this one while
/// the copy kept first cannot be written.
const upgradeHeldTitle = '升級前的備份沒有完成';

/// Why the copy before the upgrade was not kept: no room, or another
/// failure, its error ([error]) never said as it is.
String upgradeHeldBody(UpgradeBackupProblem problem, Object error) {
  final cause = switch (problem) {
    UpgradeBackupProblem.noSpace => '手機空間不足',
    UpgradeBackupProblem.other => problemNote('無法先把帳本備份起來', error),
  };
  return '${endSentence(cause)}帳本沒有被改動。';
}

/// How much room the copy takes, and how to make it.
const upgradeHeldSpace = '清出一些空間，再按「再試一次」';
const upgradeHeldRetry = Words.retry;
const upgradeHeldSkip = '不備份，仍要升級';

/// The second question before going on without the copy.
const upgradeHeldConfirm = '不備份就升級？';
const upgradeHeldConfirmBody = '之後舊版打不開，出問題只能還原更早的備份';
const upgradeHeldConfirmAction = '仍要升級';

/// What is typed before [upgradeHeldConfirmAction] can be pressed.
const upgradeHeldConfirmWord = '升級';

/// The app could not start at all; what failed is in the diagnostics it
/// copies, never said on the page.
const startFailedTitle = '${Words.appName}無法啟動';
const startFailedBody = '資料沒有被改動。請再試，或複製診斷回報。';
const startFailedCopy = '複製診斷資料';
const startFailedCopied = '已複製診斷資料';

/// The name of the diagnostics file of an opening.
const openingReportName = '${Words.fileNameStart}打開診斷.txt';

/// The diagnostics of an opening, to export: which rows were set aside
/// and why, or what stopped the book opening ([failure], already cleaned
/// of what the person wrote), then [log], the diagnostics log. Never an
/// amount, a note or a name from a row.
String openingReport({
  List<QuarantinedRow> rows = const [],
  String? failure,
  String log = '',
}) => [
  '${Words.appName} 打開診斷',
  if (failure != null) '無法打開：$failure',
  if (rows.isNotEmpty) '隔離的資料：${countOf(rows.length, CountUnit.entries)}',
  for (final row in rows)
    '${_shelf(row.shelf)} ${row.key}：${quarantineReason(row)}'
        '${row.detail.isEmpty ? '' : '（${row.detail}）'}',
  if (log.isNotEmpty) ...['', '診斷紀錄', log],
].join('\n');
