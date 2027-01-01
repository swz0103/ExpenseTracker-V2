import 'package:design/places/scene_view.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_rates/src/feature/place_card.dart';
import 'package:ledger_rates/src/feature/rate_move.dart';

import '../support/screen.dart';

void main() {
  Future<List<String>> show(
    WidgetTester tester, {
    double? worth = 0.2042,
    double? move = -0.008,
    bool chosen = false,
    double scale = 1,
    bool under = false,
  }) async {
    final did = <String>[];
    await onCard(
      tester,
      Align(
        alignment: Alignment.topLeft,
        child: SizedBox(
          // Two to a row with large text, three without.
          width: scale > 1 ? 156 : 110,
          child: PlaceCard(
            code: 'JPY',
            worth: worth,
            move: move,
            chosen: chosen,
            onTap: () => did.add('tap'),
            under: under,
          ),
        ),
      ),
      scale: scale,
    );
    return did;
  }

  testWidgets('its currency over its rate, and at the right how far '
      'it moved', (tester) async {
    final did = await show(tester);
    final card = tester.getRect(find.byType(PlaceCard));
    final figure = tester.getRect(find.text('0.2042'));
    final move = tester.getRect(find.byType(RateMove));
    expect(card.height, closeTo(86, 0.5));
    expect(tester.getRect(find.text('日圓')).bottom, lessThan(figure.center.dy));
    expect(move.right, closeTo(card.right - 8, 0.5));
    expect(move.left, greaterThan(figure.right));
    expect(move.center.dy, closeTo(figure.center.dy, 2));
    await tester.tap(find.text('日圓'));
    expect(did, ['tap']);
  });

  testWidgets('it is read out as one, and as the chosen one', (tester) async {
    await show(tester, chosen: true);
    expect(
      tester.getSemantics(find.bySemanticsLabel('1 日圓 = 0.2042，比上週跌 0.8%')),
      isSemantics(
        isButton: true,
        isSelected: true,
        hasTapAction: true,
        onTapHint: '走勢',
      ),
    );
    expect(tester.widget<SceneView>(find.byType(SceneView)).chosen, isTrue);
  });

  testWidgets('with no rate it has a dash, and no move', (tester) async {
    await show(tester, worth: null, move: null);
    expect(find.text('—'), findsOneWidget);
    expect(find.byType(RateMove), findsNothing);
  });

  testWidgets('a small currency says how many its rate is of', (tester) async {
    await show(tester, worth: 0.00127, move: null);
    expect(find.text('1,000 日圓'), findsOneWidget);
    expect(find.text('1.270'), findsOneWidget);
  });

  testWidgets('a long rate stands level with a short one', (tester) async {
    await show(tester);
    final short = tester.getCenter(find.text('0.2042')).dy;
    await show(tester, worth: 98765.43);
    expect(tester.getCenter(find.text('98765.43')).dy, closeTo(short, 0.5));
  });

  testWidgets('a move under the figure leaves that its size', (tester) async {
    await show(tester, scale: 2, under: true);
    final figure = tester.getRect(find.text('0.2042'));
    expect(
      tester.getRect(find.byType(RateMove)).top,
      greaterThanOrEqualTo(figure.bottom - 1),
    );
    expect(figure.width, greaterThan(70));
    expect(tester.takeException(), isNull);
  });

  testWidgets('the moves go under when one beside its figure would shrink it '
      'too far, and with large text', (tester) async {
    late BuildContext at;
    Future<void> with_(double scale) => onCard(
      tester,
      Builder(
        builder: (context) {
          at = context;
          return const SizedBox();
        },
      ),
      scale: scale,
    );
    const short = [(4.968, -0.008), (31.2, 0.002), (null, null)];
    const long = [...short, (0.2042, -0.002)];
    await with_(1);
    // The test's letters are as wide as they are high.
    expect(PlaceCard.movesUnder(at, 145, short), isFalse);
    expect(PlaceCard.movesUnder(at, 145, long), isTrue);
    expect(PlaceCard.movesUnder(at, 160, long), isFalse);
    // With no moves at all there is nothing to make room for.
    expect(PlaceCard.movesUnder(at, 110, [(0.2042, null)]), isFalse);
    await with_(1.3);
    expect(PlaceCard.movesUnder(at, 160, long), isTrue);
    await with_(2);
    expect(PlaceCard.movesUnder(at, 400, short), isTrue);
  });

  testWidgets('the last card asks for more places, and is a button', (
    tester,
  ) async {
    final did = <String>[];
    await onCard(tester, AddPlaceCard(onTap: () => did.add('add')));
    await tester.tap(find.text('新增'));
    expect(did, ['add']);
    expect(
      tester.getSemantics(find.text('新增')),
      isSemantics(isButton: true, hasTapAction: true, label: '新增'),
    );
  });
}
