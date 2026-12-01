import 'package:design/components.dart';
import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// EmptyState's one-line form and LoadingState (review 55 #9).
void main() {
  Future<void> show(WidgetTester tester, Widget child) => tester.pumpWidget(
    MaterialApp(
      theme: appTheme(),
      home: Scaffold(body: child),
    ),
  );

  testWidgets('EmptyState.inline is one muted line, no glyph, no button', (
    tester,
  ) async {
    await show(tester, const EmptyState.inline('還沒有新的刷卡'));
    expect(find.text('還沒有新的刷卡'), findsOneWidget);
    expect(find.byType(GlyphIcon), findsNothing);
    expect(find.byType(FilledButton), findsNothing);
  });

  testWidgets('the full EmptyState keeps its glyph and button', (tester) async {
    await show(
      tester,
      EmptyState(
        glyph: Glyph.list,
        color: AppColors.accent,
        message: '沒有紀錄',
        action: '新增',
        onAction: () {},
      ),
    );
    expect(find.byType(GlyphIcon), findsOneWidget);
    expect(find.byType(FilledButton), findsOneWidget);
  });

  testWidgets('LoadingState is the accent spinner, read out', (tester) async {
    final semantics = tester.ensureSemantics();
    await show(tester, const LoadingState());
    expect(find.bySemanticsLabel('載入中'), findsOneWidget);
    final ring = tester.widget<CircularProgressIndicator>(
      find.byType(CircularProgressIndicator),
    );
    expect(ring.color, AppColors.accent);
    semantics.dispose();
  });
}
