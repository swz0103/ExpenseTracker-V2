import 'dart:io';
import 'dart:typed_data';

import 'package:domain/testing.dart';

/// The headings of a broker's statement, each with where its column
/// starts and ends.
const _columns = [
  ('交易日期', 30.0, 62.0),
  ('CD', 75.0, 85.0),
  ('股票名稱', 100.0, 132.0),
  ('股數', 215.0, 231.0),
  ('單價', 265.0, 281.0),
  ('手續費', 310.0, 334.0),
  ('交易稅', 350.0, 374.0),
  ('證所稅', 390.0, 414.0),
  ('融券手續費', 425.0, 465.0),
  ('利息', 480.0, 496.0),
  ('預收/留置款', 505.0, 550.0),
  ('價金', 585.0, 601.0),
  ('淨收付金額', 625.0, 665.0),
];

/// The cells written from the left; the others end where their column
/// does.
const _fromLeft = {0, 1, 2};

/// A statement of made-up trades as a PDF, a page for each of [pages]:
/// each row the cells of its columns, empty ones left out. The headings
/// are on the first page alone.
Uint8List statementPdf(
  List<List<List<String>>> pages, {
  String? password = 'A123456789',
}) => writtenPdf(
  [
    for (final (i, rows) in pages.indexed)
      [
        (30, 560, '測試證券客戶買賣對帳單', 110),
        if (i == 0)
          for (final (name, left, right) in _columns)
            (left, 520, name, right - left),
        for (final (r, cells) in rows.indexed)
          for (final (c, cell) in cells.indexed)
            if (cell.isNotEmpty) _cell(c, cell, 500 - 14.0 * r),
        (30, 40, '第 ${i + 1} 頁', 30),
      ],
  ],
  pack: zlib.encode,
  password: password,
);

Drawn _cell(int column, String cell, double y) {
  final (_, left, right) = _columns[column];
  final width = [for (final unit in cell.codeUnits) unit < 0x80 ? 4.5 : 8.0]
      .fold(0.0, (sum, each) => sum + each);
  return (
    _fromLeft.contains(column) ? left : right - width + 2,
    y,
    cell,
    width,
  );
}

/// The cells of a buy or a sale as the statement writes them.
List<String> statementRow(
  String day,
  String kind,
  String name,
  String shares,
  String price, {
  String fee = '1',
  String tax = '',
  required String amount,
  required String paid,
}) => [
  day, kind, name, shares, price, fee, tax, '', '', '', '', amount, paid, //
];
