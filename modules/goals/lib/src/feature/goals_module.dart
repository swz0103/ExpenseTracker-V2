import 'package:design/design_system.dart';
import 'package:design/display/amount.dart' show AmountSense;
import 'package:design/display/shown.dart';
import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:flutter/widgets.dart';
import 'package:kernel/kernel.dart';
import 'package:shell/points.dart';

import '../calc/goals_month.dart';
import '../model/goals_book.dart';
import '../model/words.dart';
import 'goal_page.dart';
import 'goals_looks.dart';
import 'goals_page.dart';

/// The goals module as the app's composition root takes it in: what it
/// adds to the contribution points, and nothing else.
abstract final class GoalsModule {
  /// Who the module's contributions are from.
  static const owner = OwnerId('goals');

  /// Adds the module's contributions to [contributions]: 存錢目標, a
  /// goal's own page, and the button on 更多 with what this month still
  /// needs. [reads] reads the goals from the book a page is given, and
  /// [looks] is what the app draws for it; [host] is what the app gives
  /// every module.
  static void install(
    Contributions contributions,
    ModuleHost host, {
    required GoalsBook Function(BookView book) reads,
    required GoalsLooks looks,
  }) {
    GoalsScope scopeOf(PageContext page) =>
        GoalsScope(page, reads(page.book), looks);
    contributions.on(ShellPoints.pages)
      ..add(
        owner,
        ShellPage(
          key: GoalsPages.goals,
          build: (context, page) => GoalsPage(scope: scopeOf(page)),
        ),
      )
      ..add(
        owner,
        ShellPage(
          key: GoalsPages.goal,
          parent: GoalsPages.goals,
          build: (context, page) =>
              GoalPage(scope: scopeOf(page), id: page.id ?? ''),
        ),
      );
    contributions
        .on(ShellPoints.moreEntries)
        .add(
          owner,
          MoreEntry(
            key: 'goals',
            group: MoreGroup.reports,
            order: MoreOrder.goals,
            build: (context, more) => _button(more, reads(more.book)),
          ),
        );
  }

  static Widget _button(MoreContext more, GoalsBook book) {
    final today = book.today;
    final goals = GoalsMonth(book.goals, today);
    final shown = Shown(more.book.amountsHidden);
    String still(String amount) =>
        GoalWords.stillThisMonth(today.month, amount);
    return ToolButton(
      glyph: Glyph.target,
      color: ToolColors.goals,
      label: GoalWords.title,
      detail: goals.running.isEmpty
          ? GoalWords.notSet
          : goals.left > 0
          ? still(shown.money(goals.left))
          : goals.need > 0
          ? GoalWords.monthDone
          : GoalWords.count(goals.running.length),
      spokenDetail: goals.left > 0
          ? still(shown.spoken(goals.left, sense: AmountSense.plain))
          : null,
      onTap: () => more.open(GoalsPages.goals),
    );
  }
}
