import 'dart:io';
import 'dart:typed_data';

import 'package:domain/testing.dart';

/// A trade as a day's statement writes it.
typedef DailyRow = ({
  String name,
  String kind,
  String shares,
  String price,
  String amount,
  String fee,
  String tax,
  String paid,
});

/// A broker's statement of one day's trades as a PDF: the day stands once,
/// in a table of its own over the trades; the headings take two lines
/// where a column holds two figures, and so does each trade, what was paid
/// over the line its other figures are on. Sums follow.
///
/// One page for each of [pages], the headings on every one; [days] are
/// what the table over the first says, one a line, and [dayOver] what it
/// calls them, each with the day of [settles] it is settled on.
Uint8List dailyStatementPdf(
  List<List<DailyRow>> pages, {
  List<String> days = const ['2025/03/12'],
  String dayOver = '成交日期',
  List<String> settles = const ['2025/03/14'],
  String? password = 'A123456789',
}) => writtenPdf(
  [
    for (final (i, rows) in pages.indexed)
      [
        if (i == 0) ..._dayTable(dayOver, days, settles),
        ..._headings,
        for (final (r, row) in rows.indexed) ..._row(row, _first - 50.0 * r),
        if (i == pages.length - 1) ..._sums(_first - 50.0 * rows.length),
      ],
  ],
  pack: zlib.encode,
  password: password,
);

/// How high the first trade's figures stand.
const _first = 425.0;

List<Drawn> _dayTable(
  String dayOver,
  List<String> days,
  List<String> settles,
) => [
  _at(619, 592, '客戶淨收(+)/付(-)金額'),
  _at(83, 585, dayOver),
  _at(240, 585, '交割日期'),
  _at(362, 585, '預收款'),
  _at(450, 585, '留置款'),
  _at(619, 578, '客戶淨收(+)/付(-)點數'),
  for (final (i, day) in days.indexed) ...[
    _at(633, 564 - 24.0 * i, '-1,000'),
    _at(83, 557 - 24.0 * i, day),
    if (i < settles.length) _at(240, 557 - 24.0 * i, settles[i]),
    _at(362, 557 - 24.0 * i, '0'),
    _at(450, 557 - 24.0 * i, '0'),
    _at(633, 550 - 24.0 * i, '+0'),
  ],
];

const _columns = [
  53.0, 114.0, 152.0, 192.0, 248.0, 306.0, 344.0, //
];

List<Drawn> get _headings => [
  _at(53, 510, '交易明細'),
  _at(413, 487, '客戶應收付額'),
  _at(498, 483, '融資自備款/'),
  _at(561, 483, '融資金額/'),
  for (final (i, name) in const [
    '商品名稱', '類別', '成交股數', '單價', '成交金額', '手續費', '交易稅', //
  ].indexed)
    _at(_columns[i], 474, name),
  _at(631, 474, '融券手續費'),
  _at(696, 474, '債息利息'),
  _at(747, 474, '委託書號'),
  _at(498, 465, '融券擔保品'),
  _at(561, 465, '融券保證金'),
  _at(413, 462, '預收款/留置款'),
];

List<Drawn> _row(DailyRow row, double y) => [
  _at(413, y + 13, row.paid),
  for (final (i, cell) in [
    row.name, row.kind, row.shares, row.price, row.amount, row.fee, row.tax, //
  ].indexed)
    if (cell.isNotEmpty) _at(_columns[i], y, cell),
  for (final x in const [498.0, 561.0, 631.0, 696.0]) _at(x, y, '0'),
  _at(747, y, 'T0001'),
  _at(413, y - 13, '0'),
];

List<Drawn> _sums(double y) => [
  _at(413, y + 13, '-1000'),
  _at(66, y, '總合計'),
  _at(248, y, '1,000'),
  for (final x in const [306.0, 344.0, 498.0, 561.0, 631.0, 696.0])
    _at(x, y, '0'),
  _at(413, y - 13, '0'),
  _at(100, y - 37, '買進總計：'),
  _at(185, y - 37, '1,000'),
  _at(252, y - 37, '賣出總計：'),
  _at(349, y - 37, '0'),
  _at(425, y - 37, '本期買+賣合計：'),
  _at(569, y - 37, '1,000'),
  _at(645, y - 37, '當沖損益：'),
  _at(760, y - 37, '0'),
  _at(106, y - 62, '預收款：'),
  _at(195, y - 62, '0'),
  _at(429, y - 62, '應收付金額：'),
  _at(569, y - 62, '-1,000'),
  _at(715, y - 110, '*表示交易稅為千分之一'),
];

/// [words] with their middle at [middle], as the cells are drawn.
Drawn _at(double middle, double y, String words) {
  final width = [for (final unit in words.codeUnits) unit < 0x80 ? 4.5 : 8.5]
      .fold(0.0, (sum, each) => sum + each);
  return (middle - width / 2, y, words, width);
}
