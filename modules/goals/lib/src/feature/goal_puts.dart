import 'package:design/design_system.dart';
import 'package:design/display/date.dart';
import 'package:design/glyphs.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:ledger_entries/model/goal.dart';

import '../calc/goal_plan.dart';
import '../model/words.dart';
import 'goals_looks.dart';

/// 月底撥入: what this month still needs, and putting it in, another
/// amount, or taking some out. Once the goal is there, ending it.
class GoalPutCard extends StatelessWidget {
  const GoalPutCard({
    super.key,
    required this.scope,
    required this.plan,
    required this.onEnd,
  });

  final GoalsScope scope;
  final GoalPlan plan;

  /// Ends the goal.
  final VoidCallback onEnd;

  Goal get _goal => plan.goal;

  void _put(BuildContext context, int amount) => scope.tell(
    context,
    GoalWords.didPut(_goal.name, scope.money(amount)),
    // Exception to undo rule: told by [GoalsScope.tell].
    () => scope.book.put(_goal.id, amount),
  );

  /// Asks how much, then puts it in or takes it out.
  Future<void> _ask(BuildContext context, {required bool out}) async {
    final amount = await scope.looks.calculator(
      context,
      title: out
          ? GoalWords.howMuchOut(_goal.name)
          : GoalWords.howMuchIn(_goal.name),
      initial: 0,
      color: GoalsScope.colorOf(_goal),
    );
    if (amount == null || amount <= 0 || !context.mounted) return;
    if (!out) return _put(context, amount);
    scope.tell(
      context,
      GoalWords.didTakeOut(_goal.name, scope.money(amount)),
      // Exception to undo rule: told by [GoalsScope.tell].
      () => scope.book.put(_goal.id, -amount),
    );
  }

  @override
  Widget build(BuildContext context) {
    final month = scope.book.today.month;
    final still = plan.leftThisMonth;
    final reached = plan.left == 0;
    final title = reached
        ? GoalWords.already
        : still > 0
        ? GoalWords.monthStill(month, scope.money(still))
        : plan.monthly == null
        ? GoalWords.asYouLike
        : GoalWords.monthEnough(month);
    final under = reached
        ? GoalWords.alreadyHint
        : plan.putThisMonth > 0
        ? GoalWords.putThisMonth(month, scope.money(plan.putThisMonth))
        : null;
    return GroupBox(
      padding: const EdgeInsets.fromLTRB(
        Space.s4,
        Space.s3,
        Space.s4,
        Space.s2,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          KeepFigures(
            child: Text(
              title,
              style: const TextStyle(
                fontSize: TextSize.title,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          if (under != null) KeepFigures(child: Text(under, style: mutedSmall)),
          const SizedBox(height: Space.s1),
          Row(
            children: [
              if (reached)
                _button(GoalWords.end, onEnd, solid: true)
              else if (still > 0) ...[
                _button(GoalWords.put, () => _put(context, still), solid: true),
                const SizedBox(width: Space.s2),
                _button(GoalWords.otherAmount, () => _ask(context, out: false)),
              ] else
                _button(
                  GoalWords.put,
                  () => _ask(context, out: false),
                  solid: true,
                ),
              if (plan.saved > 0) ...[
                const SizedBox(width: Space.s2),
                _button(GoalWords.takeOut, () => _ask(context, out: true)),
              ],
            ],
          ),
        ],
      ),
    );
  }

  /// One of the row: [solid] for the one to do first.
  Widget _button(String label, VoidCallback onTap, {bool solid = false}) =>
      Expanded(
        child: ButtonFace(
          onTap: onTap,
          color: solid ? solidFill(AppColors.accent) : PressColors.raised,
          child: OneLine(
            label,
            alignment: Alignment.center,
            style: TextStyle(
              fontSize: TextSize.body,
              fontWeight: FontWeight.w800,
              color: solid ? solidInk(AppColors.accent) : AppColors.ink,
            ),
          ),
        ),
      );
}

/// 撥入紀錄: what was put in and taken out, the latest first, a few until
/// all are asked for; each can be taken away as written by mistake.
class GoalHistory extends StatefulWidget {
  const GoalHistory({super.key, required this.scope, required this.goal});

  final GoalsScope scope;
  final Goal goal;

  /// How many are shown before 看全部.
  static const few = 6;

  @override
  State<GoalHistory> createState() => _GoalHistoryState();
}

class _GoalHistoryState extends State<GoalHistory> {
  var _all = false;

  GoalsScope get scope => widget.scope;

  void _remove(GoalPut put) => scope.tell(
    context,
    GoalWords.didRemovePut,
    // Exception to undo rule: told by [GoalsScope.tell].
    () => scope.book.removePut(widget.goal.id, put),
  );

  @override
  Widget build(BuildContext context) {
    final goal = widget.goal;
    final puts = goal.puts.reversed.toList();
    if (puts.isEmpty && goal.opening == 0) return const SizedBox.shrink();
    final shown = _all ? puts : puts.take(GoalHistory.few).toList();
    final more = shown.length < puts.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          GoalWords.history,
          trailing: more
              ? SmallLink(
                  GoalWords.showAll(puts.length),
                  () => setState(() => _all = true),
                  inset: Space.s1,
                )
              : null,
        ),
        GroupBox(
          padding: const EdgeInsets.only(left: Space.s4),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final put in shown) _row(put),
              if (!more && goal.opening > 0)
                ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: Space.target),
                  child: _line(GoalWords.opening, goal.opening, signed: false),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _row(GoalPut put) {
    final day = recentDay(put.on, today: scope.book.today);
    return Row(
      children: [
        Expanded(child: _line(day, put.amount, signed: true)),
        IconButton(
          tooltip: GoalWords.removePutOf(day, scope.signedMoney(put.amount)),
          onPressed: () => _remove(put),
          icon: const GlyphIcon(Glyph.close, size: 16, color: AppColors.muted),
        ),
      ],
    );
  }

  Widget _line(String label, int amount, {required bool signed}) =>
      MergeSemantics(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: Space.s2),
          child: Row(
            children: [
              Expanded(child: Text(label, style: mutedBody)),
              const SizedBox(width: Space.s2),
              Text(
                signed ? scope.signedMoney(amount) : scope.money(amount),
                semanticsLabel: scope.spokenChange(amount),
                style: const TextStyle(
                  fontSize: TextSize.body,
                  fontWeight: FontWeight.w700,
                ),
              ),
              // As far in as the amounts with a button after them.
              if (!signed) const SizedBox(width: Space.target),
            ],
          ),
        ),
      );
}
