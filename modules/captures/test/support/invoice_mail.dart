import 'dart:convert';

import 'package:ledger_captures/ledger_captures.dart';

/// One invoice of the ministry's file as a test needs it, made up.
typedef Invoiced = ({String day, String shop, String number, String sum});

/// The file sent along with the ministry's monthly mail, laid out as it
/// does: what the lines hold, then each invoice with the two things bought
/// on it.
String invoiceFile(List<Invoiced> invoices) => [
  '\u{FEFF}表頭=M|載具名稱|載具號碼|發票日期|商店統編|商店店名|發票號碼|總金額|發票狀態|',
  '明細=D|發票號碼|小計|品項名稱|',
  for (final i in invoices) ...[
    'M|手機條碼|/ABC1234|${i.day}|12345678|${i.shop}|${i.number}|${i.sum}|開立|',
    'D|${i.number}|40|拿鐵|',
    'D|${i.number}|25|御飯糰|',
  ],
].map((line) => '$line\r\n').join();

/// The mail that [file] came with.
Mail invoiceMail(String file) => Mail(
  id: 'i1',
  from: 'einvoice@einvoice.nat.gov.tw',
  at: DateTime.utc(2026, 12, 2, 10, 5),
  subject: '財政部 消費發票彙整通知',
  verified: true,
  file: utf8.encode(file),
);
