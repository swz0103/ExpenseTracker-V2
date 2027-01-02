import 'dart:io';

import 'package:domain/testing.dart';

/// A trade as a day's statement writes it, from its name to what was paid.
typedef StatementRow = List<String>;

/// What a made-up statement says besides its trades, which is to be kept
/// nowhere: whose it is, their account, the branch and a trade's number.
const notKept = ['示範客戶', '900T-0001234', '示範分公司', 'T00098'];

/// A buy of 1,000 at 50.05 with its fee, and a sale with its tax too.
const boughtRow = [
  '範例電子', '集買', '1,000', '50.05', '50,050', '20', '0', '-50,070', //
];
const soldRow = [
  '測試金控', '集賣', '300', '51.00', '15,300', '20', '45', '15,235', //
];

/// The statement of one [day]'s trades 國泰綜合證券 sends, made up: [rows],
/// under the day and the one they are settled on, [settles]; with no
/// headings of trades when [headed] is off. It opens with [password]. How
/// one is laid out to the last line, and read, is the investments module's
/// to test.
List<int> statementPdf(
  List<StatementRow> rows, {
  String day = '2026/12/18',
  String settles = '2026/12/22',
  bool headed = true,
  String? password = 'C123456789',
}) => writtenPdf(
  [
    [
      for (final (i, words) in notKept.take(3).indexed)
        _at(100.0 + 200 * i, 760, words),
      _at(83, 700, '成交日期'),
      _at(240, 700, '交割日期'),
      _at(83, 680, day),
      _at(240, 680, settles),
      if (headed)
        for (final (i, name) in const [
          '商品名稱', '類別', '成交股數', '單價', '成交金額', '手續費', //
          '交易稅', '客戶應收付額', '委託書號',
        ].indexed)
          _at(_columns[i], 600, name),
      for (final (r, row) in rows.indexed)
        for (final (i, cell) in [...row, notKept.last].indexed)
          _at(_columns[i], 580 - 20.0 * r, cell),
    ],
  ],
  pack: zlib.encode,
  password: password,
);

const _columns = [
  53.0, 114.0, 162.0, 212.0, 268.0, 326.0, 374.0, 443.0, 530.0, //
];

/// [words] with their middle at [middle], as the cells are drawn.
Drawn _at(double middle, double y, String words) {
  final width = [for (final unit in words.codeUnits) unit < 0x80 ? 4.5 : 8.5]
      .fold(0.0, (sum, each) => sum + each);
  return (middle - width / 2, y, words, width);
}
