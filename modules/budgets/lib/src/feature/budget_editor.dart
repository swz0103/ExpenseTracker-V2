import 'package:core/foundation_values.dart' show YearMonth;
import 'package:ledger_budgets/src/model/words.dart';
import 'package:design/sizes.dart';
import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/material.dart';

import 'package:ledger_entries/model.dart' show homeCode;

import '../calc/budget_month.dart';
import '../calc/budget_service.dart' show barShare;

import 'package:ledger_entries/model/budget.dart';

import 'budgets_book.dart';

import 'package:design/glyphs.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/design_system.dart';
import 'package:design/words/words.dart';

import 'package:design/words/done_messages.dart';

import 'budgets_month_picker.dart' show BudgetLeaveOut;
import 'budgets_page.dart' show budgetMonthOf;

/// Opens the form of [budget] as a bottom sheet, from its page showing
/// [month]; saving or removing it writes to [book].
Future<void> editBudget(
  BuildContext context,
  BudgetsBook book,
  Budget budget,
  YearMonth month,
) => showSheet<void>(
  context,
  (_) => _BudgetEditor(book: book, budget: budget, month: month),
);

/// A budget's form, the card itself: its icon and name, the monthly
/// allowance in big figures (the calculator beside), the month's use on
/// a bar with the warning line; then the share to warn at, whether what
/// is left carries over, and 儲存. All but the whole budget's has a bin.
class _BudgetEditor extends StatefulWidget {
  const _BudgetEditor({
    required this.book,
    required this.budget,
    required this.month,
  });

  final BudgetsBook book;
  final Budget budget;

  /// The month its page shows: whose use the bar holds, so the form does
  /// not say another month's beside it.
  final YearMonth month;

  @override
  State<_BudgetEditor> createState() => _BudgetEditorState();
}

class _BudgetEditorState extends State<_BudgetEditor> {
  late var _limit = widget.budget.limit;
  late var _warning = widget.budget.warning;
  late var _carry = widget.budget.carry;

  /// The categories the whole budget leaves out, and whether it counts the
  /// shares bought.
  late var _outside = widget.book.reads.outside;
  late var _investing = widget.budget.investing;

  /// The shares to choose from, the budget's own among them.
  late final _shares = Budget.warningChoicesWith(widget.budget.warning);

  Future<void> _calculate() async {
    final value = await widget.book.looks.calculator(
      context,
      title: BudgetWords.monthlyLimit,
      initial: _limit,
      color: AppColors.accent,
    );
    if (value != null) setState(() => _limit = value);
  }

  /// How much more than the whole budget the limits come to with this one at
  /// [limit]. What is set counts from this month on, whichever is shown.
  int _overAllotted(int limit, {required bool total}) {
    final reads = widget.book.reads;
    return reads.service.overAllotted(
      reads.today.year,
      reads.today.month,
      limits: {widget.budget.category: limit},
      outside: total ? _outside : null,
      investing: total ? _investing : null,
    );
  }

