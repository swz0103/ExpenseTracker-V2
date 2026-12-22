import 'package:design/components.dart';
import 'package:design/glyphs.dart';
import 'package:design/status_look.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Words and marks drawn on a solid fill, worked out from the theme's
/// own colours in both themes: a badge's words at 4.5:1 (WCAG 1.4.3),
/// an icon on its square at 3:1 (WCAG 1.4.11).
void main() {
  // Every fill a badge or an icon square is drawn on: the palette, the
  // account groups and the colours a status takes.
  final fills = <String, Shade>{
    ...Palette.all,
    for (final (i, s) in AppColors.shades.indexed) 'shade $i': s,
    'cash': AppColors.cash,
    'bank': AppColors.bank,
    'wallet': AppColors.wallet,
    'card': AppColors.card,
    'holdings': AppColors.holdings,
    'receivable': AppColors.receivable,
    'negative': AppColors.negative,
    'positive': AppColors.positive,
    'muted': AppColors.muted,
    'accent': AppColors.accent,
    'faint': AppColors.faint,
  };

  for (final dark in [false, true]) {
    final theme = dark ? 'dark' : 'light';

    testWidgets('a badge\'s words read at 4.5:1 on every fill, $theme', (
      tester,
    ) async {
      Shade.dark = dark;
      addTearDown(() => Shade.dark = false);
      final faults = <String>[];
      for (final MapEntry(key: name, value: fill) in fills.entries) {
        await tester.pumpWidget(
          MaterialApp(
            home: StatusBadge(
              StatusLook(
                id: name,
                words: '今天繳款',
                color: fill,
                glyph: Glyph.bell,
                alerts: true,
              ),
            ),
          ),
        );
        final words = tester.widget<Text>(find.text('今天繳款')).style!.color!;
        // The ground as it is drawn: the colour's middle tone when dark.
        final badge = tester.widget<Container>(
          find.descendant(
            of: find.byType(StatusBadge),
            matching: find.byType(Container),
          ),
        );
        final ground = (badge.decoration! as BoxDecoration).color!;
        final ratio = contrastOf(words, ground);
        if (ratio < 4.5) faults.add('$name: ${ratio.toStringAsFixed(2)}');
      }
      expect(faults, isEmpty, reason: faults.join('\n'));
    });

    testWidgets('an icon reads at 3:1 on its square, $theme', (tester) async {
      Shade.dark = dark;
      addTearDown(() => Shade.dark = false);
      final faults = <String>[];
      for (final MapEntry(key: name, value: fill) in fills.entries) {
        await tester.pumpWidget(
          MaterialApp(home: Center(child: SquareIcon(Glyph.bell, fill))),
        );
        final square = tester.widget<Container>(
          find.descendant(
            of: find.byType(SquareIcon),
            matching: find.byType(Container),
          ),
        );
        final ground = (square.decoration! as BoxDecoration).color!;
        final mark = tester.widget<GlyphIcon>(find.byType(GlyphIcon)).color!;
        final ratio = contrastOf(mark, ground);
        if (ratio < 3) faults.add('$name: ${ratio.toStringAsFixed(2)}');
      }
      expect(faults, isEmpty, reason: faults.join('\n'));
    });
  }

  testWidgets('a badge\'s words grow with the system\'s text size', (
    tester,
  ) async {
    Future<double> height(double scale) async {
      await tester.pumpWidget(
        MediaQuery(
          data: MediaQueryData(textScaler: TextScaler.linear(scale)),
          child: const Directionality(
            textDirection: TextDirection.ltr,
            child: Center(
              child: StatusBadge(
                StatusLook(
                  id: 'near',
                  words: '快用完',
                  color: Palette.gold,
                  glyph: Glyph.hourglass,
                  alerts: true,
                ),
              ),
            ),
          ),
        ),
      );
      return tester.getSize(find.text('快用完')).height;
    }

    final normal = await height(1);
    expect(await height(2), greaterThan(normal * 1.8));
  });

  test('marksOn keeps white where it reads at 3:1, else the better ink', () {
    const white = Color(0xFFFFFFFF);
    // White on the light theme's gold reads 2.38:1: near black instead.
    expect(marksOn(Color(Palette.gold.light)), isNot(white));
    // White on the light theme's green reads 3.28:1: kept.
    expect(marksOn(Color(Palette.green.light)), white);
  });

  // 高對比 (2026-12-20): grey words deeper, lines clearer, light or dark.
  for (final dark in [false, true]) {
    final theme = dark ? 'dark' : 'light';
    test('高對比 grey words read at 7:1 on every surface, $theme', () {
      Shade.dark = dark;
      Shade.contrast = true;
      addTearDown(() => Shade.dark = Shade.contrast = false);
      final faults = <String>[];
      for (final (name, words) in [
        ('ink', AppColors.ink),
        ('muted', AppColors.muted),
        ('hint', AppColors.hint),
      ]) {
        for (final (under, fill) in [
          ('paper', AppColors.paper),
          ('white', AppColors.white),
          ('surface', AppColors.surface),
        ]) {
          final ratio = contrastOf(words, fill);
          if (ratio < 7) {
            faults.add('$name on $under: ${ratio.toStringAsFixed(2)}');
          }
        }
      }
      expect(faults, isEmpty, reason: faults.join('\n'));
    });

    test('高對比 lines stand out further than the usual ones, $theme', () {
      Shade.dark = dark;
      addTearDown(() => Shade.dark = Shade.contrast = false);
      double ratio(Shade line) => contrastOf(line, AppColors.paper);
      Shade.contrast = false;
      final usual = (ratio(AppColors.line), ratio(AppColors.faint));
      Shade.contrast = true;
      final high = (ratio(AppColors.line), ratio(AppColors.faint));
      expect(high.$1, greaterThan(usual.$1));
      expect(high.$2, greaterThan(usual.$2));
      // A rule must still read as a thin line (3:1, WCAG 1.4.11) on the
      // page it divides, under 高對比.
      expect(high.$2, greaterThanOrEqualTo(3));
    });
  }

  test('a colour with no 高對比 value keeps its own', () {
    addTearDown(() => Shade.contrast = false);
    final before = AppColors.paper.toARGB32();
    Shade.contrast = true;
    expect(AppColors.paper.toARGB32(), before);
  });
}
