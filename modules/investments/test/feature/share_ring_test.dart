import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_investments/src/calc/holding_shares.dart';
import 'package:ledger_investments/src/feature/share_ring.dart';

import '../support/fake_investments.dart';

void main() {
  const two = <HoldingShare>[
    (code: '2330', value: 750, count: 1),
    (code: '0050', value: 250, count: 1),
  ];
  const names = {'2330': '台積電', '0050': '台灣50'};

  testWidgets('the ring draws each part, and a hair line between them only '
      'when there are several', (tester) async {
    Future<void> draw(List<HoldingShare> shares) =>
        onScreen(tester, Center(child: ShareRing(shares: shares, size: 150)));
    await draw(two);
    final ring = find.descendant(
      of: find.byType(ShareRing),
      matching: find.byType(CustomPaint),
    );
    expect(tester.getSize(ring), const Size.square(150));
    expect(
      tester.renderObject(ring),
      paints
        ..arc()
        ..arc()
        ..line(strokeWidth: 1.0)
        ..line(strokeWidth: 1.0),
    );
    await draw(two.take(1).toList());
    expect(tester.renderObject(ring), isNot(paints..line()));
    expect(tester.renderObject(ring), paints..arc());
  });

  testWidgets('the ring is drawn again when dark comes on, and not when '
      'nothing changed', (tester) async {
    CustomPainter painter() => tester
        .widget<CustomPaint>(
          find.descendant(
            of: find.byType(ShareRing),
            matching: find.byType(CustomPaint),
          ),
        )
        .painter!;
    Future<CustomPainter> drawn() async {
      await onScreen(
        tester,
        // New each time, so a rebuild makes a new painter.
        // ignore: prefer_const_constructors
        ShareRing(shares: [...two], size: 150),
      );
      return painter();
    }

    final light = await drawn();
    expect((await drawn()).shouldRepaint(light), isFalse);
    Shade.dark = true;
    addTearDown(() => Shade.dark = false);
    expect((await drawn()).shouldRepaint(light), isTrue);
  });

  testWidgets('the parts of the key come to 100% all told', (tester) async {
    await onScreen(
      tester,
      ShareKey(
        shares: const [
          (code: '2330', value: 1, count: 1),
          (code: '0050', value: 1, count: 1),
          (code: null, value: 1, count: 3),
        ],
        names: names,
        onOthers: () {},
      ),
    );
    expect(find.text('33.4%'), findsOneWidget);
    expect(find.text('33.3%'), findsNWidgets(2));
  });

  testWidgets('the key names each part with its percent, said in one breath', (
    tester,
  ) async {
    final semantics = tester.ensureSemantics();
    await onScreen(
      tester,
      ShareKey(shares: two, names: names, onOthers: () {}),
    );
    expect(find.text('台積電'), findsOneWidget);
    expect(find.text('75.0%'), findsOneWidget);
    expect(
      tester.getSemantics(find.byType(ShareKey)),
      isSemantics(label: '佔比：台積電 75.0%、台灣50 25.0%', isButton: false),
    );
    expect(find.byType(InkWell), findsNothing);
    semantics.dispose();
  });

  testWidgets('with the smaller ones together, a tap on the key shows them '
      'all', (tester) async {
    final semantics = tester.ensureSemantics();
    var shown = 0;
    await onScreen(
      tester,
      ShareKey(
        shares: const [...two, (code: null, value: 1000, count: 8)],
        names: names,
        onOthers: () => shown++,
      ),
    );
    expect(find.text('其他 8 檔'), findsOneWidget);
    expect(find.text('50.0%'), findsOneWidget);
    expect(
      tester.getSize(find.byType(ShareKey)).height,
      greaterThanOrEqualTo(48),
    );
    final node = tester.getSemantics(find.byType(ShareKey));
    expect(node, isSemantics(isButton: true, hasTapAction: true));
    expect(node.hint, '看全部持股');
    await tester.tap(find.byType(ShareKey));
    expect(shown, 1);
    semantics.dispose();
  });
}
