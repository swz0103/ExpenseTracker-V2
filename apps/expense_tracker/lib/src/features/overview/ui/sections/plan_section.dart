import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:ledger_budgets/ledger_budgets.dart';

import 'package:design/display/amount.dart';

import '../../../../../design_system/display/status.dart';

import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:design/design_system.dart';

import '../../../../core/ledger/ledger.dart';
import '../../../../core/messages/amount_messages.dart'
    show percentShown, usedShare;
import '../../../../core/messages/market_messages.dart';
import '../../../../core/widgets/entry_tile.dart';
import '../../../../core/navigation/nav.dart';
import '../../../../core/widgets/shown_amounts.dart';

import 'package:design/spacing.dart';
import 'package:design/shape.dart';
import 'package:design/words/words.dart';
import 'package:design/display/date.dart';

/// 還能花, 下一筆扣款 and 投資今日 side by side (首頁, 2026-12-20): what is
/// left of the month's limit, the next item to fall due, and how the
/// holdings moved on the last close. Three to a row at the usual text size, on small phones too
/// (2026-12-22), a long figure a little smaller; only with larger text,
/// or a figure that would shrink under seven tenths, the first two side
/// by side, or one under the other, and 投資今日 across under them.
class PlanSection extends StatelessWidget {
  const PlanSection({
    super.key,
    required this.ledger,
    required this.nav,
    required this.month,
  });

