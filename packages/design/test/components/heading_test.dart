import 'package:design/components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('a sub-page is named by its title alone, or with what it is '
      'in small words under it', (tester) async {
    final semantics = tester.ensureSemantics();
    for (final sub in [null, '2330 · 個股']) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: CenterHeader('台積電', sub: sub, onBack: () {}),
          ),
        ),
      );
      final title = tester.getRect(find.text('台積電'));
      // In the middle of the page either way; the title alone is a heading.
      expect(title.center.dx, closeTo(400, 0.6));
      expect(
        tester.getSemantics(find.text('台積電')).flagsCollection.isHeader,
        isTrue,
      );
      expect(find.byType(OneLine), findsNWidgets(sub == null ? 1 : 2));
      if (sub == null) continue;
      expect(
        tester.getRect(find.text(sub)).top,
        greaterThanOrEqualTo(title.bottom),
      );
      expect(
        tester.getSemantics(find.text(sub)).flagsCollection.isHeader,
        isFalse,
      );
    }
    semantics.dispose();
  });
}
