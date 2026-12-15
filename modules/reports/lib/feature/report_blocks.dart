import 'package:flutter/material.dart';

import 'package:design/sizes.dart';
import 'package:design/display/amount.dart';
import 'package:design/glyphs.dart';

import 'package:design/theme.dart';
import 'package:design/design_system.dart';

import '../model/report_reads.dart';
import 'report_book.dart';
import '../model/words.dart';

import 'package:design/display/date.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/words/words.dart';

// The pieces the tabs are made of: the readout, the main card, the tinted blocks.

/// The chosen stretch, or the whole period, in one line.
class ReportReadout extends StatelessWidget {
  const ReportReadout({
    super.key,
    required this.book,
    required this.label,
    required this.income,
    required this.expense,
    this.worth,
  });

  final ReportBook book;
  final String label;
  final int income;
  final int expense;

  /// Net worth at the stretch's end; none for one still ahead.
  final int? worth;

  @override
  Widget build(BuildContext context) {
    final left = income - expense;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Space.s4,
        vertical: Space.s2,
      ),
      decoration: BoxDecoration(
        color: AppColors.tile,
        borderRadius: BorderRadius.circular(Radii.large),
      ),
      child: Row(
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: TextSize.small,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(width: Space.s3),
          // Wraps onto a second line rather than shrinking when the
          // phone's text is large.
          Expanded(
            child: Wrap(
              alignment: WrapAlignment.end,
              spacing: 12,
              runSpacing: 2,
              children: [
                _figure(ReportWords.inShort, income, AppColors.positive),
                _figure(ReportWords.outShort, expense, AppColors.negative),
                _figure(ReportWords.leftShort, left, AppColors.ofBalance(left)),
                if (worth case final w?)
                  _figure(Words.netWorth, w, AppColors.investment),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // With large text a nine-digit figure goes onto a line of its own,
  // never broken in two (review 128).
  Widget _figure(String label, int value, Color color) => KeepFigures(
    child: Text.rich(
      TextSpan(
        children: [
          TextSpan(text: '$label ', style: mutedText),
          TextSpan(
            text: book.money(value),
            style: TextStyle(fontWeight: FontWeight.w700, color: color),
          ),
        ],
      ),
      style: const TextStyle(fontSize: TextSize.small),
    ),
  );
}

/// The main card: 結餘 big on the left, 收入 with what of it was
/// dividends on the right, a bar of spending against what was kept, and
/// 支出 against last year beside how much of the income was kept.
class ReportHero extends StatelessWidget {
  const ReportHero({
    super.key,
    required this.book,
    required this.income,
    required this.expense,
    required this.dividends,
    required this.lastExpense,
    this.until,
  });

  final ReportBook book;
  final int income;
  final int expense;
  final int dividends;
  final int lastExpense;

  /// The period runs past today: its sums are up to this day.
  final DateTime? until;

  @override
  Widget build(BuildContext context) {
    final kept = income - expense;
    final keptShare = income <= 0 ? 0 : percent(kept, income);
    final spentShare = income <= 0
        ? (expense > 0 ? 1.0 : 0.0)
        : (expense / income).clamp(0.0, 1.0);
    final change = lastExpense == 0
        ? null
        : percent(expense - lastExpense, lastExpense);
    final until = this.until;
    return HeroCard(
      padding: const EdgeInsets.fromLTRB(
        Space.s4,
        Space.s4,
        Space.s4,
        Space.s4,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            until == null
                ? ReportWords.left
                : ReportWords.leftUntil(formatMd(until)),
            style: const TextStyle(
              fontSize: TextSize.small,
              fontWeight: FontWeight.w800,
              color: AppColors.accent,
            ),
          ),
          _figures(kept),
          const SizedBox(height: Space.s3),
          _SpentBar(spentShare: spentShare),
          const SizedBox(height: Space.s2),
          _legend(keptShare, change),
        ],
      ),
    );
  }

  /// 結餘 big, and 收入 with what of it was dividends; 收入 goes under 結餘
  /// when both do not fit on a line.
  Widget _figures(int kept) => Wrap(
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.end,
    spacing: 12,
    runSpacing: 2,
    children: [
      // Never broken across lines: a nine-digit 結餘 shrinks to fit the
      // card's width instead (review 132).
      OneLine(
        book.money(kept),
        style: TextStyle(
          fontSize: TextSize.big,
          fontWeight: FontWeight.w800,
          color: AppColors.ofBalance(kept),
        ),
      ),
      Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            ReportWords.incomeOf(book.money(income)),
            style: const TextStyle(
              fontSize: TextSize.title,
              fontWeight: FontWeight.w800,
              color: AppColors.positive,
            ),
          ),
          if (dividends > 0)
            Text(
              ReportWords.withDividends(book.money(dividends)),
              style: mutedSmall,
            ),
        ],
      ),
    ],
  );

  /// The key under the bar: 支出 with its [change] on last year in per
  /// cent, and 存下 the [keptShare] of the income.
  Widget _legend(int keptShare, int? change) => Wrap(
    alignment: WrapAlignment.spaceBetween,
    spacing: 12,
    runSpacing: 4,
    children: [
      // The change goes under 支出 when it does not fit beside it, as a
      // large book's does (R111-4).
      Wrap(
        spacing: Space.s2,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const LegendKey(AppColors.negative, Words.expense),
              const SizedBox(width: Space.s2),
              Text(
                book.money(expense),
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ],
          ),
          if (change != null)
            Text(
              '${change >= 0 ? '▲' : '▼'}${change.abs()}%',
              style: TextStyle(
                fontSize: TextSize.caption,
                fontWeight: FontWeight.w800,
                color: AppColors.ofSpendingChange(change),
              ),
            ),
        ],
      ),
      Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const LegendKey(AppColors.positive, ReportWords.kept),
          const SizedBox(width: Space.s2),
          Text(
            '$keptShare%',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ],
      ),
    ],
  );
}

