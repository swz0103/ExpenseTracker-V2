import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:design/glyphs.dart';
import 'package:expense_tracker/src/core/widgets/category_icons.dart';
import 'package:expense_tracker/src/core/widgets/icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('every mark draws', (tester) async {
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Wrap(
          children: [
            for (final glyph in Glyph.values) GlyphIcon(glyph, size: 20),
          ],
        ),
      ),
    );
    expect(tester.takeException(), isNull);
  });

  test('account marks are their own, and earlier ones still show', () {
    final categoryMarks = {
      for (final (_, marks) in categoryIconGroups)
        for (final (key, _) in marks) key,
    };
    final keys = [
      for (final (_, marks) in accountIconGroups)
        for (final (key, _) in marks) key,
    ];
    expect(keys.length, 71);
    expect(keys.toSet().length, 71);
    for (final key in keys) {
      expect(categoryMarks, isNot(contains(key)), reason: key);
      expect(iconFor(key).name, key);
    }
    for (final kind in AccountKind.values) {
      for (final key in usualAccountIcons(kind)) {
        expect(keys, contains(key));
      }
    }
    const kept = Account('a', '舊帳戶', AccountKind.wallet, 0, icon: 'chat');
    expect(accountIcon(kept), Glyph.phonePay);
    const unknown = Account('b', '帳戶', AccountKind.bank, 0, icon: 'nothing');
    expect(accountIcon(unknown), Glyph.bank);
  });
}
