import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:ledger_budgets/ledger_budgets.dart';

import 'package:design/display/amount.dart';

import '../../../../../design_system/display/status.dart';

import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:design/design_system.dart';

import '../../../../core/ledger/ledger.dart';
import '../../../../core/messages/amount_messages.dart' show usedShare;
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
/// holdings moved on the last close; the last only once something is
/// held. Three to a row at the usual text size, on small phones too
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
        final (budgetSum, budgetWords, budget) = _budgetTile();
        final (dueFigure, dueWords, due) = _dueTile();
        final market = _marketTile();
        // One under the other when a figure would be shrunk by more than
        // a tenth beside the other, as a large book's nine digits on a
        // small phone, at 100% too, rather than shrunk towards six tenths
        // of its size (review 132). Asked at every text size, as every
        // [FigureFit] is: 首頁, built again on every change, measures each
        // figure once ([wordsWidth] keeps it; review 140, R140-7).
        final two = CardRow(
          [budget, due],
          fit: FigureFit([budgetSum, dueFigure], _figureStyle, across: _across),
        );
        if (market == null) return two;
        final (marketFigure, marketWords, marketCard) = market;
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

  /// 預算 as on its own page, made small: what is left of the month's
  /// limit, what is spent of it, and a segment a day, the days gone
  /// filled. Every line stays on one line. Without a total budget, what
  /// the month has cost and 設定預算. With its figure.
  (String, List<_Words>, Widget) _budgetTile() {
    final (year, m) = month;
    final budgets = ledger.budgetSpending.budgetService;
    // What is spent, allowed and warned at, read once from the service
    // as 更多, the home widget and 預算管理 read it (review 159, R159-9);
    // the month's spending alone when no whole budget is set.
    final whole = budgets.wholeBudget(year, m);
    final spent = whole?.spent ?? ledger.reportService.expense(year, m);
    final (gone, days) = budgets.daysGone(year, m);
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
    return (
      figure,
      [(lead, true), if (status != null) (usedShare(used), false)],
      ColorCard(
        color: ToolColors.budgets,
        radius: Radii.largeIncreased,
        padding: _padding,
        onTap: () => nav.open(AppRoutes.budgets),
        label: '預算，$lead $figure',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _budgetHead(
              lead,
              status == null || status is BudgetWithin
                  ? null
                  : budgetLook(status),
            ),
            const SizedBox(height: Space.s2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                figure,
                style: _figureStyle.copyWith(color: AppColors.ink),
              ),
            ),
            const SizedBox(height: Space.s2),
            if (status == null)
              const OneLine('設定預算 ›', style: accentSmall)
            else
              _tenths(current ? (gone * 10 / days).ceil() : 10, current, used),
          ],
        ),
      ),
    );
  }

  /// The budget's icon and [title], such as 還能花, 本月超支 or 9 月花了,
  /// with the badge of [alert] (快用完 or 超支) when there is one.
  Widget _budgetHead(String title, StatusLook? alert) => Row(
    children: [
      Expanded(child: _head(Glyph.budget, title, ToolColors.budgets)),
      if (alert != null) StatusBadge(alert),
    ],
  );

  /// A card's small mark and [title] in [color]'s deep tint, as 首頁's
  /// three cards open.
  static Widget _head(Glyph glyph, String title, Color color) => Row(
    children: [
      GlyphIcon(glyph, size: _mark, tinted: false, color: deepOf(color)),
      const SizedBox(width: Space.s1),
      Expanded(
        child: OneLine(
          title,
          style: _titleStyle.copyWith(color: deepOf(color)),
        ),
      ),
    ],
  );

  /// Ten segments for the month, [passed] of them filled (the last one
  /// today's when [current]), and the share of the budget [used] at their
  /// end; under them when the share leaves the bar too little room, as
  /// far over a budget (R111-4).
  Widget _tenths(int passed, bool current, int used) => _BesideOrUnder(
    children: [
      DayBar(passed: passed, days: 10, today: current, height: 10),
      Text(usedShare(used), style: mutedCaption),
    ],
  );

  /// 下一筆扣款: the next item's amount, and under it its name and when it
  /// falls due (今天, 明天, N 天後); 已到期 N 筆 in red for those due and
  /// not yet booked. With its figure.
  (String, List<_Words>, Widget) _dueTile() {
    final due = ledger.recurringService.due;
    final items = [...due, ...ledger.recurringService.upcoming];
    final next = items.isEmpty ? null : items.first;
    final day = next == null ? null : ledger.recurringService.nextDate(next);
    final until = day?.difference(ledger.today).inDays;
    final (String figure, Color tone) = switch (next) {
      null => ('—', AppColors.ink),
      _ when due.isNotEmpty => (
        '已到期 ${countOf(due.length, CountUnit.entries)}',
        AppColors.negative,
      ),
      final item => (
        ledger.orDots(recurringAmount(ledger, item)),
        AppColors.ink,
      ),
    };
    final when = switch (until) {
      null => null,
      _ when due.isNotEmpty => null,
      0 => Words.today,
      1 => Words.tomorrow,
      final n => '${countOf(n, CountUnit.days)}後',
    };
    // The name and the day each on a line: a third of the page is too
    // narrow for both.
    final under = [next?.name ?? Words.noDue, ?when];
    return (
      figure,
      [(Words.nextDue, true), for (final line in under) (line, false)],
      ColorCard(
        color: ToolColors.recurring,
        radius: Radii.largeIncreased,
        padding: _padding,
        onTap: () => nav.open(AppRoutes.recurring),
        label: [Words.nextDue, figure, ...under].join('，'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _head(Glyph.cycleCalendar, Words.nextDue, ToolColors.recurring),
            const SizedBox(height: Space.s2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(figure, style: _figureStyle.copyWith(color: tone)),
            ),
            const SizedBox(height: Space.half),
            for (final line in under) OneLine(line, style: _underStyle),
          ],
        ),
      ),
    );
  }

  /// The line under a card's figure.
  static const _underStyle = TextStyle(
    fontSize: TextSize.caption,
    fontWeight: FontWeight.w700,
  );

  /// 投資今日: how the holdings moved on the last close, in the market's
  /// colours with ▲▼, and under it the share and the day of the close;
  /// none before the first trade. Hidden amounts hide the way it moved
  /// too, as on 投資行情 (R136-4). With its figure.
  (String, List<_Words>, Widget)? _marketTile() {
    if (ledger.holdings.held.isEmpty) return null;
    final change = ledger.holdings.dayChange;
    final before = ledger.holdings.marketValue - change;
    final hidden = ledger.amounts.hidden;
    final quoted = ledger.marketData.quotedOn;
    final figure = quoted == null ? '—' : ledger.orDots(marketMove(change));
    final under = quoted == null
        ? const ['尚無收盤價']
        : [marketShare(change, before, hidden: hidden), formatMd(quoted)];
    return (
      figure,
      [(Words.marketToday, true), for (final line in under) (line, false)],
      ColorCard(
        color: ToolColors.investments,
        radius: Radii.largeIncreased,
        padding: _padding,
        onTap: () => nav.open(AppRoutes.investments),
        label: quoted == null
            ? '${Words.marketToday}，尚無收盤價'
            : '${Words.marketToday}，${ledger.spoken(change, sense: AmountSense.market)}，'
                  '${marketDayMove(change, before, hidden: hidden)}，${formatMd(quoted)} 收盤',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _head(Glyph.investment, Words.marketToday, ToolColors.investments),
            const SizedBox(height: Space.s2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                figure,
                style: _figureStyle.copyWith(
                  // The dots hide which way the book moved (R136-4).
                  color: hidden || quoted == null
                      ? AppColors.ink
                      : AppColors.ofMarket(change),
                ),
              ),
            ),
            const SizedBox(height: Space.half),
            for (final line in under) OneLine(line, style: _underStyle),
          ],
        ),
      ),
    );
  }
}

