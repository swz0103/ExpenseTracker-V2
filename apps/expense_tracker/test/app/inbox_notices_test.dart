import 'dart:convert';
import 'dart:typed_data';

import 'package:expense_tracker/src/app/inbox_notices.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vault/backup_security.dart';

/// The bank's notices taken out of what the phone left in the inbox.
void main() {
  InboxItem item(String name, Object? json) => (
    name: name,
    plain: json == null ? null : Uint8List.fromList(utf8.encode('$json')),
  );
  String notice(Map<String, Object?> more) => jsonEncode({
    'kind': 'notice',
    'id': 'n1',
    'from': 'com.cathaybk.mymobibank.android',
    'at': '2026-12-20T10:25',
    'text':
        r'【刷卡通知】金額NT$75元 卡號末四碼1234於 2026/12/20 10:24'
        '在早餐店刷卡，點擊查看消費明細',
    ...more,
  });

  test('a notice is read as its purchase; the rest is left as it came', () {
    final rest = [
      item('1.json', '{"kind":"confirm","recurring":"r","day":"2026-10-05"}'),
      // One that would not open, one that is not JSON.
      item('2.json', null),
      item('3.json', '不是 JSON'),
    ];
    final sorted = sortInbox([
      rest[0],
      item('n.json', notice({})),
      ...rest.skip(1),
    ]);
    final heard = sorted.heard.single;
    expect((heard.id, heard.amount, heard.merchant), ('n1', 75, '早餐店'));
    expect(heard.at, DateTime.utc(2026, 12, 20, 10, 24));
    expect(sorted.rest, rest);
  });

  test('one no reader reads came at the minute the phone says', () {
    final heard = sortInbox([
      item('n.json', notice({'text': '【刷卡通知】已取消', 'at': '2026-12-20T09:07'})),
    ]).heard.single;
    expect(heard.text, '【刷卡通知】已取消');
    expect(heard.at, DateTime.utc(2026, 12, 20, 9, 7));
  });

  test('one that lacks a part, or names no such day, is left for the '
      'person to be told of', () {
    for (final more in [
      {'id': ''},
      {'text': null},
      {'at': '今天'},
      {'from': 3},
    ]) {
      final sorted = sortInbox([item('n.json', notice(more))]);
      expect(sorted.heard, isEmpty, reason: '$more');
      expect(sorted.rest, hasLength(1));
    }
  });
}