  final Ledger ledger;
  final Nav nav;
  final (int, int) month;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      // Only what it shows: a change elsewhere leaves it as it is.
      listenable: ledger.watch(const {
        Topic.budgets,
        Topic.recurring,
        Topic.entries,
        // 下一筆扣款 reads the account's currency.
        Topic.accounts,
        Topic.market,
      }),
      builder: (context, _) {
        final (budgetSum, budgetWords, budget) = _budgetTile(context);
        final (dueFigure, dueWords, due) = _dueTile(context);
        final (marketFigure, marketWords, marketCard) = _marketTile(context);
        // One under the other when a figure would be shrunk by more than
        // a tenth beside the other, as a large book's nine digits on a
        // small phone, at 100% too, rather than shrunk towards six tenths
        // of its size. Asked at every text size, as every
        // [FigureFit] is: 首頁, built again on every change, measures each
        // figure once ([wordsWidth] keeps it).
        final two = CardRow(
          [budget, due],
          fit: FigureFit([budgetSum, dueFigure], _figureStyle, across: _across),
        );
        final three = FigureFit(
          [budgetSum, dueFigure, marketFigure],
          _figureStyle,
          across: _across,
        );
        // With larger text three across only when each figure fits, and
        // each card's title and the lines under its figure stay whole: at
        // 130% on 320 dp a third is too narrow for 已用 73% or a name.
        final words = [...budgetWords, ...dueWords, ...marketWords];
        return LayoutBuilder(
          builder: (context, box) {
            final third = (box.maxWidth - Space.s2 * 2) / 3;
            final fits = textGrowth(context) <= _usualText
                ? three.within(context, third, scale: _leastFigure)
                : three.within(context, third) &&
                      _widest(context, words) <= third - _across;
            return fits
                ? CardRow([budget, due, marketCard])
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      two,
                      CardRow([marketCard]),
                    ],
                  );
          },
        );
      },
    );
  }

  /// What the figure of each card is set in, without its colour.
  static const _figureStyle = TextStyle(
    fontSize: TextSize.heading,
    fontWeight: FontWeight.w800,
    height: 1.15,
  );

  static const _padding = EdgeInsets.symmetric(
    horizontal: Space.s2 + Space.half,
    vertical: Space.s3,
  );

  /// Up to this text size the three stand in one row, their figures drawn
  /// no smaller than [_leastFigure] of their size.
  static const _usualText = 1.15;
  static const _leastFigure = 0.7;

  /// What a card takes across besides its figure.
  static final _across = _padding.horizontal;

  /// The widest of [words] as drawn on a card, each a title (its mark
  /// before it) or a line under a figure.
  static double _widest(BuildContext context, List<_Words> words) {
    var widest = 0.0;
    for (final (text, title) in words) {
      final painter = TextPainter(
        text: TextSpan(
          text: text,
          style: DefaultTextStyle.of(context).style
              .merge(title ? _titleStyle : _underStyle),
        ),
        textScaler: TextScaler.linear(textGrowth(context)),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout();
      final mark = title ? _mark + Space.s1 : 0.0;
      widest = math.max(widest, painter.width + mark);
      painter.dispose();
    }
    return widest;
  }

  /// A card's title, before its colour.
  static const _titleStyle = TextStyle(
    fontSize: TextSize.small,
    fontWeight: FontWeight.w800,
  );

  /// The size of the mark before a card's title.
  static const _mark = 14.0;

  /// 預算 made small: what is left of the month's limit, ten segments
  /// filled as far as the share used, and that share; 快用完 with the
  /// share in its colour near the limit, the figure in red past it.
  /// Without a total budget, what the month has cost and 設定預算. With
  /// its figure.
  (String, List<_Words>, Widget) _budgetTile(BuildContext context) {
    final (year, m) = month;
    final budgets = ledger.budgetSpending.budgetService;
    // What is spent, allowed and warned at, read once from the service
    // as 更多, the home widget and 預算管理 read it;
    // the month's spending alone when no whole budget is set.
    final whole = budgets.wholeBudget(year, m);
    final spent = whole?.spent ?? ledger.reportService.expense(year, m);
    final today = ledger.today;
    final current = today.year == year && today.month == m;
    // 本月 only when the month shown is this month.
    final shown = monthWord(year, m, today: today);
    final status = whole == null
        ? null
        : budgetStatus(
            spent: whole.spent,
            limit: whole.allowed,
            warningPercent: whole.warning,
          );
    // This month's limit not yet spent reads 還能花 (2026-12-20).
    final lead = switch (status) {
      BudgetWithin() || BudgetNear() when current => Words.canSpend,
      final s? => '$shown${budgetLead(s)}',
      null => '$shown花了',
    };
    final used = whole == null ? 0 : percent(whole.spent, whole.allowed);
    final figure = ledger.money(status == null ? spent : budgetFigure(status));
    final look = status == null ? null : budgetLook(status);
    // A badge beside the title would push it off a third of the page:
    // the line under the figure says it, in the badge's colour.
    final share = switch (status) {
      null => _setBudget,
      BudgetNear() => '${budgetLook(status).words} · ${percentShown(used)}',
      _ => usedShare(used),
    };
    final alert = look != null && look.alerts ? look.color : null;
    return (
      figure,
      [(lead, true), (share, false)],
      _card(
        context,
        color: ToolColors.budgets,
        onTap: () => nav.open(AppRoutes.budgets),
        label: ['預算', '$lead $figure', if (status != null) share].join('，'),
        glyph: Glyph.budget,
        title: lead,
        figure: figure,
        tone: status is BudgetOver ? AppColors.negative : AppColors.ink,
        under: [
          if (status == null)
            _line(context, share, accentSmall)
          else ...[
            _usedBar(context, used, alert ?? AppColors.accent),
            _line(
              context,
              share,
              alert == null
                  ? mutedCaption
                  : _underStyle.copyWith(color: deepOf(alert)),
            ),
          ],
        ],
      ),
    );
  }

  /// 下一筆扣款: the next item's amount, and under it its name and when it
  /// falls due (今天, 明天, N 天後); 已到期 N 筆 in red for those due and
  /// not yet booked. With its figure.
  (String, List<_Words>, Widget) _dueTile(BuildContext context) {
    final due = ledger.recurringService.due;
    final items = [...due, ...ledger.recurringService.upcoming];
    final next = items.isEmpty ? null : items.first;
    final day = next == null ? null : ledger.recurringService.nextDate(next);
    final until = day?.difference(ledger.today).inDays;
    final figure = next == null
        ? '—'
        : ledger.orDots(recurringAmount(ledger, next));
    final when = switch (until) {
      null => null,
      _ when due.isNotEmpty => '已到期 ${countOf(due.length, CountUnit.entries)}',
      0 => Words.today,
      1 => Words.tomorrow,
      final n => '${countOf(n, CountUnit.days)}後',
    };
    // The name and the day each on a line: a third of the page is too
    // narrow for both.
    final name = next?.name ?? Words.noDue;
    return (
      figure,
      [(Words.nextDue, true), (name, false), if (when != null) (when, false)],
      _card(
        context,
        color: ToolColors.recurring,
        onTap: () => nav.open(AppRoutes.recurring),
        label: [Words.nextDue, figure, name, ?when].join('，'),
        glyph: Glyph.cycleCalendar,
        title: Words.nextDue,
        figure: figure,
        under: [
          _line(context, name, _underStyle),
          if (when != null)
            _line(
              context,
              when,
              due.isEmpty
                  ? mutedCaption
                  : _underStyle.copyWith(color: AppColors.negative),
            ),
        ],
      ),
    );
  }

  /// 投資今日: how the holdings moved on the last close, in the market's
  /// colours with ▲▼, and under it the share and the day of the close, or,
  /// in the day's place, how many stocks are not in it yet; that
  /// there are none yet before the first trade, as the three stay three
  /// (2026-12-25). Hidden amounts hide the way it moved too, as on 投資行情.
  /// With its figure.
  (String, List<_Words>, Widget) _marketTile(BuildContext context) {
    final change = ledger.holdings.dayChange;
    final before = ledger.holdings.worthBeforeDay;
    final hidden = ledger.amounts.hidden;
    final none = ledger.holdings.held.isEmpty;
    final quoted = none ? null : ledger.marketData.quotedOn;
    final late = none ? 0 : ledger.holdings.lateCloses;
    // No holding has a close of the day: no figure, not a move of zero.
    final known = quoted != null && before != 0;
    final figure = known ? ledger.orDots(marketMove(change)) : '—';
    final closed = quoted == null ? null : '${formatMd(quoted)} 收盤';
    final waiting = late == 0
        ? null
        : Words.closesLate(countOf(late, CountUnit.stocks));
    final (share, day) = switch (closed) {
      null => (none ? '尚無持股' : '尚無收盤價', null),
      _ when !known => (closed, waiting),
      _ => (percentSize(change, before), waiting ?? closed),
    };
    return (
      figure,
      [
        (Words.marketToday, true),
        (share, false),
        if (day != null) (day, false),
      ],
      _card(
        context,
        color: ToolColors.investments,
        onTap: () => nav.open(AppRoutes.investments),
        label: [
          Words.marketToday,
          if (known) ...[
            ledger.spoken(change, sense: AmountSense.market),
            marketDayMove(change, before, hidden: hidden),
          ],
          closed ?? share,
          ?waiting,
        ].join('，'),
        glyph: Glyph.investment,
        title: Words.marketToday,
        figure: figure,
        // The dots hide which way the book moved.
        tone: hidden || !known ? AppColors.ink : AppColors.ofMarket(change),
        under: [
          _line(context, share, _underStyle),
          if (day != null) _line(context, day, mutedCaption),
        ],
      ),
    );
  }

  static const _setBudget = '${BudgetWords.setBudget} ›';

  /// One of the three cards, all laid out alike so they read across: the
  /// mark and [title], the [figure] in [tone], and the lines [under] it,
  /// each row as tall on one card as on the next.
  Widget _card(
    BuildContext context, {
    required Color color,
    required VoidCallback onTap,
    required String label,
    required Glyph glyph,
    required String title,
    required String figure,
    required List<Widget> under,
    Color tone = AppColors.ink,
  }) => ColorCard(
    color: color,
    radius: Radii.largeIncreased,
    padding: _padding,
    onTap: onTap,
    label: label,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            // A third of a crowded page is the title's alone.
            if (!crowdedPage(context)) ...[
              GlyphIcon(
                glyph,
                size: _mark,
                tinted: false,
                color: deepOf(color),
              ),
              const SizedBox(width: Space.s1),
            ],
            Expanded(
              child: _line(
                context,
                title,
                _titleStyle.copyWith(color: deepOf(color)),
              ),
            ),
          ],
        ),
        const SizedBox(height: Space.s1),
        _figure(
          context,
          figure,
          _figureStyle.copyWith(color: wordsOver(tintOf(color), tone)),
        ),
        const SizedBox(height: Space.s1),
        ...under,
      ],
    ),
  );

  /// A card's figure on one line, drawn smaller when its card is too
  /// narrow, but its row as tall as beside it: a ▲ before it smaller than
  /// its digits, so they start near the edge and stand on the same line as
  /// the figures of the other cards.
  static Widget _figure(BuildContext context, String figure, TextStyle style) {
    final arrow = figure.startsWith(RegExp('[▲▼]')) ? 1 : 0;
    return SizedBox(
      height: textGrowth(context) * style.fontSize! * _figureHeight,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Text.rich(
          TextSpan(
            children: [
              if (arrow > 0)
                TextSpan(
                  text: figure.substring(0, arrow),
                  style: const TextStyle(fontSize: TextSize.caption),
                ),
              TextSpan(text: figure.substring(arrow)),
            ],
          ),
          style: style,
          strutStyle: _strut(context, style, _figureHeight),
        ),
      ),
    );
  }

  static const _figureHeight = 1.3;

  /// Ten segments as far filled as [used], a percent of the budget: one
  /// once anything is spent, all ten only when all of it is. As tall as a
  /// line of words, so what stands under it lines up with the next card.
  static Widget _usedBar(BuildContext context, int used, Color color) =>
      SizedBox(
        height: textGrowth(context) * TextSize.caption * _lineHeight,
        child: Center(
          child: DayBar(
            passed: switch (used) {
              <= 0 => 0,
              >= 100 => 10,
              _ => (used / 10).round().clamp(1, 9),
            },
            days: 10,
            today: false,
            color: color,
            height: 8,
          ),
        ),
      );

  /// Words on one line, as tall whatever is in them and however far they
  /// are shrunk: 明天, Netflix and 10/2 are drawn from different fonts,
  /// whose lines are not.
  static Widget _line(BuildContext context, String words, TextStyle style) =>
      ConstrainedBox(
        constraints: BoxConstraints(
          minHeight: textGrowth(context) * style.fontSize! * _lineHeight,
        ),
        child: Align(
          alignment: Alignment.centerLeft,
          heightFactor: 1,
          child: OneLine(
            words,
            style: style,
            strutStyle: _strut(context, style, _lineHeight),
          ),
        ),
      );

  /// Holds a line set in [style] to [height] times its size, whichever
  /// font its words come from.
  static StrutStyle _strut(
    BuildContext context,
    TextStyle style,
    double height,
  ) {
    final base = DefaultTextStyle.of(context).style;
    return StrutStyle(
      fontFamily: base.fontFamily,
      fontFamilyFallback: base.fontFamilyFallback,
      fontSize: style.fontSize,
      height: height,
      leadingDistribution: TextLeadingDistribution.even,
      forceStrutHeight: true,
    );
  }

  static const _lineHeight = 1.4;

  /// The first line under a card's figure; what stands under that is
  /// quieter, [mutedCaption].
  static const _underStyle = TextStyle(
    fontSize: TextSize.caption,
    fontWeight: FontWeight.w700,
  );
}

/// Words on a card, and whether they are its title.
typedef _Words = (String, bool);
