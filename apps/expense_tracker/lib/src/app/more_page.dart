import 'package:flutter/material.dart';

import 'package:design/display/amount.dart';

import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:design/design_system.dart';

import '../core/ledger/ledger.dart';
import '../core/navigation/nav.dart';
import '../features/tags/ui/tags_page.dart' show TagsPage;

import 'package:design/spacing.dart';
import 'package:design/words/words.dart';

import 'package:shell/points.dart';

import 'review_list.dart';
import 'review_page.dart' show ReviewEntry;
import 'module_pages.dart';
import '../core/messages/shell_messages.dart';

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

  /// The app's own buttons of [group], each at its [MoreOrder], with the
  /// modules' of it, by their order.
  List<Widget> _tools(
    BuildContext context,
    MoreGroup group,
    List<(int, Widget)> own,
  ) {
    final more = MoreContext(
      book: book,
      open: (page) => nav.open(modules.route(page)),
    );
    final placed = [
      ...own,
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
        header: const PageHeader(ShellWords.more),
        children: [
          if (ReviewList.of(ledger) case final review when !review.isEmpty)
            ReviewEntry(
              count: review.count,
              toCheck: review.toCheck,
              onTap: () => nav.open(AppRoutes.review),
            ),
          const RuleHead(ShellWords.reportsGroup),
          _reports(context),
          const RuleHead(ShellWords.plansGroup),
          _plans(context),
          const RuleHead(ShellWords.setupGroup),
          _setup(context),
        ],
      ),
    );
  }

  /// The modules' reports and investments: 財務報表 (with this month's
  /// savings rate), then 投資與股息 with the gain.
  Widget _reports(BuildContext context) =>
      _ToolRow(_tools(context, MoreGroup.reports, const []));

  /// The modules' plans: 預算管理 with what is left this month, then
  /// 定期交易 with what is due or next, then 代墊與借貸.
  Widget _plans(BuildContext context) =>
      _ToolRow(_tools(context, MoreGroup.plans, const []));

  /// 分類, 標籤與商家 and 設定, each with how many or what it holds.
  Widget _setup(BuildContext context) => _ToolRow(
    _tools(context, MoreGroup.setup, [
      (
        MoreOrder.categories,
        ToolButton(
          glyph: Glyph.grid,
          color: ToolColors.categories,
          label: Words.category,
          detail: countOf(ledger.categories.all.length, CountUnit.pieces),
          onTap: () => nav.open(AppRoutes.categories),
        ),
      ),
      (
        MoreOrder.tags,
        ToolButton(
          glyph: Glyph.tag,
          color: ToolColors.tags,
          label: TagsPage.title,
          detail: ShellWords.tagsCount(
            countOf(ledger.reportService.tags.length, CountUnit.pieces),
          ),
          onTap: () => nav.open(AppRoutes.tags),
        ),
      ),
      (
        MoreOrder.settings,
        ToolButton(
          glyph: Glyph.gear,
          color: ToolColors.settings,
          label: Words.settings,
          detail: ShellWords.settingsDetail,
          onTap: () => nav.open(AppRoutes.settings),
        ),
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
