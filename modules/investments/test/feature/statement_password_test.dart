import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_investments/src/calc/statement_files.dart';

import '../support/past_scope.dart';
import '../support/statement_pdf.dart';
import '../support/statements.dart';

/// The password of a broker's statement: asked for, never kept.
void main() {
  testWidgets(
    'a locked one asks for its statementPassword, says a wrong one, and '
    'opens with the right one',
    (tester) async {
      final of = await start(
        tester,
        statementBook(
          files: [
            statementPdf([
              [bought],
            ]),
            statementPdf([
              [sold],
            ]),
          ],
        ),
      );
      expect(find.text('對帳單有密碼'), findsOneWidget);
      expect(find.text('只用這一次，不會存下來'), findsOneWidget);
      expect(find.textContaining('2 個檔案用同一組密碼打開'), findsOneWidget);
      expect(
        tester.widget<FilledButton>(find.byType(FilledButton).last).onPressed,
        isNull,
      );
      await tester.enterText(find.byType(TextField), 'B123456789');
      await tester.pumpAndSettle();
      await tapOn(tester, '打開');
      expect(find.text('密碼不對，再試一次'), findsOneWidget);
      await tester.enterText(find.byType(TextField), statementPassword);
      await tester.pumpAndSettle();
      await tapOn(tester, '打開');
      expect(find.text('加入 2 筆'), findsOneWidget);
      expect(of.past.tried, [null, 'B123456789', statementPassword]);
    },
  );

  testWidgets('the password sheet closed leaves all as it was', (tester) async {
    final of = await start(
      tester,
      statementBook(
        files: [
          statementPdf([
            [bought],
          ]),
        ],
      ),
    );
    await tester.tapAt(const Offset(200, 20));
    await tester.pumpAndSettle();
    expect(find.text('對帳單有密碼'), findsNothing);
    expect(find.text(statementsButton), findsOneWidget);
    expect(of.entries, isEmpty);
  });

  testWidgets('a locked file that is no statement is told once it opens', (
    tester,
  ) async {
    final of = statementBook(
      files: [
        statementPdf([
          [bought],
        ]),
      ],
    );
    final first = of.past.reads!;
    of.past.reads = (given) => given == null
        ? first(null)
        : readStatements([
            (name: '信用卡帳單', bytes: utf8.encode('不是對帳單')),
          ], inflate: zlib.decode);
    await start(tester, of);
    await tester.enterText(find.byType(TextField), statementPassword);
    await tester.testTextInput.receiveAction(TextInputAction.done);
    await tester.pumpAndSettle();
    expect(find.text('「信用卡帳單」裡找不到看得懂的交易表格'), findsOneWidget);
    expect(find.text('對帳單有密碼'), findsNothing);
  });

  testWidgets('a reading that fails is told and kept in the error log', (
    tester,
  ) async {
    final of = statementBook(
      files: [
        statementPdf([
          [bought],
        ]),
      ],
    );
    final first = of.past.reads!;
    of.past.reads = (given) =>
        given == null ? first(null) : throw StateError('broken');
    await start(tester, of);
    await tester.enterText(find.byType(TextField), statementPassword);
    await tester.pumpAndSettle();
    await tapOn(tester, '打開');
    expect(find.text('看不懂這個檔案'), findsOneWidget);
    expect(of.recorded, ['讀取對帳單']);
  });
}
