import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_investments/src/calc/statement_files.dart';

import '../support/past_scope.dart';
import '../support/statement_pdf.dart';
import '../support/statements.dart';

/// Importing a broker's statements into 過往投資, read by the module's own
/// reader, from made-up trades.
void main() {
  testWidgets('a CSV with codes alone takes the names of the list', (
    tester,
  ) async {
    await start(
      tester,
      statementBook(
        files: [utf8.encode('日期,代號,買賣,股數,單價\n2025/4/1,2330,買,100,900\n')],
      ),
    );
    expect(find.textContaining('台積電 2330'), findsOneWidget);
  });

  testWidgets('what is no statement, and one with no trades, is told', (
    tester,
  ) async {
    final of = await start(
      tester,
      statementBook(files: [utf8.encode('不是對帳單')]),
    );
    expect(find.text('「對帳單1」裡找不到看得懂的交易表格'), findsOneWidget);
    final empty = statementPdf([[]], password: null);
    of.past.reads = (_) =>
        readStatements([(name: '', bytes: empty)], inflate: zlib.decode);
    await tapOn(tester, statementsButton);
    expect(find.text('對帳單裡沒有交易'), findsOneWidget);
  });

  testWidgets('none chosen, or a refused change, keeps nothing', (
    tester,
  ) async {
    await start(tester, statementBook(files: null));
    expect(find.text(statementsButton), findsOneWidget);
    final of = await start(
      tester,
      statementBook(
        files: [
          statementPdf([
            [sold],
          ], password: null),
        ],
      )..past.refusal = '持股不夠賣',
    );
    await tapOn(tester, '加入 1 筆');
    expect(find.text('持股不夠賣'), findsOneWidget);
    expect(find.text('加入 1 筆'), findsOneWidget);
    expect(of.entries, isEmpty);
    await tapOn(tester, '取消');
    expect(find.text('過往投資'), findsOneWidget);
  });

  group('what goes wrong is told and kept in the error log', () {
    testWidgets('choosing the files', (tester) async {
      final of = statementBook(files: null)
        ..past.choosingFails = const FileSystemException('gone');
      await start(tester, of);
      expect(find.text('檔案打不開，換一個試試'), findsOneWidget);
      expect(of.recorded, ['讀取對帳單']);
    });

    testWidgets('reading them', (tester) async {
      final of = statementBook(files: [Uint8List(0)])
        ..past.reads = (_) => throw StateError('broken');
      await start(tester, of);
      expect(find.text('檔案打不開，換一個試試'), findsOneWidget);
      expect(of.recorded, ['讀取對帳單']);
    });

    testWidgets('the names, which are then chosen by hand', (tester) async {
      final of = statementBook(
        files: [
          statementPdf([
            [bought],
          ], password: null),
        ],
      )..past.namesFail = const SocketException('offline');
      await start(tester, of);
      expect(find.text('點這裡選是哪一檔'), findsOneWidget);
      expect(of.recorded, ['讀取股票名稱']);
    });
  });
}