  @override
  Widget build(BuildContext context) {
    final book = widget.book;
    final name = widget.budget.category;
    final color = book.faceOf(name).color;
    final today = book.reads.today;
    final month = widget.month;
    final current = month == YearMonth.of(today);
    // What the budget allows this month as set here, a carry in included:
    // what 預算管理's square holds the month against.
    // A month gone by keeps what it allowed, whatever is set here.
    final service = book.reads.service;
    final total = BudgetScope.of(name) == BudgetScope.all;
    final used = total
        ? service.wholeSpending(
            month.year,
            month.month,
            outside: _outside,
            investing: _investing,
          )
        : budgetMonthOf(book, month).spentOn(widget.budget);
    final allowed = current
        ? service.allowanceAsSet(
            widget.budget,
            month.year,
            month.month,
            limit: _limit,
            carry: _carry,
            outside: _outside,
            investing: _investing,
          )
        : service.allowance(widget.budget, month.year, month.month);
    final ink = deepOf(color);
    final budget = widget.budget;
    final over = _overAllotted(_limit, total: total);
    return EditGuard(
      changed:
          _limit != budget.limit ||
          _warning != budget.warning ||
          _carry != budget.carry ||
          _investing != budget.investing ||
          !setEquals(_outside, book.reads.outside),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s5),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(Space.s4),
              decoration: BoxDecoration(
                color: tintOf(color, 0.24),
                borderRadius: BorderRadius.circular(Radii.largeIncreased),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _head(),
                  const SizedBox(height: Space.s4),
                  _allowance(ink),
                  const SizedBox(height: Space.s2),
                  _UsageBar(
                    used: used,
                    allowed: allowed,
                    warning: _warning,
                    color: color,
                  ),
                  const SizedBox(height: Space.s2),
                  _usage(used, ink, current: current),
                  // Not for a limit that adds nothing to it, as a tag's.
                  if (over > (total ? 0 : _overAllotted(0, total: false)))
                    Text(
                      '${BudgetWords.limitsHeading}'
                      '${BudgetWords.overAllotted(book.money(over))}',
                      style: TextStyle(
                        fontSize: TextSize.small,
                        fontWeight: FontWeight.w800,
                        color: ink,
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: Space.s4),
            const Text(
              BudgetWords.warnAt,
              style: TextStyle(
                fontSize: TextSize.body,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: Space.s2),
            _warningChoices(),
            const SizedBox(height: Space.s3),
            _switch(
              BudgetWords.carryOver,
              BudgetWords.carryOverHint,
              value: _carry,
              onChanged: (on) => setState(() => _carry = on),
            ),
            if (total) ...[
              const SizedBox(height: Space.s2),
              _switch(
                BudgetWords.countInvesting,
                BudgetWords.investingLimit,
                value: _investing,
                onChanged: (on) => setState(() => _investing = on),
              ),
              const SizedBox(height: Space.s2),
              _leaveOut(),
            ],
            const SizedBox(height: Space.s4),
            Row(
              children: [
                const Expanded(child: CancelButton()),
                const SizedBox(width: Space.s2),
                Expanded(
                  flex: 2,
                  child: PanelButton(
                    Words.save,
                    color: AppColors.accent,
                    onTap: () {
                      book.reads.setBudget(
                        name,
                        _limit,
                        warning: _warning,
                        carry: _carry,
                        investing: total ? _investing : null,
                      );
                      if (total) book.reads.leaveOut(_outside);
                      EditGuard.close(context);
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// The icon, what the budget is on, and a bin for all but the total.
  Widget _head() {
    final key = widget.budget.category;
    final (:name, :glyph, :color) = widget.book.faceOf(key);
    final scope = BudgetScope.of(key);
    final total = scope == BudgetScope.all;
    final ink = deepOf(color);
    return Row(
      children: [
        SquareIcon(glyph, color, size: IconTile.hero),
        const SizedBox(width: Space.s4),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                style: TextStyle(
                  fontSize: TextSize.large,
                  fontWeight: FontWeight.w800,
                  color: ink,
                ),
              ),
              Text(switch (scope) {
                BudgetScope.all => BudgetWords.wholeCounts([
                  ..._outside,
                ], withInvesting: _investing),
                BudgetScope.investing => BudgetWords.investingLimit,
                BudgetScope.tag => BudgetWords.tagLimit,
                BudgetScope.category => BudgetWords.categoryLimit,
              }, style: TextStyle(fontSize: TextSize.small, color: ink)),
            ],
          ),
        ),
        if (!total)
          FaceIconButton(
            glyph: Glyph.trash,
            label: BudgetWords.deleteLimit,
            color: AppColors.danger,
            // Told with 復原, not asked first.
            onPressed: () {
              final undo = widget.book.reads.removeBudget(key);
              if (undo != null) {
                showUndo(context, DoneWords.budgetDeleted(name), undo);
              }
              EditGuard.close(context);
            },
          ),
      ],
    );
  }

  /// 每月額度 in big figures; a tap opens the calculator.
  Widget _allowance(Color ink) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          BudgetWords.monthlyLimit,
          style: TextStyle(
            fontSize: TextSize.small,
            fontWeight: FontWeight.w700,
            color: ink,
          ),
        ),
        widget.book.looks.amountTap(
          label: BudgetWords.monthlyLimit,
          onTap: _calculate,
          minor: _limit,
          currency: homeCode,
        ),
      ],
    );
  }

  /// 這個月已用, or 11 月已用 of a month gone by, and the share warned at, at the two ends, or the second
  /// under the first when both do not fit, as with large text on a small
  /// phone.
  Widget _usage(int used, Color ink, {required bool current}) {
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      runSpacing: Space.s1,
      children: [
        Text.rich(
          TextSpan(
            children: [
              TextSpan(
                text: current
                    ? BudgetWords.usedThisMonth
                    : BudgetWords.usedIn(widget.month.month),
              ),
              TextSpan(
                text: widget.book.money(used),
                style: const TextStyle(fontWeight: FontWeight.w800),
              ),
            ],
          ),
          style: TextStyle(fontSize: TextSize.small, color: ink),
        ),
        Text(
          BudgetWords.warnAtPercent(_warning),
          style: TextStyle(fontSize: TextSize.small, color: ink),
        ),
      ],
    );
  }

