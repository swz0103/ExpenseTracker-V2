import 'package:design/components/colours.dart';
import 'package:design/settings_colors.dart';
import 'package:design/theme.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

/// Every colour drawn as a fill takes its dark value from one rule,
/// [darkFill], so the dark theme's fills are all equally bright.
void main() {
  final fills = <String, Shade>{
    ...Palette.all,
    for (final (i, s) in AppColors.shades.indexed) 'shade $i': s,
    'cash': AppColors.cash,
    'bank': AppColors.bank,
    'wallet': AppColors.wallet,
    'card': AppColors.card,
    'holdings': AppColors.holdings,
    'trash': SettingsColors.trash,
  };

  test('each fill\'s dark value is darkFill of its light one', () {
    final faults = <String>[];
    for (final MapEntry(key: name, value: shade) in fills.entries) {
      final want = Color(darkFill(shade.light));
      final got = Color(shade.darkValue);
      final off = [
        (want.r - got.r).abs(),
        (want.g - got.g).abs(),
        (want.b - got.b).abs(),
      ].reduce((a, b) => a > b ? a : b);
      if (off > 2 / 255) {
        faults.add(
          '$name: 0x${shade.darkValue.toRadixString(16)}, rule gives '
          '0x${want.toARGB32().toRadixString(16)}',
        );
      }
    }
    expect(faults, isEmpty, reason: faults.join('\n'));
  });

  test('a fill reads at the same contrast on a dark card', () {
    final card = Color(AppColors.white.darkValue).computeLuminance() + 0.05;
    for (final light in [0xFFC9A34A, 0xFF4A5D99, 0xFF9F4535, 0xFF5C9A83]) {
      final shown = Color(darkFill(light)).computeLuminance() + 0.05;
      expect(shown / card, closeTo(darkFillContrast, 0.05));
    }
  });

  test('marks keep their colour on the light theme', () {
    expect(markOf(AppColors.positive), AppColors.positive);
    Shade.dark = true;
    addTearDown(() => Shade.dark = false);
    expect(
      markOf(AppColors.positive).toARGB32(),
      darkFill(AppColors.positive.light),
    );
  });

  // Every AppColors colour that words are written in, on every ground
  // words sit on, both themes: 4.5:1 for body text (review 55 #4). track
  // is a ground for bars, not words, and faint only waits to be typed
  // (review 41 #4), so neither is held here.
  const words = <String, Shade>{
    'ink': AppColors.ink,
    'muted': AppColors.muted,
    'hint': AppColors.hint,
    'accent': AppColors.accent,
    'positive': AppColors.positive,
    'negative': AppColors.negative,
    'transfer': AppColors.transfer,
    'investment': AppColors.investment,
    'goldText': AppColors.goldText,
  };
  const grounds = <String, Shade>{
    'paper': AppColors.paper,
    'white': AppColors.white,
    'surface': AppColors.surface,
    'selected': AppColors.selected,
    'hero': AppColors.hero,
    'tile': AppColors.tile,
    'group': AppColors.group,
  };
  for (final dark in [false, true]) {
    test('every text colour reads at 4.5:1 on every ground, '
        '${dark ? 'dark' : 'light'}', () {
      final faults = [
        for (final MapEntry(key: w, value: word) in words.entries)
          for (final MapEntry(key: g, value: ground) in grounds.entries)
            if (contrastOf(_on(word, dark), _on(ground, dark)) case final r
                when r < 4.5)
              '$w on $g: ${r.toStringAsFixed(2)}',
      ];
      expect(faults, isEmpty, reason: faults.join('\n'));
    });
  }
  test('wordsOn never takes the worse of its two inks (review 65 #4)', () {
    // Greys, warm and cool tones from black to white: on a mid-tone where
    // neither reaches 4.5, the better ink is taken.
    const dark = Color(0xFF0F1A1F), white = Color(0xFFFFFFFF);
    final worse = <String>[];
    for (var v = 0; v < 256; v++) {
      for (final c in [
        Color.fromARGB(255, v, v, v),
        Color.fromARGB(255, v, (v * 0.8).round(), (v * 0.6).round()),
        Color.fromARGB(255, (v * 0.5).round(), (v * 0.8).round(), v),
      ]) {
        final w = contrastOf(white, c), d = contrastOf(dark, c);
        final best = w > d ? w : d;
        final picked = contrastOf(wordsOn(c), c);
        if (picked < 4.5 && picked < best - 1e-9) {
          worse.add('#${c.toARGB32().toRadixString(16)}');
        }
      }
    }
    expect(worse, isEmpty, reason: worse.join(' '));
  });
}

Color _on(Shade s, bool dark) => Color(dark ? s.darkValue : s.light);
