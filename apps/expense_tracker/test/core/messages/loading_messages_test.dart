import 'package:expense_tracker/src/core/ledger/persistence/ledger_data_source.dart';
import 'package:expense_tracker/src/core/ledger/persistence/quarantine.dart';
import 'package:expense_tracker/src/core/ledger/persistence/upgrade_backup.dart';
import 'package:expense_tracker/src/core/messages/loading_messages.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const rows = [
    QuarantinedRow(
      'entry',
      'e1',
      QuarantineReason.unreadable,
      detail: 'not JSON',
    ),
    QuarantinedRow('budget', 'c1', QuarantineReason.newer, version: 3),
    QuarantinedRow(
      'account',
      'a1',
      QuarantineReason.invalid,
      detail: 'FormatException: Expected a whole number',
    ),
  ];

  test('the notice says how many, and what a later version wrote', () {
    expect(quarantineTitle(3), '有 3 筆資料讀不出來，已先隔離');
    final body = quarantineBody(rows);
    expect(body, contains('1 筆來自較新的 App'));
    expect(body, contains('原樣留在手機上'));
    expect(
      quarantineBody([rows[1]]),
      isNot(contains('從備份還原')),
      reason: 'only a later version wrote it: updating the app is the way',
    );
  });

  test('the report lists each row by where it is kept, and why', () {
    expect(
      openingReport(rows: rows, log: '2026-10-04 打開帳本'),
      'Extra 記帳 打開診斷\n'
      '隔離的資料：3 筆\n'
      '紀錄 entry/e1：讀不出來（not JSON）\n'
      '預算 budget/c1：由較新版本寫入（第 3 版）\n'
      '帳戶 account/a1：內容不完整'
      '（FormatException: Expected a whole number）\n'
      '\n'
      '診斷紀錄\n'
      '2026-10-04 打開帳本',
    );
    expect(
      openingReport(failure: 'SqliteException: disk I/O error'),
      'Extra 記帳 打開診斷\n無法打開：SqliteException: disk I/O error',
    );
  });

  test('what is told of a row never quotes it', () {
    final detail = quarantineDetail(
      const FormatException('amount: expected words', '{"note":"祕密"}', 3),
    );
    expect(detail, 'FormatException: amount: expected words');
    expect(quarantineDetail(StateError('x')), 'StateError');
  });

  test('the held upgrade says its cause as one sentence, closed once', () {
    // An error the person can act on: its sentence, then this page's.
    expect(
      upgradeHeldBody(
        UpgradeBackupProblem.other,
        const DataSourceException('x'),
      ),
      '無法先把帳本備份起來：帳本無法寫入，請重新打開 App 再試。'
      '帳本沒有被改動。',
    );
    expect(
      upgradeHeldBody(UpgradeBackupProblem.other, StateError('x')),
      '無法先把帳本備份起來，可在診斷匯出詳細資料。'
      '帳本沒有被改動。',
    );
    expect(
      upgradeHeldBody(UpgradeBackupProblem.noSpace, StateError('x')),
      '手機空間不足。帳本沒有被改動。',
    );
  });

  test('a category found renamed: what went where, and what that moves', () {
    const kept = (id: 'a', name: '其他支出', into: '雜項', records: 1234);
    const none = (id: 'b', name: '股息收入', into: '配息', records: 0);
    expect(
      reconnectedBody([kept]),
      '「其他支出」已改名為「雜項」，還記在「其他支出」的 1,234 筆紀錄，現在算在「雜項」\n'
      '過去月份的分類金額會跟著變，紀錄的金額和日期都沒有改',
    );
    // Nothing kept under the old name: no month moves.
    expect(reconnectedBody([none]), '「股息收入」已改名為「配息」，App 自動記的之後會算在「配息」');
    expect(reconnectedBody([kept, none]).split('\n'), hasLength(3));
  });
}
