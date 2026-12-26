import 'package:flutter/material.dart';
import 'package:ledger_budgets/src/model/words.dart';

import 'package:design/sizes.dart';
import 'package:design/display/amount.dart';

import 'package:design/glyphs.dart';

import 'package:design/theme.dart';
import 'package:design/design_system.dart';

import '../calc/budget_service.dart';
import '../calc/budget_status.dart';

import 'package:ledger_entries/model/budget.dart';

import 'budgets_book.dart';

import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/words/progress_words.dart';

/// Two white cards: what can be spent a day and where the month is
/// heading; for a past month, what was spent a day and against the
/// budget.
class BudgetPaceCard extends StatelessWidget {
  const BudgetPaceCard({
    super.key,
    required this.book,
    required this.year,
    required this.month,
    required this.spent,
    required this.total,
  });

  final BudgetsBook book;
  final int year;
  final int month;
  final int spent;
  final int total;

  @override
  Widget build(BuildContext context) {
    // Half a row is too narrow for the words beside the icon once large.
    final across = largeText(context) ? 1 : 2;
    switch (book.reads.service.pace(spent, total, year, month)) {
      case PastPace(:final days, :final perDay, :final saved):
        final daily = book.money(perDay);
        final against = BudgetWords.savedOrOver(
          book.money(saved.abs()),
          saved: saved >= 0,
        );
        return CardGrid(
          gap: 10,
          columns: across,
          fit: _Figure.fitOf([daily, against]),
          [
            _Figure(
              glyph: Glyph.cash,
              color: AppColors.positive,
              label: BudgetWords.averagePerDay,
              value: daily,
              sub: BudgetWords.monthDays(month, countOf(days, CountUnit.days)),
            ),
            _Figure(
              glyph: Glyph.calendar,
              color: AppColors.accent,
              label: BudgetWords.againstBudget,
              value: against,
              valueColor: saved >= 0 ? AppColors.accent : AppColors.negative,
              sub: BudgetWords.usedPercent(wholePercent(spent, total)),
            ),
          ],
        );
      case final CurrentPace pace:
        final heading = pace.forecast;
        final over = pace.overBudget;
        final daily = book.money(pace.perDay);
        final end = heading == null ? '—' : book.money(heading);
        return CardGrid(
          gap: 10,
          columns: across,
          fit: _Figure.fitOf([daily, end]),
          [
            _Figure(
              glyph: Glyph.cash,
              color: AppColors.positive,
              label: BudgetWords.perDayLeft,
              value: daily,
              sub: BudgetWords.daysLeft(countOf(pace.daysLeft, CountUnit.days)),
            ),
            _Figure(
              glyph: Glyph.calendar,
              color: over ? AppColors.negative : AppColors.accent,
              label: BudgetWords.monthEnd,
              value: end,
              valueColor: over ? AppColors.negative : null,
              sub: heading == null
                  ? BudgetWords.forecastFrom(BudgetService.forecastFrom)
                  : over
                  ? BudgetWords.willOver(book.money(heading - total))
                  : BudgetWords.aboutLeft(book.money(total - heading)),
            ),
          ],
        );
    }
  }
}

/// A white card with a solid icon, a label, a figure and a line.
class _Figure extends StatelessWidget {
  const _Figure({
    required this.glyph,
    required this.color,
    required this.label,
    required this.value,
    required this.sub,
    this.valueColor,
  });

  final Glyph glyph;
  final Color color;
  final String label;
  final String value;
  final String sub;
  final Color? valueColor;

  /// What the figure is set in.
  static const _style = TextStyle(
    fontSize: TextSize.heading,
    fontWeight: FontWeight.w800,
  );

  /// Cards showing [figures]: one to a row when they do not fit (D160).
  /// Across a card besides its figure: its padding, the icon and the gap.
  static FigureFit fitOf(List<String> figures) => FigureFit(
    figures,
    _style,
    across: _padding.horizontal + IconTile.row + _iconGap,
  );

  /// The card's padding, which [fitOf] reads too.
  static const _padding = EdgeInsets.fromLTRB(
    Space.s2,
    Space.s2,
    Space.s2,
    Space.s2,
  );

