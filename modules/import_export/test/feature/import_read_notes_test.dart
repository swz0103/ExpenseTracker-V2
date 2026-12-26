import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_import_export/src/calc/import.dart';
import 'package:ledger_import_export/src/feature/import_read_notes.dart';
import 'package:ledger_import_export/src/model/words.dart';

void main() {
  testWidgets('the panel of the lines left out says those beyond the ones '
      'it lists, and the chips name what is added', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => Column(
              children: [
                TextButton(
                  onPressed: () => showSkippedLines(
                    context,
                    const Import([], 3, problems: ['第 2 行：看不懂']),
                    Colors.blue,
                  ),
                  child: const Text('open'),
                ),
                const AddedNames(['新的帳戶'], tint: Colors.amber),
              ],
            ),
          ),
        ),
      ),
    );
    expect(find.text('＋ 新的帳戶'), findsOneWidget);
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text(importSkippedTitle(3)), findsOneWidget);
    expect(find.text('第 2 行：看不懂'), findsOneWidget);
    expect(find.text(importSkippedOtherWords), findsOneWidget);
    await tester.tap(find.text('知道了'));
    await tester.pumpAndSettle();
    expect(find.text(importSkippedTitle(3)), findsNothing);
  });

  testWidgets('會新增 opens the names it adds, all of them', (tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  showAddedNames(context, ['新的帳戶', '寵物'], Colors.blue),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('會新增 2 個'), findsOneWidget);
    expect(find.text('＋ 新的帳戶'), findsOneWidget);
    expect(find.text('＋ 寵物'), findsOneWidget);
    await tester.tap(find.text('知道了'));
    await tester.pumpAndSettle();
    expect(find.text('＋ 寵物'), findsNothing);
  });
}
