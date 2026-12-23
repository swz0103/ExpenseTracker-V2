import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:expense_tracker/src/features/captures/model/mail_box.dart';

/// A Gmail in memory: a bank's [mails], the ministry's [invoices] and the
/// bank's [bills], the
/// latest first, each by its id, found by every search for theirs and
/// opened on asking. What is not a mail is what asking for it throws, or
/// its answer's status.
final class FakeGmail implements MailPort {
  FakeGmail([this.mails = const {}]);

  Map<String, Object?> mails;
  Map<String, Object?> invoices = const {};
  Map<String, Object?> bills = const {};

  /// Thrown in place of any answer while set, as with the phone offline.
  Exception? down;

  /// Waited for before each answer while set.
  Completer<void>? held;

  /// The searches made for the bank's, for the ministry's and for the
  /// bills, and the mails opened, in turn.
  final searches = <String>[];
  final invoiceSearches = <String>[];
  final billSearches = <String>[];
  final opened = <String>[];

  static const offline = SocketException('offline');

  @override
  Future<({int status, String body})> get(
    Uri url, {
    required Map<String, String> headers,
  }) async {
    final search = url.queryParameters['q'];
    final id = url.pathSegments.last;
    final (among, asked) = switch (search ?? '') {
      final s when s.contains('einvoice') => (invoices, invoiceSearches),
      final s when s.contains('電子帳單') => (bills, billSearches),
      _ => (mails, searches),
    };
    search == null ? opened.add(id) : asked.add(search);
    if (held case final held?) await held.future;
    if (down case final error?) throw error;
    final answer = search == null
        ? mails[id] ?? invoices[id] ?? bills[id]
        : {
            'messages': [
              for (final id in among.keys) {'id': id},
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

/// The ministry's mail of 2 December 2026 as Gmail gives it, its file
/// within: each of [bought], the number and the sum of an e-invoice of 5
/// November 2026.
Map<String, Object?> invoiceMail(List<(String number, int amount)> bought) => {
  'internalDate': '${DateTime(2026, 12, 2, 10).millisecondsSinceEpoch}',
  'payload': {
    'mimeType': 'multipart/mixed',
    'headers': [
      {'name': 'From', 'value': 'einvoice@einvoice.nat.gov.tw'},
      {'name': 'Subject', 'value': '財政部 消費發票彙整通知'},
    ],
    'parts': [
      {
        'mimeType': 'application/octet-stream',
        'filename': '20261202.csv',
        'body': {
          'data': base64Url.encode(
            utf8.encode(
              [
                '表頭=M|載具名稱|載具號碼|發票日期|商店統編|商店店名|發票號碼|總金額|發票狀態|',
                for (final (number, amount) in bought) ...[
                  'M|手機條碼|/ABC1234|20261105|12345678|早餐店|$number|$amount|開立|',
                  'D|$number|$amount|拿鐵|',
                ],
              ].join('\r\n'),
            ),
          ),
        },
      },
    ],
  },
};

/// 國泰世華's mail of 9 December 2026 as Gmail gives it, its [file] within.
Map<String, Object?> billMail(List<int> file) => {
  'internalDate': '${DateTime(2026, 12, 9, 11).millisecondsSinceEpoch}',
  'payload': {
    'mimeType': 'multipart/mixed',
    'headers': [
      {'name': 'From', 'value': 'service@pxbillrc01.cathaybk.com.tw'},
      {'name': 'Subject', 'value': '國泰世華銀行信用卡2026年12月電子帳單'},
    ],
    'parts': [
      {
        'mimeType': 'application/pdf',
        'filename': '信用卡電子帳單消費明細_11512.pdf',
        'body': {'data': base64Url.encode(file)},
      },
    ],
  },
};

/// A made-up bill opened by [billPassword]: 早餐店 75 on 5 December, STREAM
/// 390 abroad and its fee of 6 on the 6th, 測試書店 380 on the 8th, on the
/// card ending 1234. The captures module's tests say how it is made.
final billFile = File('../../modules/captures/test/fixtures/bill.pdf')
    .readAsBytesSync();
const billPassword = 'A123456789';

String _page(List<(String minute, int amount)> bought) => [
  '<tr><td>卡號後4碼：1234</td></tr>',
  for (final (minute, amount) in bought)
    '<tr><td>授權日期</td><td>授權時間</td></tr>'
        '<tr><td>2026/12/20</td><td>$minute</td></tr>'
        '<tr><td>消費金額</td><td>商店名稱</td><td>消費類別</td></tr>'
        '<tr><td>NT\$$amount</td><td> </td><td>餐飲</td></tr>',
].join();
