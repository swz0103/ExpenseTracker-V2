import 'package:design/paint.dart';
import 'package:design/theme.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

/// Review 142 MED-1: a character the bundled fonts leave out is drawn by
/// the phone's font, which picks its glyph by the text's language; text
/// painted on a canvas, or measured by the theme's style, has no widget
/// to give it one.
void main() {
  const zhTw = Locale.fromSubtags(
    languageCode: 'zh',
    scriptCode: 'Hant',
    countryCode: 'TW',
  );

  test('the app font names Traditional Chinese of Taiwan', () {
    expect(appFont.locale, zhTw);
    expect(appLocale, zhTw);
  });

  test('canvas text (a treemap\'s category, a chart\'s label) is laid out '
      'in Traditional Chinese, whatever style it is given', () {
    final painter = layoutText('鑫鑫腸', const TextStyle(fontSize: 12));
    expect(painter.text!.style!.locale, zhTw);
    painter.dispose();
  });

  test('every style of the theme\'s text names it too', () {
    final text = appTheme().textTheme;
    for (final style in [
      text.displayLarge,
      text.headlineMedium,
      text.titleSmall,
      text.bodyMedium,
      text.bodySmall,
      text.labelLarge,
      text.labelSmall,
    ]) {
      expect(style!.locale, zhTw);
    }
  });
}
