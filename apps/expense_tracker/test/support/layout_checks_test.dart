import 'package:design/components.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'layout_checks.dart';

/// The layout check's rule for words cut short (A11Y-01): any word cut
/// with an ellipsis counts, as 「飲…」 for 飲食日常 did and passed; only
/// secondary words marked [MayShorten] may be cut, and only while a
/// screen reader reads them whole.
void main() {
  Future<List<String>> cutIn(WidgetTester tester, Widget words) async {
    final semantics = tester.ensureSemantics();
    await tester.pumpWidget(
      MaterialApp(
        home: Center(child: SizedBox(width: 40, child: words)),
      ),
    );
    final cut = cutShort(tester);
    semantics.dispose();
    return cut;
  }

  const cut = Text('飲食日常', maxLines: 1, overflow: TextOverflow.ellipsis);

  testWidgets('a name cut with an ellipsis counts', (tester) async {
    expect(await cutIn(tester, cut), ['飲食日常']);
  });

  testWidgets('a name that fits does not', (tester) async {
    expect(await cutIn(tester, const Text('飲', maxLines: 1)), isEmpty);
  });

  testWidgets('words marked as secondary and read whole may be cut', (
    tester,
  ) async {
    expect(await cutIn(tester, const MayShorten(child: cut)), isEmpty);
  });

  testWidgets('words marked as secondary but not read out still count', (
    tester,
  ) async {
    expect(
      await cutIn(
        tester,
        const MayShorten(child: ExcludeSemantics(child: cut)),
      ),
      ['飲食日常'],
    );
  });
}
