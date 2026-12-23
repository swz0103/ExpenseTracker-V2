import 'package:design/display/shown.dart';
import 'package:expense_tracker/src/features/tags/model/tag_summary.dart';
import 'package:expense_tracker/src/features/tags/ui/tag_tiles.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  TagSummary tag(String name, {int spent = 0, int income = 0}) => TagSummary(
    tag: name,
    from: DateTime.utc(2026, 8, 1),
    to: DateTime.utc(2026, 9, 3),
    spent: spent,
    income: income,
    byCategory: const [],
    entries: const [],
  );

  Future<List<String>> pump(
    WidgetTester tester,
    List<TagSummary> tags, {
    bool hidden = false,
  }) async {
    final opened = <String>[];
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: SizedBox(
            width: 320,
            child: TagTiles(
              tags,
              shown: Shown(hidden),
              year: 2026,
              onOpen: opened.add,
            ),
          ),
        ),
      ),
    );
    return opened;
  }

  testWidgets('a square says its tag, amount, months and entries in one '
      'sentence, and opens it', (tester) async {
    final semantics = tester.ensureSemantics();
    final opened = await pump(tester, [tag('旅行', spent: 3300)]);
    expect(find.text('3,300'), findsOneWidget);
    // Its months are on its page, and read out here.
    expect(find.text('0 筆'), findsOneWidget);
    final square = find.bySemanticsLabel('#旅行，支出 3,300 元，8–9 月，0 筆');
    expect(square, findsOneWidget);
    await tester.tap(square);
    expect(opened, ['旅行']);
    semantics.dispose();
  });

  testWidgets('a tag that only earned shows what it brought in; one with '
      'more back than spent says so', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester, [tag('接案', income: 5000), tag('退貨', spent: -300)]);
    expect(find.text('+5,000'), findsOneWidget);
    expect(find.text('−300'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^#接案，收入 5,000 元')), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('^#退貨，退款 300 元')), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('hidden amounts are dots, said as hidden', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester, [tag('旅行', spent: 3300)], hidden: true);
    expect(find.text('••••'), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('支出 金額已隱藏')), findsOneWidget);
    semantics.dispose();
  });

  testWidgets('two to a row, one where a figure would not fit half', (
    tester,
  ) async {
    double left(String name) => tester.getTopLeft(find.text(name)).dx;
    await pump(tester, [tag('甲', spent: 100), tag('乙', spent: 200)]);
    expect(left('#乙'), greaterThan(left('#甲')));
    await pump(tester, [tag('甲', spent: 1234567890), tag('乙', spent: 200)]);
    expect(left('#乙'), left('#甲'));
  });
}
