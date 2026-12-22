import 'package:design/components.dart';
import 'package:design/theme.dart';
import 'package:design/settings_colors.dart';
import 'package:design/charts/treemap.dart';
import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';

/// The colours a card, a category, a tag or a setting is drawn in: words
/// in the deeper [deepOf] read at 4.5:1 on any tint of them up to 0.3,
/// and words on the solid colour ([wordsOn]) at 4.5:1, light and dark.
void main() {
  final colours = <String, Color>{
    for (final (i, c) in AppColors.categoryColors.indexed) 'category $i': c,
    for (final (i, c) in nameColors.indexed) 'name $i': c,
    for (final MapEntry(:key, :value) in Palette.all.entries) key: value,
    'backup': SettingsColors.backup,
    'folder': SettingsColors.folder,
    'reminders': SettingsColors.reminders,
    'budget': SettingsColors.budget,
    'daily': SettingsColors.daily,
    'password': SettingsColors.password,
    'recovery': SettingsColors.recovery,
    'trash': SettingsColors.trash,
    'about': SettingsColors.about,
    'warning': SettingsColors.warning,
    'main': SettingsColors.main,
    'accent': AppColors.accent,
    'positive': AppColors.positive,
    'negative': AppColors.negative,
    'investment': AppColors.investment,
    'transfer': AppColors.transfer,
    'receivable': AppColors.receivable,
  };

  tearDown(() => Shade.dark = false);

  for (final dark in [false, true]) {
    test(
      'words on coloured cards read at 4.5:1, ${dark ? 'dark' : 'light'}',
      () {
        Shade.dark = dark;
        final faults = <String>[];
        for (final MapEntry(key: name, value: colour) in colours.entries) {
          for (final amount in const [0.14, 0.2, 0.25, 0.3]) {
            final ratio = contrastOf(deepOf(colour), tintOf(colour, amount));
            if (ratio < 4.5) {
              faults.add(
                '$name on its $amount tint: ${ratio.toStringAsFixed(2)}',
              );
            }
          }
          final solid = contrastOf(wordsOn(colour), colour);
          if (solid < 4.5) {
            faults.add('words on $name: ${solid.toStringAsFixed(2)}');
          }
        }
        expect(faults, isEmpty, reason: faults.join('\n'));
      },
    );
  }

  for (final dark in [false, true]) {
    test('quiet words that say something (hint) read at 4.5:1 on every '
        'surface, ${dark ? 'dark' : 'light'}; faint does not, so it is '
        'only for what waits to be typed (review 41 #4)', () {
      Shade.dark = dark;
      const surfaces = {
        'white': AppColors.white,
        'paper': AppColors.paper,
        'surface': AppColors.surface,
      };
      for (final MapEntry(key: name, value: under) in surfaces.entries) {
        expect(
          contrastOf(AppColors.hint, under),
          greaterThanOrEqualTo(4.5),
          reason: 'hint on $name',
        );
      }
      // Faint on paper in the light theme reads at about 2.0:1.
      expect(contrastOf(AppColors.faint, AppColors.paper), lessThan(4.5));
    });
  }

  // The 分類 treemap paints its words on the canvas, where
  // textContrastGuideline cannot see them.
  for (final dark in [false, true]) {
    test('treemap words read at 4.5:1, ${dark ? 'dark' : 'light'}', () {
      Shade.dark = dark;
      final faults = [
        for (final (i, c) in AppColors.categoryColors.indexed)
          for (final faded in [false, true])
            if (contrastOf(
                  treemapWords(faded: faded),
                  treemapFill(c, faded: faded),
                ) <
                4.5)
              'category $i${faded ? ' faded' : ''}: '
                  '${contrastOf(treemapWords(faded: faded), treemapFill(c, faded: faded)).toStringAsFixed(2)}',
      ];
      expect(faults, isEmpty, reason: faults.join('\n'));
    });
  }

  // A picked chip (TintedChip): WordChip, the quick days, the holdings and
  // OwedCard's amount, in a kind colour or a person's (review 55 #3).
  for (final dark in [false, true]) {
    test(
      'words on a picked chip read at 4.5:1, ${dark ? 'dark' : 'light'}',
      () {
        Shade.dark = dark;
        final faults = [
          for (final MapEntry(:key, :value) in colours.entries)
            if (contrastOf(
                  TintedChip.inkOf(value, picked: true),
                  dark ? solidFill(value) : tintOf(value, 0.14),
                ) <
                4.5)
              key,
        ];
        expect(faults, isEmpty, reason: faults.join(', '));
      },
    );
  }
}
