import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

import 'quiet_row.dart';

/// What a sheet says before something outside the book is read, and the
/// button that turns the reading on or off: [facts], what is read, what is
/// not and where it goes; the button [action]; and under it [question],
/// which opens to its answer, for what stops many a person on the way.
class ReadingSheet extends StatefulWidget {
  const ReadingSheet({
    super.key,
    required this.title,
    required this.facts,
    required this.action,
    required this.onAction,
    this.field,
    this.note,
    this.more = const [],
    this.question,
  });

  final String title;
  final List<(Glyph, String)> facts;
  final String action;

  /// None while it cannot be pressed.
  final VoidCallback? onAction;

  /// What the reading needs told, over the button.
  final Widget? field;

  /// What went wrong the last time, under that.
  final String? note;

  /// What else can be done, under the button.
  final List<Widget> more;

  final ({String ask, String answer})? question;

  @override
  State<ReadingSheet> createState() => _ReadingSheetState();
}

class _ReadingSheetState extends State<ReadingSheet> {
  var _asked = false;

  Widget _fact(Glyph glyph, String text) => Padding(
    padding: const EdgeInsets.only(bottom: Space.s3),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        GlyphIcon(glyph, size: 18, color: AppColors.accent),
        const SizedBox(width: Space.s3),
        Expanded(child: Text(text)),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s5),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Semantics(
          header: true,
          child: Text(
            widget.title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: TextSize.heading,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        const SizedBox(height: Space.s4),
        for (final (glyph, text) in widget.facts) _fact(glyph, text),
        if (widget.field case final field?)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.s3),
            child: field,
          ),
        if (widget.note case final note?)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.s3),
            child: Text(
              note,
              style: const TextStyle(
                color: AppColors.goldText,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        const SizedBox(height: Space.s1),
        FilledButton(
          onPressed: widget.onAction,
          style: solidButton(
            AppColors.accent,
            minimumSize: const Size.fromHeight(Controls.row),
          ),
          child: Text(widget.action),
        ),
        ...widget.more,
        if (widget.question case final question?)
          _asked
              ? Padding(
                  padding: const EdgeInsets.only(top: Space.s3),
                  child: Text(question.answer, style: mutedSmall),
                )
              : QuietRow(
                  label: question.ask,
                  value: '',
                  onTap: () => setState(() => _asked = true),
                ),
      ],
    ),
  );
}
