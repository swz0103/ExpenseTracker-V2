import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/words/words.dart';
import 'package:flutter/material.dart';

import 'package:ledger_import_export/calc/import_file.dart';
import 'package:ledger_import_export/model/words.dart';

/// What the import preview says of how a file was read: the lines it
/// left out, and the way its 支出 were read.

/// The lines of [found] left out and why, on a panel in [color].
void showSkippedLines(BuildContext context, Import found, Color color) {
  showPanel<void>(
    context,
    (context) => CenterPanel(
      glyph: Glyph.info,
      color: color,
      title: importSkippedTitle(found.skipped),
      detail: importSkippedDetail,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final why in found.problems)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.s2),
              child: Text(why, style: const TextStyle(fontSize: TextSize.body)),
            ),
          if (found.problems.length < found.skipped)
            const Text(importSkippedOtherWords, style: mutedSmall),
          const SizedBox(height: Space.s2),
          const Text(duplicateRules, style: mutedSmall),
        ],
      ),
      actions: [
        PanelButton(Words.gotIt, onTap: () => Navigator.of(context).pop()),
      ],
    ),
  );
}

/// The caption under the preview's card saying how the file's 支出 were
/// read (D139), [words], with the offer to read them the other way in
/// [color]: a tap calls [onFlip] (review 70, 2).
class SpendingSignsCaption extends StatelessWidget {
  const SpendingSignsCaption(
    this.signs,
    this.words, {
    required this.color,
    required this.onFlip,
    super.key,
  });

  final SpendingSigns signs;
  final String words;
  final Color color;
  final VoidCallback onFlip;

  @override
  Widget build(BuildContext context) => InkWell(
    key: Keys.importFlipSigns,
    onTap: onFlip,
    child: Text.rich(
      TextSpan(
        text: '$words　',
        children: [
          TextSpan(
            text: flipSpendingWords(signed: signs != SpendingSigns.signed),
            style: TextStyle(color: color),
          ),
        ],
      ),
      style: mutedSmall,
    ),
  );
}

/// The accounts and categories an import adds, each on a chip in [tint].
class AddedNames extends StatelessWidget {
  const AddedNames(this.names, {super.key, required this.tint});

  final List<String> names;
  final Color tint;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final name in names)
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: Space.s3,
              vertical: Space.s2,
            ),
            decoration: BoxDecoration(
              color: tintOf(tint, 0.3),
              borderRadius: BorderRadius.circular(Radii.largeIncreased),
            ),
            child: Text(
              '＋ $name',
              style: const TextStyle(
                fontSize: TextSize.small,
                fontWeight: FontWeight.w700,
                color: AppColors.goldText,
              ),
            ),
          ),
      ],
    );
  }
}
