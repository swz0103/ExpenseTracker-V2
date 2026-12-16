/// Review 68 #4 (probe R68-5), as regression tests: the seven places the
/// pixel contrast check once skipped. Each word it flagged, in its own
/// colour on its own ground, reads at 4.5:1, so the places now run the
/// check (contrastFaults, in layout_common_test.dart and
/// layout_common_dark_test.dart) with nothing skipped.
library;

import 'package:design/theme.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../support/ink_contrast.dart';
import '../../support/places.dart';

void main() {
  setUpAll(loadFonts);

  const cases = [
    (false, '篩選', '–'),
    (false, '新增帳戶', 'EUR'),
    (false, '新增帳戶', '更多'),
    (false, '帳戶 更多圖示', '美元'),
    (false, '記一筆 投資', '賣出'),
    (false, 'review: 記一筆 買進', '賣出'),
    (true, '帳戶 更多圖示', '美元'),
    (true, '記一筆 全部分類', '飲食日常'),
  ];
  for (final (dark, name, words) in cases) {
    final theme = dark ? 'dark' : 'light';
    testWidgets('$theme, $name: 「$words」 reads at 4.5:1 on its ground', (
      tester,
    ) async {
      Shade.dark = dark;
      addTearDown(() => Shade.dark = false);
      final place = allPlaces.firstWhere((p) => p.name == name);
      await place.open(tester, const Look(360, 1, height: 2600));
      final inks = inksOf(tester, words: words);
      expect(inks, isNotEmpty, reason: '「$words」 is drawn');
      for (final ink in inks) {
        expect(contrast(ink.ink, ink.ground), greaterThanOrEqualTo(4.5));
      }
    });
  }

  testWidgets('篩選: the dash between 最少 and 最多 is not read out', (tester) async {
    final semantics = tester.ensureSemantics();
    final place = allPlaces.firstWhere((p) => p.name == '篩選');
    await place.open(tester, const Look(360, 1, height: 2600));
    expect(find.text('–'), findsOneWidget);
    expect(find.bySemanticsLabel('–'), findsNothing);
    semantics.dispose();
  });
}
