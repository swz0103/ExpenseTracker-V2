import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:ledger_budgets/ledger_budgets.dart';

import 'package:design/sizes.dart';
import 'package:design/display/amount.dart';

import '../../../../../design_system/display/status.dart';

import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:design/design_system.dart';

import '../../../../core/ledger/ledger.dart';
import '../../../../core/messages/amount_messages.dart' show usedShare;
import '../../../../core/widgets/entry_tile.dart';
import '../../../../core/navigation/nav.dart';
import '../../../../core/widgets/shown_amounts.dart';

import 'package:design/spacing.dart';
import 'package:design/shape.dart';
import 'package:design/words/words.dart';
import 'package:design/display/date.dart';

/// 預算 and 即將扣款 side by side: what is left of the month's limit, and
/// what falls due.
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
        // 即將扣款 reads the account's currency.
        Topic.accounts,
      }),
      builder: (context, _) {
        final (budgetSum, budget) = _budgetTile();
        final (dueFigure, due) = _dueTile();
        // One under the other when a figure would be shrunk by more than
        // a tenth beside the other, as a large book's nine digits on a
        // small phone, at 100% too, rather than shrunk towards six tenths
        // of its size (review 132). Asked at every text size, as every
        // [FigureFit] is: 總覽, built again on every change, measures each
        // figure once ([wordsWidth] keeps it; review 140, R140-7).
        return CardRow(
          [budget, due],
          fit: FigureFit([budgetSum, dueFigure], _figureStyle, across: _across),
        );
      },
    );
  }

  /// What the figure of each card is set in, without its colour.
  static const _figureStyle = TextStyle(
    fontSize: TextSize.large,
    fontWeight: FontWeight.w800,
    height: 1.15,
  );

  static const _padding = EdgeInsets.fromLTRB(
    Space.s4,
    Space.s3,
    Space.s4,
    Space.s3,
  );

  /// What a card takes across besides its figure.
  static final _across = _padding.horizontal;

  /// 預算 as on its own page, made small: what is left of the month's
  /// limit, what is spent of it, and a segment a day, the days gone
  /// filled. Every line stays on one line. Without a total budget, what
  /// the month has cost and 設定預算. With its figure.
  (String, Widget) _budgetTile() {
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
    final used = whole == null ? 0 : percent(whole.spent, whole.allowed);
    final figure = ledger.money(status == null ? spent : budgetFigure(status));
    return (
      figure,
      ColorCard(
        color: ToolColors.budgets,
        radius: Radii.largeIncreased,
        padding: _padding,
        onTap: () => nav.open(AppRoutes.budgets),
        label: status == null
            ? '預算，$shown花了 ${ledger.money(spent)}'
            : '預算，$shown${budgetLead(status)} ${ledger.money(budgetFigure(status))}',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _budgetHead(
              status == null ? '$shown花了' : '$shown${budgetLead(status)}',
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

  /// The budget's icon and [title], such as 本月剩, 本月超支 or 9 月花了,
  /// with the badge of [alert] (快用完 or 超支) when there is one.
  Widget _budgetHead(String title, StatusLook? alert) => Row(
    children: [
      const SquareIcon(Glyph.budget, ToolColors.budgets, size: IconTile.inline),
      const SizedBox(width: Space.s2),
      Expanded(
        child: OneLine(
          title,
          style: TextStyle(
            fontSize: TextSize.small,
            fontWeight: FontWeight.w800,
            color: deepOf(ToolColors.budgets),
          ),
        ),
      ),
      if (alert != null) StatusBadge(alert),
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

  /// 即將扣款 as a countdown: how many days until the next item falls
  /// due (今天, or 已到期 in red for one not yet booked), and under it
  /// that item's name and amount; nothing more. With its figure.
  (String, Widget) _dueTile() {
    final due = ledger.recurringService.due;
    final items = [...due, ...ledger.recurringService.upcoming];
    final next = items.isEmpty ? null : items.first;
    final day = next == null ? null : ledger.recurringService.nextDate(next);
    final today = ledger.today;
    final until = day?.difference(today).inDays;
    final (String figure, Color tone) = switch (until) {
      null => ('—', AppColors.ink),
      _ when due.isNotEmpty => (
        '已到期 ${countOf(due.length, CountUnit.entries)}',
        AppColors.negative,
      ),
      0 => (Words.today, AppColors.negative),
      final n => ('${countOf(n, CountUnit.days)}後', AppColors.ink),
    };
    return (
      figure,
      ColorCard(
        color: ToolColors.recurring,
        radius: Radii.largeIncreased,
        padding: _padding,
        onTap: () => nav.open(AppRoutes.recurring),
        label: '即將扣款，$figure',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                const SquareIcon(
                  Glyph.cycleCalendar,
                  ToolColors.recurring,
                  size: IconTile.inline,
                ),
                const SizedBox(width: Space.s2),
                Expanded(
                  child: OneLine(
                    '即將扣款',
                    style: TextStyle(
                      fontSize: TextSize.small,
                      fontWeight: FontWeight.w800,
                      color: deepOf(ToolColors.recurring),
                    ),
                  ),
                ),
                const GlyphIcon(Glyph.next, size: 16, color: AppColors.muted),
              ],
            ),
            const SizedBox(height: Space.s2),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(figure, style: _figureStyle.copyWith(color: tone)),
            ),
            const SizedBox(height: Space.half),
            OneLine(
              next == null
                  ? Words.noDue
                  : '${next.name} ${ledger.orDots(recurringAmount(ledger, next))}',
              style: const TextStyle(
                fontSize: TextSize.small,
                fontWeight: FontWeight.w700,
              ),
            ),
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
