import 'dart:io';
import 'dart:typed_data';

import 'package:domain/pdf.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/captures/model/statement_trades.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_captures/ledger_captures.dart' show TradesTold;

import '../../../support/statement_pdf.dart';

void main() {
  TradesTold? readOf(List<StatementRow> rows, {bool headed = true}) =>
      readTradesOn(
        PdfFile(
          Uint8List.fromList(statementPdf(rows, headed: headed)),
          inflate: zlib.decode,
          password: 'C123456789',
        ),
      );

  /// All a trade says, in the order of its parts.
  List<Object?> said(CaptureTrade t) => [
    t.sell, t.name, t.code, t.shares, t.price, t.amount, t.fee, t.tax, //
    t.dayTrade, t.agrees, t.settles,
  ];

  test('a buy and a sale, each at the price written, with the fee and the tax '
      'of its own and the day it is settled on', () {
    final (:trades, :unread) = readOf([boughtRow, soldRow])!;
    final settles = DateTime.utc(2026, 12, 22);
    expect(
      [for (final t in trades) t.day],
      [DateTime.utc(2026, 12, 18), DateTime.utc(2026, 12, 18)],
    );
    expect(
      [for (final t in trades) said(t.trade)],
      [
        [false, '範例電子', null, 1000, 50.05, 50050, 20, 0, false, true, settles],
        [true, '測試金控', null, 300, 51.0, 15300, 20, 45, false, true, settles],
      ],
    );
    expect(unread, 0);
  });

  test('a sale closing a position of the same day, and one whose sum does '
      'not agree, say so', () {
    final (:trades, unread: _) = readOf([
      ['範例電子', '沖賣', '1,000', '50.05', '50,050', '20', '75', '49,955'],
      ['範例電子', '集買', '1,000', '50.05', '50,050', '20', '0', '-90,000'],
    ])!;
    expect(
      [for (final t in trades) (t.trade.dayTrade, t.trade.agrees)],
      [(true, true), (false, false)],
    );
  });

  test('one on credit is counted with those not read: its sum is not what '
      'was paid', () {
    final (:trades, :unread) = readOf([
      boughtRow,
      ['測試金控', '資買', '1,000', '20.00', '20,000', '20', '0', '-8,020'],
      ['測試金控', '集買', '看不懂', '20.00', '20,000', '20', '0', '-20,020'],
    ])!;
    expect([for (final t in trades) t.trade.name], ['範例電子']);
    expect(unread, 2);
  });

  test('a day with none is told apart from a file that heads none', () {
    expect(readOf([])?.trades, isEmpty);
    expect(readOf([])?.unread, 0);
    expect(readOf([], headed: false), isNull);
  });
}
