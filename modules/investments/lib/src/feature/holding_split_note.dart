import 'package:design/design_system.dart';
import 'package:design/display/date.dart' show formatYMd;
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

import '../calc/unsaid_split.dart';
import '../model/words.dart';

/// Under a holding's line: that its prices tell of a split the book does
/// not, and the way to write it. It asks; no share is added by itself.
class HoldingSplitNote extends StatelessWidget {
  const HoldingSplitNote({super.key, required this.split, required this.onSay});

  final UnsaidSplit split;

  /// Writes the split, or opens the record of it.
  final VoidCallback onSay;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Sentence(
        ChartWords.unsaidSplit(formatYMd(split.day), '${split.into}'),
        style: mutedSmall,
      ),
      TextButton(onPressed: onSay, child: const Text(ChartWords.saySplit)),
    ],
  );
}