/// The hero's bar: what was spent, then what was kept, as shares of the
/// income.
class _SpentBar extends StatelessWidget {
  const _SpentBar({required this.spentShare});

  /// How much of the income was spent, 0 to 1.
  final double spentShare;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(Radii.extraSmall),
    child: SizedBox(
      height: 10,
      child: Row(
        children: [
          if (spentShare > 0)
            Expanded(
              flex: (spentShare * 1000).round().clamp(1, 1000),
              child: ColoredBox(
                color: markOf(AppColors.negative),
                child: SizedBox.expand(),
              ),
            ),
          if (spentShare > 0 && spentShare < 1)
            const SizedBox(width: Space.half),
          if (spentShare < 1)
            Expanded(
              flex: ((1 - spentShare) * 1000).round().clamp(1, 1000),
              child: ColoredBox(
                color: markOf(AppColors.positive),
                child: SizedBox.expand(),
              ),
            ),
        ],
      ),
    ),
  );
}

/// A tinted block: a solid icon and a label over a figure and a line.
class ReportBlock extends StatelessWidget {
  const ReportBlock({
    super.key,
    required this.glyph,
    required this.color,
    required this.label,
    required this.value,
    required this.sub,
  });

  final Glyph glyph;
  final Color color;
  final String label;
  final String value;
  final String sub;

  /// What [value] is set in.
  static const _valueStyle = TextStyle(
    fontSize: TextSize.large,
    fontWeight: FontWeight.w800,
  );

  static const _padding = EdgeInsets.fromLTRB(
    Space.s4,
    Space.s4,
    Space.s3,
    Space.s4,
  );

  /// The [FigureFit] of a [CardGrid] of blocks whose values are
  /// [values]: one to a row when a value does not fit half the width, as
  /// a large book's nine digits on a small phone with large text, rather
  /// than shrunk below six tenths of its size (review 132).
  static FigureFit fitOf(List<String> values) =>
      FigureFit(values, _valueStyle, across: _padding.horizontal);

  @override
  Widget build(BuildContext context) {
    final ink = deepOf(color);
    return ColorCard(
      color: color,
      padding: _padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SquareIcon(glyph, color, size: IconTile.small),
              const SizedBox(width: Space.s2),
              Expanded(
                child: OneLine(
                  label,
                  style: TextStyle(
                    fontSize: TextSize.small,
                    fontWeight: FontWeight.w800,
                    color: ink,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.s2),
          OneLine(value, style: _valueStyle),
          if (sub.isNotEmpty)
            OneLine(
              sub,
              style: TextStyle(fontSize: TextSize.caption, color: ink),
            ),
        ],
      ),
    );
  }
}

