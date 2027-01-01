import 'dart:io';
import 'dart:typed_data';

import 'package:domain/testing.dart';

export 'package:domain/testing.dart' show Drawn;

/// A PDF laid out as 國泰世華's bills are, [pages] of words, locked with
/// [password] unless there is none.
Uint8List billPdf(List<List<Drawn>> pages, {String? password = 'A123456789'}) =>
    writtenPdf(pages, pack: zlib.encode, password: password);

/// A line of a made-up bill: `amount` as it is written, the rest as the
/// columns have them.
typedef BillRow = ({
  String day,
  String posted,
  String what,
  String amount,
  String card,
  String country,
  String currency,
});

BillRow billRow(
  String day,
  String what,
  String amount, {
  String? posted,
  String card = '1234',
  String country = 'TW',
  String currency = 'TWD',
}) => (
  day: day,
  posted: posted ?? day,
  what: what,
  amount: amount,
  card: card,
  country: country,
  currency: currency,
);

/// A row of what the bank itself charges: with no country.
BillRow feeRow(String day, String what, String amount) =>
    billRow(day, what, amount, country: '', currency: '');

/// The pages of a bill as 國泰世華 lays it out: [rows] (and [more] on the
/// page after), after what was owed [before] and [paid]; [total], and what
/// is paid in instalments, each `(day, what, whole)`.
List<List<Drawn>> billPages(
  List<BillRow> rows, {
  List<BillRow> more = const [],
  String before = '1,000',
  String paid = '-1,000',
  required String total,
  List<(String, String, String)> plans = const [],
}) => [
  [(222, 768.2, '115/12/07', 52), (232, 968.2, '信用卡帳單', 55)],
  [
    ..._heads(860),
    ..._sum(843, '上期帳單總額', before),
    ..._row(
      831,
      billRow('11/23', '本行自動扣繳', paid, card: '', country: '', currency: ''),
    ),
    ..._sum(821, '繳款小計', paid),
    for (final (i, row) in rows.indexed) ..._row(797 - 12.0 * i, row),
    (280, 21.5, '-----接次頁-----', 56),
  ],
  [
    ..._heads(909),
    for (final (i, row) in more.indexed) ..._row(892 - 12.0 * i, row),
    ..._sum(667, '正卡本期消費', total),
    ..._sum(643, '本期應繳總額', total),
    (30, 629, '本行保留變更或終止本服務之權利', 200),
    (69, 450, '消費日', 27),
    (167, 450, '分期交易摘要', 54),
    (291, 450, '分期總金額', 45),
    for (final (i, (day, what, whole)) in plans.indexed) ...[
      (63, 437 - 12.0 * i, day, 39),
      (115, 437 - 12.0 * i, what, 106),
      (308, 437 - 12.0 * i, '         $whole', 44),
      (535, 437 - 12.0 * i, '1234', 20),
    ],
  ],
];

List<Drawn> _heads(double y) => [
  (342, y + 4.5, '卡號', 17),
  (372, y + 4.5, '行動卡號', 34),
  (415, y + 4.5, '消費', 17),
  (38, y, '消費日', 25),
  (119, y, '交易說明', 34),
  (289, y, '新臺幣金額', 42),
  (447, y, '幣別', 17),
  (508, y, '外幣金額', 34),
  (551, y, '折算日', 26),
  (82, y - 4.6, '起息日', 26),
  (338, y - 4.6, '後四碼', 25),
  (376, y - 4.6, '後四碼', 26),
  (415, y - 4.6, '國家', 17),
];

List<Drawn> _sum(double y, String what, String amount) => [
  (119, y, what, 51),
  _amount(y, amount),
];

/// An amount ends where its column does.
Drawn _amount(double y, String amount) =>
    (331 - 4.5 * amount.length, y, amount, 4.5 * amount.length);

List<Drawn> _row(double y, BillRow row) => [
  (40, y, row.day, 21),
  (84, y, row.posted, 21),
  (119, y, row.what, 8.5 * row.what.length),
  _amount(y, row.amount),
  if (row.card.isNotEmpty) (341, y, row.card, 19),
  if (row.country.isNotEmpty) (418, y, row.country, 12),
  if (row.currency.isNotEmpty) (446, y, row.currency, 19),
];
