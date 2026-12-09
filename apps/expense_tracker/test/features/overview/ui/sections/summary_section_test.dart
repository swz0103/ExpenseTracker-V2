import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../../../support/places.dart';

/// 總覽's balance card to a screen reader (A11Y-02): the eye that hides
/// every amount is a button of its own, named for what it does, the size
/// of the eye; the card around it reads the balance and is no button, so
/// a double tap on the card does not hide the app's amounts.
void main() {
  setUpAll(loadFonts);

  SemanticsNode? nodeWhere(bool Function(SemanticsNode node) test) {
    final found = find.semantics
        .byPredicate((node) => !node.isMergedIntoParent && test(node))
        .evaluate();
    return found.isEmpty ? null : found.first;
  }

  bool presses(SemanticsNode node) =>
      node.getSemanticsData().hasAction(SemanticsAction.tap);

  testWidgets('the eye is a button of its own; the balance card is none', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await show(tester, 360, 1);

    final eye = nodeWhere((n) => n.label == '隱藏金額');
    expect(eye, isNotNull, reason: 'no node a screen reader calls 隱藏金額');
    expect(eye!.flagsCollection.isButton, isTrue);
    expect(presses(eye), isTrue);
    // The eye's own 48 dp, not the card's 350 × 180.
    expect(eye.rect.width, lessThanOrEqualTo(48));
    expect(eye.rect.height, lessThanOrEqualTo(48));

    final card = nodeWhere((n) => n.label.contains('本月結餘'));
    expect(card, isNotNull, reason: 'the balance is not read out');
    expect(card!.label, isNot(contains('隱藏金額')));
    expect(card.flagsCollection.isButton, isFalse);
    expect(presses(card), isFalse);

    // Pressed as a screen reader presses it, it hides the amounts and
    // is then named for showing them.
    tester.semantics.tap(find.semantics.byPredicate((n) => n == eye));
    await tester.pumpAndSettle();
    expect(nodeWhere((n) => n.label == '顯示金額'), isNotNull);
    semantics.dispose();
  });
}