  /// The share of the limit at which to be told: 70% to 100%, and the
  /// budget's own when it is none of them.
  Widget _warningChoices() => Row(
    children: [
      for (final (i, p) in _shares.indexed) ...[
        if (i > 0) const SizedBox(width: Space.s2),
        Expanded(
          child: ButtonFace(
            color: p == _warning
                ? solidFill(AppColors.accent)
                : PressColors.choice,
            padding: const EdgeInsets.all(Space.s1),
            onTap: () => setState(() => _warning = p),
            // Shrinks a little with the phone's largest text, so 100%
            // stays on one line.
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '$p%',
                style: TextStyle(
                  fontSize: TextSize.body,
                  fontWeight: FontWeight.w800,
                  color: p == _warning
                      ? solidInk(AppColors.accent)
                      : AppColors.ink,
                ),
              ),
            ),
          ),
        ),
      ],
    ],
  );

  /// The categories the whole budget leaves out; a tap picks them.
  Widget _leaveOut() => ColorCard(
    color: AppColors.faint,
    amount: 0.15,
    radius: Radii.large,
    onTap: () async {
      final picked = await showSheet<Set<String>>(
        context,
        (_) => BudgetLeaveOut(book: widget.book, outside: _outside),
      );
      if (picked != null && mounted) setState(() => _outside = picked);
    },
    padding: const EdgeInsets.fromLTRB(Space.s4, Space.s2, Space.s4, Space.s2),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                BudgetWords.leaveOut,
                style: TextStyle(
                  fontSize: TextSize.body,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                _outside.isEmpty
                    ? BudgetWords.leaveOutNone
                    : BudgetWords.leftOut([..._outside]),
                style: mutedSmall,
              ),
            ],
          ),
        ),
        const GlyphIcon(Glyph.next, size: 16, color: AppColors.muted),
      ],
    ),
  );

  /// A choice of the budget turned on or off: whether what is left carries
  /// into the next month, or the whole one counts the shares bought.
  Widget _switch(
    String title,
    String hint, {
    required bool value,
    required ValueChanged<bool> onChanged,
  }) => ColorCard(
    controlsInside: true,
    color: AppColors.faint,
    amount: 0.15,
    radius: Radii.large,
    onTap: () => onChanged(!value),
    padding: const EdgeInsets.fromLTRB(Space.s4, Space.s2, Space.s2, Space.s2),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontSize: TextSize.body,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(hint, style: mutedSmall),
            ],
          ),
        ),
        TickSwitch(
          value: value,
          color: AppColors.accent,
          label: title,
          onChanged: onChanged,
        ),
      ],
    ),
  );
}

/// This month's use of a budget on a bar, filled up to [allowed] (its
/// limit with what was carried in, [barShare]), with a line where
/// [warning] (a percentage) falls.
class _UsageBar extends StatelessWidget {
  const _UsageBar({
    required this.used,
    required this.allowed,
    required this.warning,
    required this.color,
  });

  final int used;
  final int allowed;
  final int warning;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final share = barShare(used, allowed);
        final line = box.maxWidth * warning / 100;
        return SizedBox(
          height: 18,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.centerLeft,
            children: [
              // What is left, in the budget's own colour and quieter: white
              // showed as a gap at the end of the bar (2026-12-25).
              _track(trackOf(color, 0.45)),
              FractionallySizedBox(
                widthFactor: share,
                child: _track(markOf(color)),
              ),
              Positioned(
                left: (line - 1).clamp(0, box.maxWidth - 2),
                top: 0,
                bottom: 0,
                child: Container(width: 2, color: AppColors.ink),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _track(Color fill) => Container(
    height: 10,
    decoration: BoxDecoration(
      color: fill,
      borderRadius: BorderRadius.circular(Radii.extraSmall),
    ),
  );
}
