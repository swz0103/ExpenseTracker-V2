import 'package:design/display/shown.dart';
import 'package:expense_tracker/src/features/tags/model/tag_summary.dart';
import 'package:expense_tracker/src/features/tags/ui/tag_summary_blocks.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final trip = TagSummary(
    tag: '旅行',
    from: DateTime.utc(2026, 9, 20),
    to: DateTime.utc(2026, 9, 23),
    spent: 4000,
    income: 0,
    byCategory: const [('交通', 3000), ('飲食', 1000)],
    entries: const [],
  );

  Future<void> pump(
    WidgetTester tester, {
    bool hidden = false,
    VoidCallback? onTap,
    Widget? menu,
  }) => tester.pumpWidget(
    MaterialApp(
      home: Scaffold(
        body: TagSummaryCard(
          project: trip,
          shown: Shown(hidden),
          today: DateTime.utc(2026, 10, 4),
          colorOf: (_) => Colors.teal,
          recent: onTap != null,
          menu: menu,
          onTap: onTap,
        ),
      ),
    ),
  );

  testWidgets('the cover is one button, said in one sentence', (tester) async {
    final semantics = tester.ensureSemantics();
    var opened = 0;
    await pump(tester, onTap: () => opened++);
    final cover = find.bySemanticsLabel(
      '最近的標籤 #旅行，9/20 – 9/23 · 4 天，支出 4,000 元，每天約 1,000 元，'
      '0 筆，交通 75%，飲食 25%',
    );
    expect(cover, findsOneWidget);
    await tester.tap(cover);
    expect(opened, 1);
    semantics.dispose();
  });

  testWidgets('the ⋯ menu stands beside the figures: no gap over the total', (
    tester,
  ) async {
    await pump(tester);
    final plain = tester.getTopLeft(find.text('4,000')).dy;
    await pump(tester, menu: const SizedBox(width: 48, height: 48));
    expect(tester.getTopLeft(find.text('4,000')).dy, plain);
  });

  testWidgets('on the tag\'s own page the total is said as spending, and '
      'hidden as dots', (tester) async {
    final semantics = tester.ensureSemantics();
    await pump(tester);
    expect(find.text('4,000'), findsOneWidget);
    expect(find.bySemanticsLabel('支出 4,000 元'), findsOneWidget);
    await pump(tester, hidden: true);
    expect(find.text('••••'), findsOneWidget);
    expect(find.text('每天約 •••• · 0 筆'), findsOneWidget);
    semantics.dispose();
  });
}