  /// The gap between the icon and the words.
  static const _iconGap = Space.s2;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: _padding,
      decoration: BoxDecoration(
        color: AppColors.group,
        borderRadius: BorderRadius.circular(Radii.large),
      ),
      child: Row(
        children: [
          SquareIcon(glyph, color, size: IconTile.row),
          const SizedBox(width: _iconGap),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                OneLine(
                  label,
                  style: const TextStyle(
                    fontSize: TextSize.small,
                    fontWeight: FontWeight.w700,
                    color: AppColors.muted,
                  ),
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    value,
                    style: _style.copyWith(color: valueColor ?? color),
                  ),
                ),
                OneLine(sub, style: mutedSmall),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A category's or tag's allowance: a ring of the share used around its
/// icon, on the page itself, with its name and what is left or over under
/// it. The ring turns gold as it is nearly used up and red once it is
/// over; what is used of the allowance is told on its own panel.
class BudgetLimit extends StatelessWidget {
  const BudgetLimit({
    super.key,
    required this.book,
    required this.budget,
    required this.used,
    required this.limit,
    required this.onTap,
  });

  final BudgetsBook book;
  final Budget budget;
  final int used;
  final int limit;
  final VoidCallback onTap;

  /// What the figure is set in.
  static const _style = TextStyle(
    fontSize: TextSize.heading,
    fontWeight: FontWeight.w800,
    height: 1.2,
  );

  static const _name = TextStyle(
    fontSize: TextSize.small,
    fontWeight: FontWeight.w700,
    color: AppColors.ink,
  );

  /// The figure: 剩 and what is left, or 超支 and how much.
  static String figureOf(
    BudgetsBook book,
    Budget budget, {
    required int used,
    required int limit,
  }) {
    final status = budgetStatus(
      spent: used,
      limit: limit,
      warningPercent: budget.warning,
    );
    return '${book.looks.lead(status)} '
        '${book.money(book.looks.figure(status))}';
  }

  /// Rings over [figures] ([figureOf]): fewer to a row when they do not
  /// fit (D160).
  static FigureFit fitOf(List<String> figures) =>
      FigureFit(figures, _style, across: 0);

  @override
  Widget build(BuildContext context) {
    final tag = budget.tag != null;
    final category = tag ? null : book.reads.category(budget.category);
    final shade = category?.color;
    final color = shownColor(shade == null ? AppColors.accent : Color(shade));
    final status = budgetStatus(
      spent: used,
      limit: limit,
      warningPercent: budget.warning,
    );
    final look = book.looks.statusLook(status);
    return LimitCell(
      onTap: onTap,
      // The figure in words, 金額已隱藏 while 隱藏金額 is on (R116-2); the
      // gold said as 快用完.
      label: [
        budget.category,
        if (status is BudgetNear) look.words,
        '${book.looks.lead(status)} '
            '${book.spoken(book.looks.figure(status))}',
      ].join('，'),
      mark: _Ring(
        share: barShare(used, limit),
        tone: color,
        mark: look.alerts ? look.color : markOf(color),
        glyph: tag ? Glyph.tag : book.glyphOf(category!.icon),
      ),
      name: _named,
      figure: _figure(context, status),
    );
  }

  /// A small 剩 or 超支 before the amount, on every ring alike: the amount
  /// is what is read at a glance. One line of [figureOf] with large text,
  /// which breaks between the two.
  Widget _figure(BuildContext context, BudgetStatus status) {
    final over = status is BudgetOver;
    final style = _style.copyWith(
      color: over ? AppColors.danger : AppColors.ink,
    );
    if (largeText(context)) {
      return OneLine(
        figureOf(book, budget, used: used, limit: limit),
        style: style,
        textAlign: TextAlign.center,
        alignment: Alignment.center,
      );
    }
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Text(
          book.looks.lead(status),
          style: TextStyle(
            fontSize: TextSize.caption,
            fontWeight: over ? FontWeight.w700 : FontWeight.w500,
            color: over ? AppColors.danger : AppColors.muted,
          ),
        ),
        const SizedBox(width: Space.s1),
        Flexible(
          child: OneLine(book.money(book.looks.figure(status)), style: style),
        ),
      ],
    );
  }

  /// The name on one line, a little smaller where it just does not fit; a
  /// long one on two rather than cut.
  Widget get _named => budget.category.characters.length <= 8
      ? OneLine(
          budget.category,
          style: _name,
          textAlign: TextAlign.center,
          alignment: Alignment.center,
        )
      : WholeText(
          budget.category,
          lines: 2,
          style: _name,
          textAlign: TextAlign.center,
        );
}

/// One place among the allowances: a round [mark], the [name] and, for one
/// set already, the [figure] under it. All of it is pressed.
class LimitCell extends StatelessWidget {
  const LimitCell({
    super.key,
    required this.label,
    required this.onTap,
    required this.mark,
    required this.name,
    this.figure,
  });

  final String label;
  final VoidCallback onTap;
  final Widget mark;
  final Widget name;
  final Widget? figure;

  /// How wide the round mark is, before large text.
  static const markSize = 72.0;

  @override
  Widget build(BuildContext context) => Pressable(
    child: TapArea(
      label: label,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.s2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: SizedBox.square(
                dimension: markSize * iconGrowth(context),
                child: mark,
              ),
            ),
            const SizedBox(height: Space.s2),
            name,
            ?figure,
          ],
        ),
      ),
    ),
  );
}

/// The ring of [share] used around a [BudgetLimit]'s [glyph], in [mark];
/// the disc in it takes the category's own [tone].
class _Ring extends StatelessWidget {
  const _Ring({
    required this.share,
    required this.tone,
    required this.mark,
    required this.glyph,
  });

  final double share;
  final Color tone;
  final Color mark;
  final Glyph glyph;

  static const _stroke = 6.0;

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      Padding(
        padding: const EdgeInsets.all(_stroke + 5),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: tintOf(tone, 0.18),
            shape: BoxShape.circle,
          ),
        ),
      ),
      CircularProgressIndicator(
        value: share,
        semanticsLabel: ProgressWords.used,
        semanticsValue: ratioWholePercent(share),
        strokeWidth: _stroke,
        strokeAlign: CircularProgressIndicator.strokeAlignInside,
        strokeCap: StrokeCap.round,
        color: mark,
        backgroundColor: trackOf(tone, 0.26),
      ),
      Center(child: GlyphIcon(glyph, size: 26, color: deepOf(tone))),
    ],
  );
}
