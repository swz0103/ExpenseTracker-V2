import 'package:design/page_zoom.dart';
import 'package:design/type.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The whole page grows with the phone's text size, not the words alone.
void main() {
  Future<void> show(WidgetTester tester, Widget child, double text) async {
    tester.view.physicalSize = const Size(360, 720);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MediaQuery(
        data: MediaQueryData(
          size: const Size(360, 720),
          padding: const EdgeInsets.only(top: 24),
          textScaler: TextScaler.linear(text),
        ),
        child: Directionality(
          textDirection: TextDirection.ltr,
          child: PageZoom(
            child: Align(alignment: Alignment.topLeft, child: child),
          ),
        ),
      ),
    );
  }

  test('a page grows as far as its words ask, down to $_least wide', () {
    const at = TextScaler.linear;
    expect(PageZoom.of(at(1), 360), 1);
    expect(PageZoom.of(at(1.15), 360), closeTo(1.15, 1e-9));
    expect(PageZoom.of(at(2), 360), 1.25);
    // Narrower than that already, or with small words: left as it is.
    expect(PageZoom.of(at(2), 280), 1);
    expect(PageZoom.of(at(0.85), 360), 1);
  });

  testWidgets('a button grows with the words on it, and is still found under '
      'the finger', (tester) async {
    var taps = 0;
    final button = GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => taps++,
      child: const SizedBox(width: 100, height: 40, child: Text('存')),
    );
    await show(tester, button, 1);
    expect(tester.getRect(find.byType(GestureDetector)).size.width, 100);
    await show(tester, button, 1.2);
    final large = tester.getRect(find.byType(GestureDetector));
    expect(large.width, closeTo(120, 0.01));
    expect(large.height, closeTo(48, 0.01));
    await tester.tapAt(const Offset(115, 45));
    expect(taps, 1);
  });

  testWidgets('what is open stays open when the text size changes', (
    tester,
  ) async {
    final field = SizedBox(
      width: 200,
      height: 80,
      child: MaterialApp(home: Material(child: TextFormField())),
    );
    await show(tester, field, 1);
    await tester.enterText(find.byType(TextFormField), '寫到一半');
    await show(tester, field, 2);
    expect(find.text('寫到一半'), findsOneWidget);
  });

  testWidgets('words come out as large as the phone asks for, icons half as '
      'much larger as the page could not grow', (tester) async {
    late BuildContext seen;
    await show(
      tester,
      Builder(
        builder: (context) {
          seen = context;
          return const SizedBox();
        },
      ),
      2,
    );
    final media = MediaQuery.of(seen);
    expect(media.size.width, 288);
    expect(media.padding.top, closeTo(24 / 1.25, 0.01));
    // 1.25 by the page, the rest of the 2 by the words.
    expect(media.textScaler.scale(TextSize.body) * 1.25, TextSize.body * 2);
    expect(textGrowth(seen), closeTo(1.6, 0.01));
    expect(iconGrowth(seen), closeTo(1.3, 0.01));
  });

  test('a phone that hardly grows a large figure has it grow with the page '
      'and the icons all the same', () {
    // The page grew by all that is asked: nothing is left for the words.
    expect(const ZoomedText(TextScaler.linear(1.1), 1.25).scale(30), 30);
    // Body text twice as large, an amount of 32 left as it is.
    const scaler = ZoomedText(_SmallOnly(), 1.25);
    expect(scaler.scale(TextSize.body) * 1.25, TextSize.body * 2);
    expect(scaler.scale(TextSize.hero), closeTo(TextSize.hero * 1.3, 0.01));
  });

  test('two are the same for the same phone and page', () {
    const scaler = ZoomedText(TextScaler.linear(1.1), 1.25);
    expect(scaler, const ZoomedText(TextScaler.linear(1.1), 1.25));
    expect(scaler, isNot(const ZoomedText(TextScaler.linear(1.2), 1.25)));
  });
}

const _least = PageZoom.least;

/// A phone that doubles small words and leaves large ones alone.
final class _SmallOnly extends TextScaler {
  const _SmallOnly();

  @override
  double scale(double fontSize) => fontSize < 20 ? fontSize * 2 : fontSize;

  @override
  // ignore: deprecated_member_use
  double get textScaleFactor => 2;
}
