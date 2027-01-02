import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:domain/testing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_investments/src/calc/statement.dart';
import 'package:ledger_investments/src/calc/statement_files.dart';
import 'package:ledger_investments/src/model/past_trades.dart';

import '../support/daily_statement_pdf.dart';
import '../support/statement_pdf.dart';

void main() {
  final pdf = statementPdf([
    [
      statementRow(
        '114/03/10',
        '集買',
        '示範高股息',
        '1,000',
        '41.35', //
        fee: '20',
        amount: '41,350',
        paid: '41,370(收)',
      ),
    ],
  ]);
  final csv = utf8.encode('日期,代號,買賣,股數,單價\n2025/4/1,2330,買,1000,900\n');

  StatementRead readAs(List<(String, Uint8List)> files, [String? password]) =>
      readStatements(
        [for (final (name, bytes) in files) (name: name, bytes: bytes)],
        inflate: zlib.decode,
        password: password,
      );

  Statement read(List<(String, Uint8List)> files, [String? password]) =>
      (readAs(files, password) as StatementFound).statement;

  test('locked files open with the one password, others beside them', () {
    final found = read([('三月.pdf', pdf), ('四月.csv', csv)], 'A123456789');
    expect(found.trades.map((t) => t.day.month), [3, 4]);
  });

  test('a locked one with no password, or another, says so', () {
    for (final wrong in [null, 'B123456789']) {
      expect(
        readAs([('四月.csv', csv), ('三月.pdf', pdf)], wrong),
        isA<StatementLocked>(),
      );
    }
  });

  test('a file that is no statement is named, and why it is none', () {
    for (final (bytes, why) in [
      (utf8.encode('你好\n'), UnreadableWhy.noTrades),
      (Uint8List.fromList([0, 1, 2, 0xff, 0xfe]), UnreadableWhy.file),
      (utf8.encode('%PDF-1.4 and no more'), UnreadableWhy.file),
      (
        writtenPdf(
          const [
            [(40, 700, '測試', 17)],
          ],
          pack: zlib.encode,
          password: null,
        ),
        UnreadableWhy.noTrades,
      ),
      // A scan: a page that draws no letters.
      (
        writtenPdf(
          const [
            [(40, 700, '測試', 17)],
          ],
          pack: zlib.encode,
          password: null,
          drawnBy: (_) => 'q 1 0 0 1 0 0 cm Q',
        ),
        UnreadableWhy.noWords,
      ),
    ]) {
      expect(
        readAs([('相片', bytes)]),
        isA<StatementUnreadable>()
            .having((e) => e.name, 'name', '相片')
            .having((e) => e.why, 'why', why),
      );
    }
  });

  test("a locked statement of one day's trades opens and reads", () {
    final daily = dailyStatementPdf(const [
      [
        (
          name: '示範永續高股息',
          kind: '集買',
          shares: '1,012',
          price: '20.55',
          amount: '20,796',
          fee: '8',
          tax: '0',
          paid: '-20,804',
        ),
      ],
    ]);
    expect(readAs([('日.pdf', daily)]), isA<StatementLocked>());
    final [trade] = read([('日.pdf', daily)], 'A123456789').trades;
    expect(
      (trade.day, trade.name, trade.shares, trade.agrees),
      (DateTime.utc(2025, 3, 12), '示範永續高股息', 1012, true),
    );
  });

  test('a month with no trades is a statement all the same', () {
    final found = read([
      ('五月.pdf', statementPdf(const [[]])),
      ('四月.csv', csv),
    ], 'A123456789');
    expect(found.trades, hasLength(1));
    expect(
      read([
        ('五月.pdf', statementPdf(const [[]])),
      ], 'A123456789').trades,
      isEmpty,
    );
  });
}
