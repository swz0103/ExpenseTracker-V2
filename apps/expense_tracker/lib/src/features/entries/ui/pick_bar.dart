import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/words/words.dart';
import 'package:flutter/material.dart';

import '../../../core/messages/record_menu_messages.dart';

/// What can be done to the picked entries at once, along the foot of the
/// page over the app's own bar.
class PickBar extends StatelessWidget {
  const PickBar({
    super.key,
    required this.count,
    required this.onCategory,
    required this.onAccount,
    required this.onRemove,
    required this.onCancel,
  });

  final int count;
  final VoidCallback onCategory;
  final VoidCallback onAccount;
  final VoidCallback onRemove;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    Widget action(String label, VoidCallback onTap, {Color? color, Key? key}) =>
        TextButton(
          key: key,
          onPressed: onTap,
          style: wordButton(color ?? AppColors.accent),
          child: Text(label),
        );
    return Container(
      decoration: const BoxDecoration(
        color: AppColors.panel,
        border: Border(top: rowRule),
      ),
      padding: const EdgeInsets.symmetric(
        horizontal: Space.s5,
        vertical: Space.s2,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  RecordMenuWords.picked(count),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              IconButton(
                tooltip: Words.cancel,
                onPressed: onCancel,
                icon: const GlyphIcon(Glyph.close, size: 18),
              ),
            ],
          ),
          Wrap(
            spacing: 4,
            children: [
              action(RecordMenuWords.changeCategory, onCategory),
              action(RecordMenuWords.changeAccount, onAccount),
              action(
                Words.delete,
                onRemove,
                color: AppColors.danger,
                key: Keys.deletePicked,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
