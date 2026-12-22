import 'dart:math' as math;

import 'package:design/design_system.dart';
import 'package:design/display/amount.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

import '../calc/dividend_outlook.dart';
import '../model/words.dart';
import 'investments_page_book.dart';

/// 接下來的配息: the months a dividend is expected in, the soonest first
/// and marked, each a small card with the month on a line down the left
/// and a white card of what each holding pays then. The first four, and
/// all of them after a tap.
class DividendTimeline extends StatefulWidget {
  const DividendTimeline({
    super.key,
    required this.book,
    required this.outlook,
    required this.names,
  });

  final InvestmentsPageBook book;
  final DividendOutlook outlook;

  /// What each stock is called, by code.
  final Map<String, String> names;

  @override
  State<DividendTimeline> createState() => _DividendTimelineState();
}

class _DividendTimelineState extends State<DividendTimeline> {
  static const _shortly = 4;

  var _all = false;

  @override
  Widget build(BuildContext context) {
    final paying = widget.outlook.paying;
    final shown = _all ? paying : paying.take(_shortly).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, month) in shown.indexed)
          _Month(
            book: widget.book,
            outlook: widget.outlook,
            names: widget.names,
            place: month,
            above: i > 0,
            below: i < shown.length - 1,
          ),
        if (shown.length < paying.length)
          Center(
            child: TextButton(
              onPressed: () => setState(() => _all = true),
              style: wordButton(AppColors.accent),
              child: Text(ListWords.allMonths(paying.length)),
            ),
          ),
      ],
    );
  }
}

/// One month of [DividendTimeline]: the one at [place] of the outlook's.
class _Month extends StatelessWidget {
  const _Month({
    required this.book,
    required this.outlook,
    required this.names,
    required this.place,
    required this.above,
    required this.below,
  });

  final InvestmentsPageBook book;
  final DividendOutlook outlook;
  final Map<String, String> names;
  final int place;

  /// Whether the line goes on up to the month before, and down to the
  /// next; the soonest has none above.
  final bool above;
  final bool below;

  static const _monthStyle = TextStyle(
    fontSize: TextSize.body,
    fontWeight: FontWeight.w800,
  );
  static const _nearStyle = TextStyle(fontSize: TextSize.tiny);

  /// The room either side of a month on its card.
  static const _aside = Space.s2;

  @override
  Widget build(BuildContext context) {
    final large = largeText(context);
    // As wide as the widest month, so the line down them is straight.
    final across = [
      wordsWidth(context, ListWords.month(12), _monthStyle),
      wordsWidth(context, ListWords.soonest, _nearStyle),
    ].reduce(math.max).ceilToDouble();
    final month = _monthCard(across);
    final paid = GroupBox(
      // A light gold, as dividends are everywhere; the soonest deeper.
      color: tintOf(Palette.gold, above ? 0.12 : 0.22),
      padding: const EdgeInsets.symmetric(
        horizontal: Space.s3,
        vertical: Space.s2,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisAlignment: MainAxisAlignment.center,
        children: _lines(),
      ),
    );
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.only(bottom: Space.s2),
        // With large text the month is a line over its card.
        child: large
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  month,
                  const SizedBox(height: Space.s1),
                  SizedBox(width: double.infinity, child: paid),
                ],
              )
            : IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: across + _aside * 2,
                      child: CustomPaint(
                        painter: _Line(
                          above: above,
                          below: below,
                          color: AppColors.line,
                        ),
                        child: Center(child: month),
                      ),
                    ),
                    const SizedBox(width: Space.s2),
                    Expanded(child: paid),
                  ],
                ),
              ),
      ),
    );
  }

  /// 1 月, 明年 over it when it is; on gold when it is the soonest.
  Widget _monthCard(double across) {
    final month = outlook.months[place];
    return Container(
      width: across + _aside * 2,
      padding: const EdgeInsets.symmetric(vertical: Space.s2),
      decoration: BoxDecoration(
        color: tintOf(above ? Palette.slate : Palette.gold, above ? 0.14 : 0.3),
        borderRadius: BorderRadius.circular(Radii.medium),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (month.year != book.view.today.year)
            Text(ListWords.nextYear, style: _nearStyle),
          Text(ListWords.month(month.month), style: _monthStyle),
          if (!above) Text(ListWords.soonest, style: _nearStyle),
        ],
      ),
    );
  }

  /// What each holding pays in the month, the most first, the month's
  /// total over them when there are several.
  List<Widget> _lines() {
    final month = outlook.byMonth[place];
    final paying = [
      for (final MapEntry(key: code, value: sum) in month.entries) (code, sum),
    ]..sort((a, b) => b.$2.compareTo(a.$2));
    return [
      if (paying.length > 1)
        _line(
          ListWords.monthTotal(countOf(paying.length, CountUnit.stocks)),
          outlook.sums[place],
          bold: true,
        ),
      for (final (code, sum) in paying)
        _line(names[code] ?? code, sum, bold: paying.length == 1),
    ];
  }

  /// [name] and about how much; the sum goes under the name when both do
  /// not fit on a line.
  Widget _line(String name, int sum, {required bool bold}) {
    final style = bold
        ? const TextStyle(fontSize: TextSize.body, fontWeight: FontWeight.w700)
        : mutedSmall;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.half),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: Space.s2,
        children: [
          Text(name, style: style),
          KeepFigures(
            child: Text(
              about(book.money(sum)),
              semanticsLabel: about(book.spoken(sum, sense: AmountSense.plain)),
              style: style,
            ),
          ),
        ],
      ),
    );
  }
}

/// The line down the months, up to the one before and down to the next.
class _Line extends CustomPainter {
  _Line({required this.above, required this.below, required Color color})
    : color = Color(color.toARGB32());

  final bool above;
  final bool below;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final middle = size.center(Offset.zero);
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2;
    if (above) canvas.drawLine(Offset(middle.dx, 0), middle, paint);
    if (below) {
      // Through the gap to the next month too.
      canvas.drawLine(middle, Offset(middle.dx, size.height + Space.s2), paint);
    }
  }

  @override
  bool shouldRepaint(_Line old) =>
      old.above != above || old.below != below || old.color != color;
}
