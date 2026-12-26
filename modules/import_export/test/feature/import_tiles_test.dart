import 'package:design/glyphs.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_import_export/src/calc/import_file.dart'
    show UntypedReading;
import 'package:ledger_import_export/src/feature/import_tiles.dart';

void main() {
  Future<void> show(WidgetTester tester, Widget child) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(body: SingleChildScrollView(child: child)),
    ),
  );

  testWidgets('tiles go two to a row, the first of an odd number across', (
    tester,
  ) async {
    Widget tile(int i) =>
        ImportTile(glyph: Glyph.records, label: '格$i', value: '$i 筆');
    double left(int i) => tester.getTopLeft(find.text('格$i')).dx;
    double top(int i) => tester.getTopLeft(find.text('格$i')).dy;

    await show(tester, ImportTiles([for (var i = 0; i < 4; i++) tile(i)]));
    expect(top(0), top(1));
    expect(top(2), top(3));
    expect(top(2), greaterThan(top(0)));
    expect(left(0), left(2));

    await show(tester, ImportTiles([for (var i = 0; i < 3; i++) tile(i)]));
    expect(top(1), greaterThan(top(0)));
    expect(top(1), top(2));
    expect(left(0), left(1));
  });

  testWidgets('a tile says its answer and the line under it, or other words '
      'when given', (tester) async {
    final semantics = tester.ensureSemantics();
    var taps = 0;
    await show(
      tester,
      Column(
        children: [
          const ImportTile(
            glyph: Glyph.records,
            label: '讀到',
            value: '3 筆',
            detail: '支 300',
          ),
          ImportTile(
            glyph: Glyph.swap,
            label: '正數是',
            value: '支出',
            detail: '點一下換',
            spoken: '改成收入',
            onTap: () => taps++,
          ),
        ],
      ),
    );
    expect(find.bySemanticsLabel('讀到，3 筆，支 300'), findsOneWidget);
    expect(find.bySemanticsLabel('正數是，改成收入'), findsOneWidget);
    await tester.tap(find.text('支出'));
    expect(taps, 1);
    semantics.dispose();
  });

  testWidgets('the question of a file with no 類型 has two answers, each '
      'with what it does to an amount', (tester) async {
    final answers = <UntypedReading>[];
    await show(tester, UntypedQuestion(onAnswer: answers.add));
    expect(find.text('檔案裡的正數是'), findsOneWidget);
    expect(find.text('120 → −120'), findsOneWidget);
    expect(find.text('120 → +120'), findsOneWidget);
    await tester.tap(find.text('支出'));
    await tester.tap(find.text('收入'));
    expect(answers, [UntypedReading.spending, UntypedReading.income]);
  });
}
