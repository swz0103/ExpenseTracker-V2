import 'package:design/components/colours.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// A field's hint is what a blank field asks for: it reads at 4.5:1 on
/// every ground a field sits on, light and dark, whether a field names
/// its hint's style ([hintText]) or takes the theme's (A11Y-03), and with
/// large text it is not cut short (A11Y-01).
void main() {
  const grounds = <String, Shade>{
    'paper': AppColors.paper,
    'white': AppColors.white,
    'surface': AppColors.surface,
    'selected': AppColors.selected,
    'hero': AppColors.hero,
    'tile': AppColors.tile,
    'group': AppColors.group,
  };

  /// The colour the hint of a field is drawn in, in the app's theme.
  Future<Color> drawnHint(
    WidgetTester tester,
    InputDecoration decoration,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        key: UniqueKey(),
        theme: appTheme(),
        home: Scaffold(body: TextField(decoration: decoration)),
      ),
    );
    final hint = tester.renderObject<RenderParagraph>(
      find.text(decoration.hintText!),
    );
    return hint.text.style!.color!;
  }

  for (final dark in [false, true]) {
    final theme = dark ? 'dark' : 'light';
    testWidgets('a hint reads at 4.5:1 on every ground, $theme', (
      tester,
    ) async {
      Shade.dark = dark;
      addTearDown(() => Shade.dark = false);
      final faults = <String>[];
      for (final (how, decoration) in [
        ('the theme\'s', const InputDecoration(hintText: '帳戶名稱')),
        (
          'hintText',
          const InputDecoration(hintText: '帳戶名稱', hintStyle: hintText),
        ),
      ]) {
        final color = await drawnHint(tester, decoration);
        for (final MapEntry(key: name, value: ground) in grounds.entries) {
          final on = Color(dark ? ground.darkValue : ground.light);
          final ratio = contrastOf(color.withValues(alpha: 1), on);
          if (ratio < 4.5) {
            faults.add('$how hint on $name: ${ratio.toStringAsFixed(2)}');
          }
        }
      }
      expect(faults, isEmpty, reason: faults.join('\n'));
    });
  }

  testWidgets('with large text a hint takes more lines, not an ellipsis', (
    tester,
  ) async {
    late BuildContext seen;
    await tester.pumpWidget(
      MaterialApp(
        theme: appTheme(),
        home: MediaQuery(
          data: const MediaQueryData(
            size: Size(200, 600),
            textScaler: TextScaler.linear(2),
          ),
          child: Scaffold(
            body: Builder(
              builder: (context) {
                seen = context;
                return TextField(
                  decoration: InputDecoration(
                    hintText: '貸款名稱，例如房貸',
                    hintMaxLines: hintLines(context),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
    expect(largeText(seen), isTrue);
    final hint = tester.renderObject<RenderParagraph>(find.text('貸款名稱，例如房貸'));
    expect(hint.didExceedMaxLines, isFalse);
  });
}
