import 'package:design/components/cards.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The cards of a grid by where they stand: how many share the first row.
void main() {
  Future<int> across(WidgetTester tester, String figure) async {
    const style = TextStyle(fontSize: 10);
    await tester.pumpWidget(
      MaterialApp(
        home: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: 316,
            child: CardGrid(
              columns: 3,
              gap: 8,
              fit: FigureFit([figure], style, across: 0),
              [
                for (var i = 0; i < 4; i++)
                  SizedBox(key: ValueKey(i), height: 20),
              ],
            ),
          ),
        ),
      ),
    );
    final top = tester.getTopLeft(find.byKey(const ValueKey(0))).dy;
    return [
      for (var i = 0; i < 4; i++)
        if (tester.getTopLeft(find.byKey(ValueKey(i))).dy == top) i,
    ].length;
  }

  testWidgets('a grid takes as many fewer to a row as its figures need', (
    tester,
  ) async {
    // The test font is as wide as it is tall: 10 a letter. A card is 100
    // wide three to a row, 154 two to a row, and a figure may be shrunk by
    // a tenth.
    expect(await across(tester, '1' * 10), 3);
    expect(await across(tester, '1' * 15), 2);
    expect(await across(tester, '1' * 25), 1);
  });
}