/// A category as a block of the mosaic: its icon, name and share, what
/// it came to, and against last year's same stretch.
class CategoryBlock extends StatelessWidget {
  const CategoryBlock({
    super.key,
    required this.book,
    required this.category,
    required this.amount,
    required this.share,
    required this.change,
    required this.large,
    required this.onTap,
  });

  final ReportBook book;
  final ReportCategory category;
  final int amount;
  final int share;
  final int? change;
  final bool large;
  final VoidCallback? onTap;

  /// What a block's amount is set in, larger on the [large] one: the
  /// mosaic gives each block room for it.
  static TextStyle amountStyle({required bool large}) => TextStyle(
    fontSize: large ? TextSize.large : TextSize.title,
    fontWeight: FontWeight.w800,
  );

  /// The block's padding, which the mosaic reads too: an amount needs
  /// its width and this across.
  static const padding = EdgeInsets.all(Space.s2);

  @override
  Widget build(BuildContext context) {
    final color = shownColor(Color(category.color));
    final ink = deepOf(color);
    final change = this.change;
    return ColorCard(
      color: color,
      amount: 0.24,
      radius: Radii.large,
      onTap: onTap,
      label: '${category.name} $share%',
      spoken: [
        book.spoken(amount, sense: AmountSense.spending),
        if (change != null) ReportWords.changeOnLastYear(change),
      ].join('，'),
      padding: padding,
      child: LayoutBuilder(
        builder: (context, box) {
          final roomy = box.maxHeight > 70 && box.maxWidth > 70;
          final top = roomy || (change != null && box.maxHeight > 52);
          final iconSize = large ? 40.0 : 28.0;
          final changeStyle = TextStyle(
            fontSize: TextSize.caption,
            fontWeight: FontWeight.w800,
            color: change == null ? null : AppColors.ofSpendingChange(change),
          );
          final words = change != null && box.maxWidth > 60
              ? _changeWords(change)
              : null;
          final across = words == null
              ? 0.0
              : _unscaledWidth(context, words, changeStyle);
          // A change wider than the block itself is left out: drawn, it
          // would run past the block's edge (review 146 MED-2).
          final shown = across <= box.maxWidth ? words : null;
          // On a narrow block a large change (▲ 3824517%) does not fit
          // beside the icon: it goes on a line of its own under it, never
          // shrunk and never over the icon (R111-4).
          final beside =
              shown == null || (roomy ? iconSize : 0) + across <= box.maxWidth;
          final changeText = shown == null
              ? null
              : Text(
                  shown,
                  textScaler: TextScaler.noScaling,
                  style: changeStyle,
                );
          // A column, not a stack: the words at the foot shrink to the
          // room under the top row and never run into it.
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (top)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (roomy)
                      SquareIcon(book.glyphOf(category), color, size: iconSize),
                    const Spacer(),
                    if (beside && changeText != null) changeText,
                  ],
                ),
              if (top && !beside && changeText != null)
                Align(alignment: Alignment.centerRight, child: changeText),
              Expanded(
                child: Align(
                  alignment: Alignment.bottomLeft,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.bottomLeft,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${category.name} · $share%',
                          style: TextStyle(
                            fontSize: large ? TextSize.body : TextSize.caption,
                            fontWeight: FontWeight.w800,
                            color: ink,
                          ),
                        ),
                        Text(
                          book.money(amount),
                          style: amountStyle(large: large),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

/// A change on last year's same stretch as a block shows it: ▲ 12%.
String _changeWords(int change) =>
    '${change >= 0 ? '▲' : '▼'} ${change.abs()}%';

/// The width [words] take on one line in [style] at their own size, as
/// a block's change is drawn (it does not grow with the phone's text).
double _unscaledWidth(BuildContext context, String words, TextStyle style) {
  final painter = TextPainter(
    text: TextSpan(
      text: words,
      style: DefaultTextStyle.of(context).style.merge(style),
    ),
    textDirection: Directionality.of(context),
    maxLines: 1,
  )..layout();
  final width = painter.width;
  painter.dispose();
  return width;
}

/// A dashed rule across, for an average.
class DashesPainter extends CustomPainter {
  DashesPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 1;
    for (var x = 0.0; x < size.width; x += 7) {
      canvas.drawLine(Offset(x, 0), Offset(x + 4, 0), paint);
    }
  }

  @override
  bool shouldRepaint(DashesPainter old) => old.color != color;
}