/// A bar and the words that end it: the words at their own width on the
/// bar's right, the bar taking the rest, while that leaves the bar at
/// least [_leastBar]; else the bar across and the words under its end.
/// Unlike a [LayoutBuilder] it can say how tall it is for a width, as
/// the cards it sits in, side by side and as tall as each other, ask.
/// Words on a card, and whether they are its title.
typedef _Words = (String, bool);

class _BesideOrUnder extends MultiChildRenderObjectWidget {
  const _BesideOrUnder({required super.children})
    : assert(children.length == 2);

  @override
  RenderObject createRenderObject(BuildContext context) =>
      _RenderBesideOrUnder();
}

/// The least width the budget's ten segments are drawn in beside its
/// share: two pixels apart, each still a segment.
const _leastBar = 60.0;

class _BesideOrUnderData extends ContainerBoxParentData<RenderBox> {}

class _RenderBesideOrUnder extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _BesideOrUnderData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _BesideOrUnderData> {
  RenderBox get _bar => firstChild!;
  RenderBox get _words => lastChild!;

  double get _wordsWidth => _words.getMaxIntrinsicWidth(double.infinity);

  bool _beside(double width) => width - Space.s2 - _wordsWidth >= _leastBar;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _BesideOrUnderData) {
      child.parentData = _BesideOrUnderData();
    }
  }

  @override
  double computeMinIntrinsicWidth(double height) =>
      _leastBar + Space.s2 + _wordsWidth;

  @override
  double computeMaxIntrinsicWidth(double height) =>
      _bar.getMaxIntrinsicWidth(height) + Space.s2 + _wordsWidth;

  double _height(double width, double Function(RenderBox, double) of) {
    if (!_beside(width)) {
      return of(_bar, width) + Space.s1 + of(_words, width);
    }
    final words = _wordsWidth;
    return math.max(of(_bar, width - Space.s2 - words), of(_words, words));
  }

  @override
  double computeMinIntrinsicHeight(double width) =>
      _height(width, (c, w) => c.getMinIntrinsicHeight(w));

  @override
  double computeMaxIntrinsicHeight(double width) =>
      _height(width, (c, w) => c.getMaxIntrinsicHeight(w));

  @override
  Size computeDryLayout(covariant BoxConstraints constraints) {
    final width = constraints.maxWidth;
    return constraints.constrain(
      Size(
        width,
        _height(
          width,
          (c, w) => c.getDryLayout(BoxConstraints(maxWidth: w)).height,
        ),
      ),
    );
  }

  @override
  void performLayout() {
    final width = constraints.maxWidth;
    final words = math.min(_wordsWidth, width);
    final barData = _bar.parentData! as _BesideOrUnderData;
    final wordsData = _words.parentData! as _BesideOrUnderData;
    if (_beside(width)) {
      final barWidth = width - Space.s2 - words;
      _bar.layout(
        BoxConstraints.tightFor(width: barWidth),
        parentUsesSize: true,
      );
      _words.layout(BoxConstraints(maxWidth: width), parentUsesSize: true);
      final height = math.max(_bar.size.height, _words.size.height);
      barData.offset = Offset(0, (height - _bar.size.height) / 2);
      wordsData.offset = Offset(
        width - _words.size.width,
        (height - _words.size.height) / 2,
      );
      size = constraints.constrain(Size(width, height));
      return;
    }
    _bar.layout(BoxConstraints.tightFor(width: width), parentUsesSize: true);
    _words.layout(BoxConstraints(maxWidth: width), parentUsesSize: true);
    barData.offset = Offset.zero;
    wordsData.offset = Offset(
      width - _words.size.width,
      _bar.size.height + Space.s1,
    );
    size = constraints.constrain(
      Size(width, _bar.size.height + Space.s1 + _words.size.height),
    );
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}
