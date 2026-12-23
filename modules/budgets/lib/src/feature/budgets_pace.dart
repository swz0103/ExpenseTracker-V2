import 'package:flutter/material.dart';
import 'package:ledger_budgets/src/model/words.dart';

import 'package:design/sizes.dart';
import 'package:design/display/amount.dart';

import 'package:design/status_look.dart';
import 'package:design/words/status_words.dart';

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
    switch (book.reads.service.pace(spent, total, year, month)) {
      case PastPace(:final days, :final perDay, :final saved):
        final daily = book.money(perDay);
        final against = BudgetWords.savedOrOver(
          book.money(saved.abs()),
          saved: saved >= 0,
        );
        return CardGrid(gap: 10, fit: _Figure.fitOf([daily, against]), [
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
        ]);
      case final CurrentPace pace:
        final heading = pace.forecast;
        final over = pace.overBudget;
        final daily = book.money(pace.perDay);
        final end = heading == null ? '—' : book.money(heading);
        return CardGrid(gap: 10, fit: _Figure.fitOf([daily, end]), [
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
        ]);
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

/// A category's or tag's allowance as a square: a small ring of the share
/// used around its icon, 超支 or 快用完, its name, what is left or over,
/// and used against the allowance.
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
    color: AppColors.ink,
  );

  /// The square's figure: what is over, or 剩 and what is left.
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
    final figure = book.looks.figure(status);
    return status is BudgetOver
        ? book.money(figure)
        : '${StatusWords.left} ${book.money(figure)}';
  }

  /// Squares showing [figures] ([figureOf]): one to a row when they do
  /// not fit two to a row (D160). Across a square besides its figure: its
  /// padding and the ring.
  static FigureFit fitOf(List<String> figures) => FigureFit(
    figures,
    _style,
    across: _padding.horizontal + _Ring.size + Space.s2,
  );

  /// The square's padding, which [fitOf] reads too.
  static const _padding = EdgeInsets.fromLTRB(
    Space.s3,
    Space.s2,
    Space.s2,
    Space.s2,
  );

  @override
  Widget build(BuildContext context) {
    final tag = budget.tag != null;
    final category = tag ? null : book.reads.category(budget.category);
    final shade = category?.color;
    final color = shownColor(shade == null ? AppColors.accent : Color(shade));
    final glyph = tag ? Glyph.tag : book.glyphOf(category!.icon);
    final status = budgetStatus(
      spent: used,
      limit: limit,
      warningPercent: budget.warning,
    );
    final look = book.looks.statusLook(status);
    final share = barShare(used, limit);
    final ink = deepOf(color);
    // The badge is the one mark of 快用完 and 超支: the square keeps its
    // category's colour and the figure is written as it is.
    return ColorCard(
      color: color,
      amount: 0.18,
      onTap: onTap,
      // The figure in words, 金額已隱藏 while 隱藏金額 is on (R116-2).
      label:
          '${budget.category}，${book.looks.lead(status)} '
          '${book.spoken(book.looks.figure(status))}',
      padding: _padding,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              _Ring(share: share, tone: color, glyph: glyph),
              const SizedBox(width: Space.s2),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _name(
                      TextStyle(
                        fontSize: TextSize.body,
                        fontWeight: FontWeight.w800,
                        color: ink,
                      ),
                    ),
                    OneLine(
                      figureOf(book, budget, used: used, limit: limit),
                      style: _style,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.s1),
          _foot(context, status is BudgetWithin ? null : look),
        ],
      ),
    );
  }

  /// What is used of the limit, [alert] (超支 or 快用完) beside it when
  /// there is one; under it with large text.
  Widget _foot(BuildContext context, StatusLook? alert) {
    final amounts = OneLine(
      '${book.money(used)} / ${book.money(limit)}',
      style: mutedSmall,
    );
    if (alert == null) return amounts;
    final badge = StatusBadge(alert);
    return largeText(context)
        ? Wrap(spacing: Space.s1, children: [amounts, badge])
        : Row(
            children: [
              Expanded(child: amounts),
              const SizedBox(width: Space.s1),
              badge,
            ],
          );
  }

  /// The name on one line, a little smaller where it just does not fit; a
  /// long one on two rather than cut.
  Widget _name(TextStyle style) => budget.category.characters.length <= 8
      ? OneLine(budget.category, style: style)
      : WholeText(budget.category, lines: 2, style: style);
}

/// The ring of [share] used around a [BudgetLimit]'s [glyph].
class _Ring extends StatelessWidget {
  const _Ring({required this.share, required this.tone, required this.glyph});

  final double share;
  final Color tone;
  final Glyph glyph;

  static const size = 38.0;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: Stack(
      fit: StackFit.expand,
      children: [
        CircularProgressIndicator(
          value: share,
          semanticsLabel: ProgressWords.used,
          semanticsValue: ratioWholePercent(share),
          strokeWidth: 4,
          strokeCap: StrokeCap.round,
          color: markOf(tone),
          backgroundColor: trackOf(tone, 0.3),
        ),
        Center(child: GlyphIcon(glyph, size: 16, color: tone)),
      ],
    ),
  );
}
