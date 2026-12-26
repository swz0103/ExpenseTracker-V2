import 'package:flutter/material.dart';

import 'package:design/design_system.dart';
import 'package:ledger_budgets/ledger_budgets.dart';

import '../../../core/ledger/ledger.dart';
import '../model/overview_settings.dart';
import '../model/overview_blocks.dart';
import '../../../core/messages/search_messages.dart';
import '../../../core/messages/shell_messages.dart';
import '../../../core/navigation/nav.dart';
import 'sections/assets_section.dart';
import 'sections/card_due_section.dart';
import 'sections/daily_section.dart';
import 'sections/flow_section.dart';
import 'sections/market_section.dart';
import 'sections/plan_section.dart';
import 'sections/summary_section.dart';

import 'package:design/glyphs.dart';
import 'package:design/spacing.dart';

import '../model/home_widget.dart';

/// 首頁 (總覽 until 2026-12): the month in four figures, what falls due, a week of days with
/// the chosen day's entries, the market, spending against the budget,
/// where the assets are and six months of income and spending.
///
/// Each section follows the ledger and keeps its own choices, so a tap in
/// one draws that section again and leaves the others as they are. The
/// page itself keeps only the month they all show.
class OverviewPage extends StatefulWidget {
  const OverviewPage({
    super.key,
    required this.ledger,
    required this.nav,
    this.preferences,
    this.summaryKey,
    this.lead,
    this.notice,
    this.foot,
    this.inbox,
    this.onRecords,
  });

  final Ledger ledger;
  final Nav nav;

  /// The overview's own choices: its blocks and their order.
  final OverviewSettings? preferences;

  /// On the month's figures, for the app's tour to find.
  final GlobalKey? summaryKey;

  /// What stands right under the month, over its figures: the way to 月結回顧
  /// in a month's first days.
  final Widget? lead;

  /// What the app asks attention for under the month's figures, such as
  /// that no backup is on; it draws nothing when there is nothing to say.
  final Widget? notice;

  /// The last thing on the page, past every block, whichever the person
  /// put last: 開始使用 on a new book. None on any other.
  final Widget? foot;

  /// The way to 通知匣, beside the search.
  final Widget? inbox;

  /// Goes to 紀錄, from 全部 by the day's records.
  final VoidCallback? onRecords;

  @override
  State<OverviewPage> createState() => _OverviewPageState();
}

class _OverviewPageState extends State<OverviewPage> {
  late var _month = (widget.ledger.today.year, widget.ledger.today.month);

  /// The sections that do not show the month, made once: the same
  /// widget each time the page is built, so choosing another month leaves
  /// them as they are rather than building them again. Each follows the
  /// ledger on its own.
  late Widget _market = _marketSection();
  late Widget _assets = _assetsSection();

  Widget _marketSection() =>
      MarketSection(ledger: widget.ledger, nav: widget.nav);
  Widget _assetsSection() => AssetsSection(ledger: widget.ledger);

  @override
  void didUpdateWidget(OverviewPage old) {
    super.didUpdateWidget(old);
    if (old.ledger != widget.ledger || old.nav != widget.nav) {
      _market = _marketSection();
      _assets = _assetsSection();
    }
  }

  (int, int) get _now => (widget.ledger.today.year, widget.ledger.today.month);

  void _showMonth((int, int) month) {
    if (month != _month) setState(() => _month = month);
  }

  /// One of the blocks the person may move or hide.
  Widget _block(OverviewBlock block) {
    final ledger = widget.ledger;
    final nav = widget.nav;
    return switch (block) {
      OverviewBlock.plan => PlanSection(
        ledger: ledger,
        nav: nav,
        month: _month,
      ),
      OverviewBlock.daily => DailySection(
        ledger: ledger,
        nav: nav,
        month: _month,
        onMonth: _showMonth,
        onAll: widget.onRecords,
      ),
      OverviewBlock.market => _market,
      OverviewBlock.assets => _assets,
      OverviewBlock.flow => FlowSection(ledger: ledger, month: _month),
    };
  }

  @override
  Widget build(BuildContext context) {
    final preferences = widget.preferences;
    if (preferences == null) return _page();
    // The blocks follow the order and choice kept in the preferences.
    return ListenableBuilder(
      listenable: preferences.watch(const {OverviewTopic.overview}),
      builder: (context, _) => _page(),
    );
  }

  /// The month [by] on, for a swipe across the page; none past this one.
  void _step(int by) =>
      MonthSwitch.step(_month, by, _showMonth, latest: _now)?.call();

  Widget _page() {
    return SidewaysSteps(
      onPrevious: () => _step(-1),
      onNext: () => _step(1),
      child: _list(),
    );
  }

  Widget _list() {
    final ledger = widget.ledger;
    final preferences = widget.preferences;
    return HeadedList(
      padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s4),
      header: ListenableBuilder(
        // The month switch reads only the day, told with every change of the
        // book, as with one of the entries.
        listenable: ledger.watch(const {Topic.entries}),
        // The title and its search follow nothing: not built again.
        child: PageHeader(
          ShellWords.overview,
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              HeaderButton(
                glyph: Glyph.search,
                label: SearchWords.title,
                onTap: () => widget.nav.open(AppRoutes.search),
              ),
              ?widget.inbox,
            ],
          ),
        ),
        builder: (context, header) => Column(
          children: [
            header!,
            // On a row of its own, in words (2026-12-20).
            MonthSwitch(
              month: _month,
              now: _now,
              latest: _now,
              firstYear: ledger.reportService.firstDay.year,
              onChanged: _showMonth,
            ),
          ],
        ),
      ),
      children: [
        ?widget.lead,
        KeyedSubtree(
          key: widget.summaryKey,
          child: SummarySection(ledger: ledger, month: _month),
        ),
        ?widget.notice,
        CardDueSection(
          changes: ledger.watch(const {Topic.entries, Topic.accounts}),
          accounts: ledger.accounts,
          statements: ledger.statementService,
          nav: widget.nav,
        ),
        for (final (:block, :shown) in blocksFrom(preferences?.overview))
          if (shown) _block(block),
        ?widget.foot,
      ],
    );
  }
}

/// What the home-screen widget is written from in [ledger].
WidgetBook widgetBookOf(Ledger ledger) => WidgetBook(
  // The 隱藏金額 switch too (every watch hears it): the widget keeps no
  // amount while it is on.
  changes: ledger.watch(widgetTopics),
  amountsHidden: () => ledger.amounts.hidden,
  clock: () => ledger.today,
  reportService: ledger.reportService,
  budgetService: ledger.budgetSpending.budgetService,
  usual: ledger.entryQueryService.usual,
  currencyOf: (entry) => ledger.account(entry.account).currency,
);
