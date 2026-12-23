import 'package:design/glyphs.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

/// A line at the foot of 通知匣 that leads to something looked at now and
/// then, with what stands there now ([value]) at its right.
class QuietRow extends StatelessWidget {
  const QuietRow({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      button: true,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Space.target),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.s1),
            child: Row(
              children: [
                Expanded(child: Text(label, style: mutedSmall)),
                Text(value, style: mutedSmall),
                const SizedBox(width: Space.s1),
                const GlyphIcon(Glyph.next, size: 14, color: AppColors.muted),
              ],
            ),
          ),
        ),
      ),
    ),
  );
}
