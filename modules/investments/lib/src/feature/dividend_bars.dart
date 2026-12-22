import 'dart:math' as math;

import 'package:design/design_system.dart';
import 'package:design/display/amount.dart';
import 'package:design/invest_colors.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

import '../calc/dividend_outlook.dart';
import 'investments_page_book.dart';

/// What each holding is expected to pay in a year, the most first: its
/// name, a thick bar as long as its share of the largest, and the sum. The
/// first bar is gold, the others violet, on a grey track. When a name and
/// a sum leave a bar too little room, as with large text, the bar goes
/// under them.
class DividendBars extends StatelessWidget {
  const DividendBars({
    super.key,
    required this.book,
    required this.outlook,
    required this.names,
  });

  final InvestmentsPageBook book;
  final DividendOutlook outlook;

  /// What each stock is called, by code.
  final Map<String, String> names;

  static const _nameStyle = TextStyle(fontSize: TextSize.small);
  static const _sumStyle = TextStyle(
    fontSize: TextSize.small,
    fontWeight: FontWeight.w700,
  );

  /// The least room a bar is worth drawing beside its words in.
  static const _leastBar = 72.0;

  @override
  Widget build(BuildContext context) {
    if (outlook.order.isEmpty) return const SizedBox.shrink();
    final most = outlook.yearOf[outlook.order.first]!;
    return LayoutBuilder(
      builder: (context, box) {
        double widest(Iterable<String> words, TextStyle style) => words.fold(
          0,
          (most, w) => math.max(most, wordsWidth(context, w, style)),
        );
        final name = widest(outlook.order.map(_nameOf), _nameStyle);
        final sum = widest(outlook.order.map(_sumOf), _sumStyle);
        final beside =
            !largeText(context) &&
            box.maxWidth - name - sum - Space.s2 * 2 >= _leastBar;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, code) in outlook.order.indexed)
              _row(
                code,
                outlook.yearOf[code]! / most,
                first: i == 0,
                // Rounded up, so a word is never a hair too wide for it.
                columns: beside
                    ? (name.ceilToDouble(), sum.ceilToDouble())
                    : null,
              ),
          ],
        );
      },
    );
  }

  String _nameOf(String code) => names[code] ?? code;
  String _sumOf(String code) => book.money(outlook.yearOf[code]!);

  /// One holding's row: its words in [columns], the name's width and the
  /// sum's, with the bar between them; over the bar when null.
  Widget _row(
    String code,
    double part, {
    required bool first,
    required (double, double)? columns,
  }) {
    final bar = _Bar(
      part: part,
      colors: first ? InvestColors.mostBar : InvestColors.bar,
    );
    final name = Text(_nameOf(code), style: _nameStyle);
    final sum = Text(
      _sumOf(code),
      semanticsLabel: about(
        book.spoken(outlook.yearOf[code]!, sense: AmountSense.plain),
      ),
      textAlign: TextAlign.end,
      style: _sumStyle,
    );
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.s1),
        child: columns == null
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    alignment: WrapAlignment.spaceBetween,
                    spacing: Space.s2,
                    children: [name, sum],
                  ),
                  const SizedBox(height: Space.half),
                  bar,
                ],
              )
            : Row(
                children: [
                  SizedBox(width: columns.$1, child: name),
                  const SizedBox(width: Space.s2),
                  Expanded(child: bar),
                  const SizedBox(width: Space.s2),
                  SizedBox(width: columns.$2, child: sum),
                ],
              ),
      ),
    );
  }
}

/// A thick bar over [part] of its track, from the first of [colors] to
/// the last.
class _Bar extends StatelessWidget {
  const _Bar({required this.part, required this.colors});

  final double part;
  final List<Color> colors;

  static const _height = 18.0;
  static const _round = BorderRadius.all(Radius.circular(_height / 2));

  @override
  Widget build(BuildContext context) => Container(
    height: _height,
    decoration: const BoxDecoration(
      color: InvestColors.track,
      borderRadius: _round,
    ),
    alignment: AlignmentDirectional.centerStart,
    child: LayoutBuilder(
      builder: (context, box) => Container(
        height: _height,
        // Never less than round, so the smallest still shows.
        width: math.min(box.maxWidth, math.max(_height, box.maxWidth * part)),
        decoration: BoxDecoration(
          gradient: LinearGradient(colors: colors),
          borderRadius: _round,
        ),
      ),
    ),
  );
}
