import 'package:flutter/material.dart';

import 'package:design/display/amount.dart';

import '../../design_system/display/status.dart';

import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:design/design_system.dart';

import '../core/ledger/ledger.dart';
import '../core/navigation/nav.dart';

import 'package:design/spacing.dart';
import 'package:design/words/words.dart';
import 'package:design/display/date.dart';

import 'package:shell/points.dart';

import 'module_pages.dart';

/// 更多: the tools as big icon buttons, three to a row, in three groups,
/// each with one line on what it is about now; a module's buttons
/// ([ShellPoints.moreEntries]) stand among the app's by their order.
class MorePage extends StatelessWidget {
  const MorePage({
    super.key,
    required this.ledger,
    required this.nav,
    required this.modules,
    required this.book,
  });

  final Ledger ledger;
  final Nav nav;

  /// What the modules add to the screens, and the book they are given.
  final ModulePages modules;
  final BookView book;

  /// The app's own buttons of [group] (at 10, 20, 30…) with the modules'
  /// of it, by their order.
  List<Widget> _tools(BuildContext context, MoreGroup group, List<Widget> own) {
    final more = MoreContext(
      book: book,
      open: (page) => nav.open(modules.route(page)),
    );
    final placed = [
      for (final (i, tool) in own.indexed) ((i + 1) * 10, tool),
      for (final e in modules.contributions.sorted(ShellPoints.moreEntries))
        if (e.group == group) (e.order, e.build(context, more)),
    ];
    // Sorted as the point sorts: the app's before a module's at a tie.
    final sorted = [for (final (i, t) in placed.indexed) (t.$1, i, t.$2)]
      ..sort((a, b) {
        final byOrder = a.$1.compareTo(b.$1);
        return byOrder != 0 ? byOrder : a.$2.compareTo(b.$2);
      });
    return [for (final (_, _, tool) in sorted) tool];
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      // Every part of the book: each block sums one (reports, holdings,
      // budgets, recurring, tags).
      listenable: ledger.watch(Topic.all),
      builder: (context, _) => HeadedList(
        padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s6),
        header: const PageHeader('更多'),
        children: [
          const RuleHead('報表與投資'),
          _reports(context),
          const RuleHead('預算與往來'),
          _plans(context),
          const RuleHead('分類與設定'),
          _setup(context),
        ],
      ),
    );
  }

  /// 財務報表 with this month's savings rate, 投資與股息 with the gain.
  Widget _reports(BuildContext context) {
    final today = ledger.today;
    final income = ledger.reportService.income(today.year, today.month);
    final expense = ledger.reportService.expense(today.year, today.month);
    return _ToolRow(
      _tools(context, MoreGroup.reports, [
        ToolButton(
          glyph: Glyph.reports,
          color: ToolColors.reports,
          label: '財務報表',
          detail: '結餘率 ${wholePercent(income - expense, income)}',
          onTap: () => nav.open(AppRoutes.reports),
        ),
        ToolButton(
          glyph: Glyph.pie,
          color: ToolColors.investments,
          label: '投資與股息',
          detail: signed(
            ledger.holdings.marketValue - ledger.holdings.costBasis,
          ),
          spokenDetail: spokenAmount(
            ledger.holdings.marketValue - ledger.holdings.costBasis,
            sense: AmountSense.signed,
          ),
          onTap: () => nav.open(AppRoutes.investments),
        ),
      ]),
    );
  }

  /// 預算管理 with what is left this month, 定期交易 with what is due
  /// or next; a module's (代墊與借貸) after them.
  Widget _plans(BuildContext context) {
    final today = ledger.today;
    final due = ledger.recurringService.due;
    final items = [...due, ...ledger.recurringService.upcoming];
    final expense = ledger.reportService.expense(today.year, today.month);
    final limit = ledger.budgetService.allowance(
      ledger.budgets.forCategory(allSpending),
      today.year,
      today.month,
    );
    final next = items.isEmpty ? null : items.first;
    final status = limit == 0
        ? null
        : budgetStatus(
            spent: expense,
            limit: limit,
            warningPercent: ledger.budgets.forCategory(allSpending).warning,
          );
    return _ToolRow(
      _tools(context, MoreGroup.plans, [
        ToolButton(
          glyph: Glyph.gauge,
          color: ToolColors.budgets,
          label: '預算管理',
          detail: status == null
              ? '還沒設定'
              : '${budgetLead(status)} ${groupDigits(budgetFigure(status))}',
          onTap: () => nav.open(AppRoutes.budgets),
        ),
        ToolButton(
          glyph: Glyph.cycleCalendar,
          color: ToolColors.recurring,
          label: '定期交易',
          // What is due shows here, not as a tile of its own.
          detail: due.isNotEmpty
              ? '${countOf(due.length, CountUnit.entries)}到期'
              : next == null
              ? '沒有待扣款'
              : '下一筆 ${switch (ledger.recurringService.nextDate(next)) {
                  final d? => formatMd(d),
                  null => '',
                }}',
          onTap: () => nav.open(AppRoutes.recurring),
        ),
      ]),
    );
  }

  /// 分類, 標籤與商家 and 設定, each with how many or what it holds.
  Widget _setup(BuildContext context) => _ToolRow(
    _tools(context, MoreGroup.setup, [
      ToolButton(
        glyph: Glyph.grid,
        color: ToolColors.categories,
        label: Words.category,
        detail: countOf(ledger.categories.all.length, CountUnit.pieces),
        onTap: () => nav.open(AppRoutes.categories),
      ),
      ToolButton(
        glyph: Glyph.tag,
        color: ToolColors.tags,
        label: '標籤與商家',
        detail:
            '${countOf(ledger.reportService.tags.length, CountUnit.pieces)}標籤',
        onTap: () => nav.open(AppRoutes.tags),
      ),
      ToolButton(
        glyph: Glyph.gear,
        color: ToolColors.settings,
        label: '設定',
        detail: '備份、提醒',
        onTap: () => nav.open(AppRoutes.settings),
      ),
    ]),
  );
}

/// Up to three [ToolButton]s side by side, each a third of the width.
class _ToolRow extends StatelessWidget {
  const _ToolRow(this.tools);

  final List<Widget> tools;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < 3; i++)
          Expanded(child: i < tools.length ? tools[i] : const SizedBox()),
      ],
    );
  }
}
