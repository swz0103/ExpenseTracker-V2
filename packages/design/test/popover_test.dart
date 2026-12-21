import 'package:design/popover.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// A card floating over the page blurred: it stands the distance asked
/// off the screen's foot, gives what is picked on it, and a tap off it
/// closes it with none.
void main() {
  Future<Future<int?>> open(WidgetTester tester, {double above = 200}) async {
    tester.view.physicalSize = const Size(360, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    late Future<int?> result;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () => result = showPopover<int>(
                context,
                above: above,
                build: (done) => TextButton(
                  onPressed: () => done(7),
                  child: const Text('seven'),
                ),
              ),
              child: const Text('go'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('go'));
    await tester.pumpAndSettle();
    return result;
  }

  testWidgets('it stands above the distance asked, and gives the pick', (
    tester,
  ) async {
    final result = await open(tester);
    final card = tester.getRect(
      find
          .ancestor(of: find.text('seven'), matching: find.byType(Material))
          .first,
    );
    expect(card.bottom, lessThanOrEqualTo(800 - 200));
    expect(card.bottom, greaterThan(800 - 200 - 48));
    await tester.tap(find.text('seven'));
    await tester.pumpAndSettle();
    expect(await result, 7);
    expect(find.text('seven'), findsNothing);
  });

  testWidgets('a tap off the card closes it with none', (tester) async {
    final result = await open(tester);
    await tester.tapAt(const Offset(20, 20));
    await tester.pumpAndSettle();
    expect(await result, isNull);
    expect(find.text('seven'), findsNothing);
  });

  testWidgets('measured off the screen, as on a sheet still coming in, it '
      'stands at the foot', (tester) async {
    await open(tester, above: -400);
    expect(tester.takeException(), isNull);
    final card = tester.getRect(
      find
          .ancestor(of: find.text('seven'), matching: find.byType(Material))
          .first,
    );
    expect(card.bottom, lessThanOrEqualTo(800));
  });
}
