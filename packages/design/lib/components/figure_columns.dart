import 'package:flutter/material.dart';

import '../spacing.dart';
import '../theme.dart';
import 'colours.dart';
import 'one_line.dart';

/// One of [FigureColumns]: a [label] over its [value], and [sub] under it.
@immutable
final class FigureColumn {
  const FigureColumn({
    required this.label,
    required this.value,
    this.spoken,
    this.color,
    this.sub,
    this.onTap,
    this.hint,
  });

  final String label;
  final String value;

  /// [value] as a screen reader says it.
  final String? spoken;

  /// The figure's colour, drawn a step deeper; the page's ink when null.
  final Color? color;
  final String? sub;

  /// What a tap does, said to a screen reader as [hint].
  final VoidCallback? onTap;
  final String? hint;
}

/// Two or three figures in the middle of a page with no card under them,
/// side by side with a hair line between (本月流入｜本月流出, 本期未出帳｜
/// 可用額度｜今年回饋). When the phone's text or the figures are too large
/// to stand side by side, each takes a row: its label, then its figure at
/// the end.
class FigureColumns extends StatelessWidget {
  const FigureColumns(this.items, {super.key});

  final List<FigureColumn> items;

  static const _value = TextStyle(
    fontSize: TextSize.title,
    fontWeight: FontWeight.w800,
  );

  bool _fits(BuildContext context, double width) {
    final each = width / items.length - Space.s2 * 2;
    return items.every(
      (item) =>
          wordsWidth(context, item.value, _value) * FigureScale.card <= each &&
          wordsWidth(context, item.label, mutedSmall) * FigureScale.card <=
              each &&
          wordsWidth(context, item.sub ?? '', mutedCaption) *
                  FigureScale.card <=
              each,
    );
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: Space.s2),
    child: LayoutBuilder(
      builder: (context, box) =>
          _fits(context, box.maxWidth) ? _columns() : _rows(),
    ),
  );

  Widget _columns() => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, item) in items.indexed) ...[
          if (i > 0)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: Space.s2),
              child: VerticalDivider(width: 1, color: AppColors.line),
            ),
          Expanded(
            child: _tappable(
              item,
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: Space.s1,
                  vertical: Space.s2,
                ),
                child: Column(
                  children: [
                    _middle(item.label, mutedSmall),
                    _middle(item.value, _styleOf(item), spoken: item.spoken),
                    if (item.sub case final sub?) _middle(sub, mutedCaption),
                  ],
                ),
              ),
            ),
          ),
        ],
      ],
    ),
  );

  static Widget _middle(String words, TextStyle style, {String? spoken}) =>
      OneLine(
        words,
        alignment: Alignment.center,
        textAlign: TextAlign.center,
        semanticsLabel: spoken,
        style: style,
      );

  Widget _rows() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, item) in items.indexed) ...[
        if (i > 0) const Divider(height: 1, color: AppColors.line),
        _tappable(
          item,
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.s2),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: Space.s2,
                  children: [
                    Text(item.label, style: mutedSmall),
                    KeepFigures(
                      child: Text(
                        item.value,
                        semanticsLabel: item.spoken,
                        style: _styleOf(item),
                      ),
                    ),
                  ],
                ),
                if (item.sub case final sub?)
                  KeepFigures(
                    child: Text(
                      sub,
                      textAlign: TextAlign.end,
                      style: mutedCaption,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ],
    ],
  );

  static TextStyle _styleOf(FigureColumn item) => _value.copyWith(
    color: item.color == null ? AppColors.ink : deepOf(item.color!),
  );

  /// The column as one thing to a screen reader, a button when it opens
  /// something.
  static Widget _tappable(FigureColumn item, Widget child) {
    final tap = item.onTap;
    if (tap == null) return MergeSemantics(child: child);
    return MergeSemantics(
      child: Semantics(
        button: true,
        hint: item.hint,
        child: InkWell(
          onTap: tap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: Space.target),
            child: child,
          ),
        ),
      ),
    );
  }
}
