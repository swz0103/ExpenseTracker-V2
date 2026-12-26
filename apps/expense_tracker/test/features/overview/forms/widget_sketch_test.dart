import 'package:design/widget_colors.dart';
import 'package:expense_tracker/src/core/messages/widget_messages.dart';
import 'package:expense_tracker/src/features/overview/forms/widget_sketch.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The small drawing of each home-screen widget, beside its name.
void main() {
  Future<int> drawn(
    WidgetTester tester,
    HomeWidgetKind kind,
    Color color,
  ) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Center(child: WidgetSketch(kind)),
      ),
    );
    return tester
        .widgetList<Container>(find.byType(Container))
        .where((c) => (c.decoration as BoxDecoration?)?.color == color)
        .length;
  }

  testWidgets('has its two buttons where the widget has them', (tester) async {
    for (final kind in HomeWidgetKind.values) {
      final buttons = await drawn(tester, kind, WidgetColors.expenseButton);
      final none = kind == HomeWidgetKind.today || kind == HomeWidgetKind.usual;
      expect(buttons, none ? 0 : 1, reason: kind.name);
    }
  });

  testWidgets('has as many entries as the widget lists', (tester) async {
    const entries = {HomeWidgetKind.usual: 4, HomeWidgetKind.combined: 3};
    for (final MapEntry(key: kind, value: count) in entries.entries) {
      expect(await drawn(tester, kind, WidgetColors.bar), count);
    }
  });
}
