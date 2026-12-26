import 'package:design/glyphs.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_import_export/src/feature/import_steps.dart';

void main() {
  testWidgets('the steps done are ticked, the rest numbered; read out as one '
      'line', (tester) async {
    final semantics = tester.ensureSemantics();
    Future<void> at(int step) => tester.pumpWidget(
      MaterialApp(
        home: Scaffold(body: Center(child: ImportSteps(step))),
      ),
    );
    await at(1);
    expect(find.byType(GlyphIcon), findsNothing);
    for (final words in ['1', '2', '3', '選檔案', '核對', '匯入']) {
      expect(find.text(words), findsOneWidget);
    }
    expect(find.bySemanticsLabel('第 1 步，共 3 步：選檔案'), findsOneWidget);

    await at(2);
    expect(find.byType(GlyphIcon), findsOneWidget);
    expect(find.text('1'), findsNothing);
    expect(find.text('2'), findsOneWidget);
    expect(find.bySemanticsLabel('第 2 步，共 3 步：核對'), findsOneWidget);
    semantics.dispose();
  });
}
