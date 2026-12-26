import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/words/words.dart';
import 'package:flutter/material.dart';

import '../calc/import_file.dart';
import '../model/words.dart';

/// One thing told of the file read, or asked of it: its [label] small, the
/// answer large, and a line under it; pressed where it opens or changes
/// something.
class ImportTile extends StatelessWidget {
  const ImportTile({
    super.key,
    required this.glyph,
    required this.label,
    required this.value,
    this.detail,
    this.spoken,
    this.onTap,
  });

  final Glyph glyph;
  final String label;
  final String value;
  final String? detail;

  /// What a screen reader says after [label], in place of [value] and
  /// [detail].
  final String? spoken;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final color = deepOf(AppColors.accent);
    return ColorCard(
      color: AppColors.accent,
      amount: 0.16,
      radius: Radii.large,
      onTap: onTap,
      label: label,
      spoken: spoken ?? [value, ?detail].join('，'),
      padding: const EdgeInsets.all(Space.s3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              GlyphIcon(glyph, size: 16, color: color),
              const SizedBox(width: Space.s1),
              Expanded(
                child: OneLine(
                  label,
                  style: TextStyle(
                    fontSize: TextSize.small,
                    fontWeight: FontWeight.w700,
                    color: color,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.s1),
          OneLine(
            value,
            style: const TextStyle(
              fontSize: TextSize.title,
              fontWeight: FontWeight.w800,
            ),
          ),
          if (detail case final detail?) OneLine(detail, style: mutedCaption),
        ],
      ),
    );
  }
}

/// [tiles] two to a row; of an odd number, the first across the page.
class ImportTiles extends StatelessWidget {
  const ImportTiles(this.tiles, {super.key});

  final List<Widget> tiles;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      if (tiles.length.isOdd) CardRow([tiles.first]),
      for (var i = tiles.length % 2; i < tiles.length; i += 2)
        CardRow([tiles[i], tiles[i + 1]]),
    ],
  );
}

/// The question of a file with no 類型 column (D155): what its positive
/// amounts are, 支出 or 收入, each a card in its colour with an example.
class UntypedQuestion extends StatelessWidget {
  const UntypedQuestion({super.key, required this.onAnswer});

  final void Function(UntypedReading reading) onAnswer;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SectionTitle(importUntypedQuestionWords),
      CardRow([
        for (final (reading, name, color) in const [
          (UntypedReading.spending, Words.expense, AppColors.negative),
          (UntypedReading.income, Words.income, AppColors.positive),
        ])
          ColorCard(
            color: color,
            amount: 0.14,
            radius: Radii.large,
            onTap: () => onAnswer(reading),
            label: importUntypedAnswerWords(reading),
            padding: const EdgeInsets.all(Space.s3),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  name,
                  style: TextStyle(
                    fontSize: TextSize.title,
                    fontWeight: FontWeight.w800,
                    color: deepOf(color),
                  ),
                ),
                const SizedBox(height: Space.half),
                Text(importUntypedExampleWords(reading), style: mutedSmall),
              ],
            ),
          ),
      ]),
    ],
  );
}
