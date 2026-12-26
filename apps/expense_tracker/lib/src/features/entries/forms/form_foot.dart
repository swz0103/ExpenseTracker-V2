import 'package:design/components/button_face.dart';
import 'package:design/edit_guard.dart';
import 'package:design/glyphs.dart';
import 'package:design/keys.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

import 'fields_fold.dart';

/// The foot of an entry being written, one row over the keypad
/// (2026-12-25): the pill that opens the form's [fold], then as marks
/// [discard] (暫存, 刪除 or 略過) and 取消 (D83). Each mark says its word on
/// a long press and to a screen reader. The keypad's ✓ keeps the entry.
class FormFoot extends StatelessWidget {
  const FormFoot({
    super.key,
    required this.fold,
    required this.discard,
    required this.glyph,
    this.danger = false,
    required this.onDiscard,
  });

  final FieldsFold? fold;
  final String discard;
  final Glyph glyph;

  /// In the danger colour: it deletes.
  final bool danger;
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(Space.s5, Space.s1, Space.s3, 0),
    child: Row(
      children: [
        Expanded(
          child: switch (fold) {
            final fold? => FoldPill(fold),
            null => const SizedBox(),
          },
        ),
        const SizedBox(width: Space.s1),
        FaceIconButton(
          key: Keys.discard,
          glyph: glyph,
          label: discard,
          onPressed: onDiscard,
          color: danger ? AppColors.danger : AppColors.ink,
          face: AppColors.surface,
        ),
        const CancelButton(mark: true),
      ],
    ),
  );
}
