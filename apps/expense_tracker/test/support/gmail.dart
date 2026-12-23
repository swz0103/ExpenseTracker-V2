import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:expense_tracker/src/features/captures/model/mail_box.dart';

/// A Gmail in memory: [mails], the latest first, each by its id, found by
/// every search and opened on asking. What is not a mail is what asking
/// for it throws, or its answer's status.
final class FakeGmail implements MailPort {
  FakeGmail([this.mails = const {}]);

  Map<String, Object?> mails;

  /// Thrown in place of any answer while set, as with the phone offline.
  Exception? down;

  /// Waited for before each answer while set.
  Completer<void>? held;

  /// The searches made, and the mails opened, in turn.
  final searches = <String>[];
  final opened = <String>[];

  static const offline = SocketException('offline');

  @override
  Future<({int status, String body})> get(
    Uri url, {
    required Map<String, String> headers,
  }) async {
    final search = url.queryParameters['q'];
    final id = url.pathSegments.last;
    search == null ? opened.add(id) : searches.add(search);
    if (held case final held?) await held.future;
    if (down case final error?) throw error;
    final answer = search == null
        ? mails[id]
        : {
            'messages': [
              for (final id in mails.keys) {'id': id},
            ],
          };
    return switch (answer) {
      final int status => (status: status, body: ''),
      final Exception error => throw error,
      _ => (status: 200, body: jsonEncode(answer)),
    };
  }
}

/// 國泰世華's daily mail as Gmail gives it: each of [bought], the minute
/// and the sum of a purchase of 20 December 2026 on the card ending 1234.
Map<String, Object?> cathayMail(
  List<(String minute, int amount)> bought, {
  String from = 'a@cathaybk.com.tw',
  String subject = '國泰世華銀行消費彙整通知',
}) => {
  'internalDate': '${DateTime(2026, 12, 21, 15).millisecondsSinceEpoch}',
  'payload': {
    'mimeType': 'text/html',
    'headers': [
      {'name': 'From', 'value': '某銀行 <$from>'},
      {'name': 'Subject', 'value': subject},
    ],
    'body': {'data': base64Url.encode(utf8.encode(_page(bought)))},
  },
};

String _page(List<(String minute, int amount)> bought) => [
  '<tr><td>卡號後4碼：1234</td></tr>',
  for (final (minute, amount) in bought)
    '<tr><td>授權日期</td><td>授權時間</td></tr>'
        '<tr><td>2026/12/20</td><td>$minute</td></tr>'
        '<tr><td>消費金額</td><td>商店名稱</td><td>消費類別</td></tr>'
        '<tr><td>NT\$$amount</td><td> </td><td>餐飲</td></tr>',
].join();
