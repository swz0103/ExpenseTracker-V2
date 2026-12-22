import 'package:design/components.dart' show contrastOf;
import 'package:design/invest_colors.dart';
import 'package:design/theme.dart';
import 'package:flutter_test/flutter_test.dart';

/// The words on a holding's card read on it in every look: 4.5:1 (WCAG
/// 1.4.3), and 7:1 under 高對比 for the ink and the muted words.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  tearDown(() => Shade.show(dark: false, contrast: false));

  for (final dark in [false, true]) {
    test('the words on a card, ${dark ? 'dark' : 'light'}', () {
      const words = {
        'ink': AppColors.ink,
        'muted': AppColors.muted,
        'rise': AppColors.rise,
        'fall': AppColors.fall,
      };
      for (final contrast in [false, true]) {
        Shade.show(dark: dark, contrast: contrast);
        for (final MapEntry(key: name, value: color) in words.entries) {
          final strong = contrast && (name == 'ink' || name == 'muted');
          expect(
            contrastOf(color, InvestColors.card),
            greaterThanOrEqualTo(strong ? 7 : 4.5),
            reason: '$name, 高對比 $contrast',
          );
        }
      }
    });

    test('a bar stands out from its track, ${dark ? 'dark' : 'light'}', () {
      Shade.show(dark: dark);
      for (final bar in [InvestColors.bar, InvestColors.mostBar]) {
        expect(
          contrastOf(bar.last, InvestColors.track),
          greaterThan(1.8),
          reason: '$bar',
        );
      }
    });
  }
}
