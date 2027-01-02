import 'package:design/design_system.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

import '../model/words.dart';

/// What is done with what is ticked, at the foot of 通知匣: left out, or
/// booked, [count] of them making [sum]; with trades in shares among them
/// they make none. Neither while none is.
class CapturesFoot extends StatelessWidget {
  const CapturesFoot({
    super.key,
    required this.count,
    required this.sum,
    required this.spokenSum,
    required this.onSkip,
    required this.onBook,
  });

  final int count;
  final String? sum;

  /// [sum] as a screen reader says it.
  final String? spokenSum;
  final VoidCallback onSkip;
  final VoidCallback onBook;

  static const _skipWidth = 84.0;

  @override
  Widget build(BuildContext context) {
    const size = Size.fromHeight(Controls.row);
    final none = count == 0;
    final skip = FilledButton(
      onPressed: none ? null : onSkip,
      style: solidButton(
        PressColors.button,
        ink: PressColors.accent,
        minimumSize: size,
      ),
      child: const Text(CaptureWords.skip),
    );
    final book = FilledButton(
      onPressed: none ? null : onBook,
      style: solidButton(AppColors.accent, minimumSize: size),
      child: OneLine(
        CaptureWords.book(count, sum),
        semanticsLabel: CaptureWords.spokenBook(count, spokenSum),
        alignment: Alignment.center,
      ),
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        Space.s5,
        Space.s2,
        Space.s5,
        Space.s3,
      ),
      child: Row(
        children: [
          ConstrainedBox(
            constraints: const BoxConstraints(minWidth: _skipWidth),
            child: IntrinsicWidth(child: skip),
          ),
          const SizedBox(width: Space.s2),
          Expanded(child: book),
        ],
      ),
    );
  }
}
