import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:kernel/kernel.dart';
import 'package:ledger_cards/src/feature/card_page.dart';
import 'package:ledger_cards/src/feature/cards_module.dart';
import 'package:ledger_entries/model.dart' show AccountKind;
import 'package:shell/points.dart';

import '../support/fake_cards.dart';

void main() {
  Contributions installed(FakeCards cards) {
    final contributions = Contributions();
    CardsModule.install(
      contributions,
      const ModuleHost(),
      reads: (_) => cards,
      looks: looks(cards.asked),
    );
    return contributions;
  }

  test('the module adds the card page and draws every card with it', () {
    final contributions = installed(FakeCards());
    final page = contributions.of(ShellPoints.pages).single;
    expect((page.key, page.parent), (CardsPages.card, null));
    final account = contributions.of(ShellPoints.accountPages).single;
    expect((account.kind, account.page), (AccountKind.card, CardsPages.card));
    expect(contributions.of(ShellPoints.moreEntries), isEmpty);
    expect(CardsModule.owner.value, 'cards');
  });

  testWidgets('the page is built for the card it is opened on', (tester) async {
    tester.view.physicalSize = const Size(420, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final cards = FakeCards();
    final frame = FakeFrame(cards);
    final page = installed(cards).of(ShellPoints.pages).single;
    await tester.pumpWidget(
      onScreen(
        Builder(
          builder: (context) => page.build(
            context,
            PageContext(book: frame, edits: frame, nav: frame, id: 'card'),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(tester.widget<CardPage>(find.byType(CardPage)).accountId, 'card');
    expect(find.text('日常卡'), findsOneWidget);
  });
}
