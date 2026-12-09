import 'package:core/foundation_values.dart' show YearMonth;
import 'package:ledger_budgets/model/words.dart';
import 'package:design/sizes.dart';
import 'package:flutter/material.dart';

import 'package:ledger_accounts/model.dart' show Category;
import 'package:ledger_entries/model.dart' show homeCode;

import '../calc/budget_month.dart';

import 'package:ledger_entries/model/budget.dart';

import 'budgets_book.dart';

import 'package:design/glyphs.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/design_system.dart';
import 'package:design/words/words.dart';

import 'package:design/words/done_messages.dart';

import 'package:design/display/amount.dart';

import 'budgets_page.dart' show budgetMonthOf;

/// Opens the form of [budget] as a bottom sheet; saving or removing it
/// writes to [book].
Future<void> editBudget(
  BuildContext context,
  BudgetsBook book,
  Budget budget,
) => showSheet<void>(context, (_) => _BudgetEditor(book: book, budget: budget));

/// A budget's form, the card itself: its icon and name, the monthly
/// allowance in big figures (the calculator beside), this month's use on
/// a bar with the warning line; then the share to warn at, whether what
/// is left carries over, and 儲存. A category's or tag's has a bin.
class _BudgetEditor extends StatefulWidget {
  const _BudgetEditor({required this.book, required this.budget});

  final BudgetsBook book;
  final Budget budget;

  @override
  State<_BudgetEditor> createState() => _BudgetEditorState();
}

class _BudgetEditorState extends State<_BudgetEditor> {
  late var _limit = widget.budget.limit;
  late var _warning = widget.budget.warning;
  late var _carry = widget.budget.carry;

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

  @override
  Widget build(BuildContext context) {
    final book = widget.book;
    final name = widget.budget.category;
    final category = BudgetScope.of(name) == BudgetScope.category
        ? book.reads.category(name)
        : null;
    final shade = category?.color;
    final color = shade == null ? AppColors.accent : Color(shade);
    final today = book.reads.today;
    final used = budgetMonthOf(
      book,
      YearMonth.of(today),
    ).spentOn(widget.budget);
    final ink = deepOf(color);
    final budget = widget.budget;
    return EditGuard(
      changed:
          _limit != budget.limit ||
          _warning != budget.warning ||
          _carry != budget.carry,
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
                  _head(category, color),
                  const SizedBox(height: Space.s4),
                  _allowance(ink),
                  const SizedBox(height: Space.s2),
                  _UsageBar(
                    used: used,
                    limit: _limit,
                    warning: _warning,
                    color: color,
                  ),
                  const SizedBox(height: Space.s2),
                  _usage(used, ink),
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
            _carrySwitch(),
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
                      );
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
  Widget _head(Category? category, Color color) {
    final name = widget.budget.category;
    final scope = BudgetScope.of(name);
    final total = scope == BudgetScope.all;
    final ink = deepOf(color);
    final glyph = switch ((scope, category)) {
      (_, final c?) => widget.book.glyphOf(c.icon),
      (BudgetScope.all, null) => Glyph.cash,
      (_, null) => Glyph.tag,
    };
    return Row(
      children: [
        SquareIcon(glyph, color, size: IconTile.hero),
        const SizedBox(width: Space.s4),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                total ? BudgetWords.total : name,
                style: TextStyle(
                  fontSize: TextSize.large,
                  fontWeight: FontWeight.w800,
                  color: ink,
                ),
              ),
              Text(switch (scope) {
                BudgetScope.all => BudgetWords.allSpending,
                BudgetScope.tag => BudgetWords.tagLimit,
                BudgetScope.category => BudgetWords.categoryLimit,
              }, style: TextStyle(fontSize: TextSize.small, color: ink)),
            ],
          ),
        ),
        if (!total)
          Material(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(Radii.large),
            child: IconButton(
              tooltip: BudgetWords.deleteLimit,
              // Told with 復原, not asked first (D82).
              onPressed: () {
                final undo = widget.book.reads.removeBudget(name);
                if (undo != null) {
                  showUndo(context, DoneWords.budgetDeleted(name), undo);
                }
                EditGuard.close(context);
              },
              icon: const GlyphIcon(
                Glyph.trash,
                size: 18,
                color: AppColors.danger,
              ),
            ),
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
          label: BudgetWords.monthlyLimitIs('$_limit'),
          onTap: _calculate,
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '${currencyLabel(homeCode)} ',
                  style: const TextStyle(
                    fontSize: TextSize.heading,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                TextSpan(
                  text: groupDigits(_limit),
                  style: const TextStyle(
                    fontSize: TextSize.hero,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  /// 這個月已用 and the share warned at, at the two ends, or the second
  /// under the first when both do not fit, as with large text on a small
  /// phone.
  Widget _usage(int used, Color ink) {
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      runSpacing: Space.s1,
      children: [
        Text.rich(
          TextSpan(
            children: [
              const TextSpan(text: BudgetWords.usedThisMonth),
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
          child: Material(
            color: p == _warning ? AppColors.accent : AppColors.surface,
            borderRadius: BorderRadius.circular(Radii.large),
            child: InkWell(
              borderRadius: BorderRadius.circular(Radii.large),
              onTap: () => setState(() => _warning = p),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: Space.target),
                // Shrinks a little with the phone's largest text, so 100%
                // stays on one line.
                child: Center(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      '$p%',
                      style: TextStyle(
                        fontSize: TextSize.title,
                        fontWeight: FontWeight.w800,
                        color: p == _warning
                            ? AppColors.onAccent
                            : AppColors.ink,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    ],
  );

  /// Whether what is left carries into the next month.
  Widget _carrySwitch() => ColorCard(
    controlsInside: true,
    color: AppColors.faint,
    amount: 0.15,
    radius: Radii.large,
    onTap: () => setState(() => _carry = !_carry),
    padding: const EdgeInsets.fromLTRB(Space.s4, Space.s2, Space.s2, Space.s2),
    child: Row(
      children: [
        const Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                BudgetWords.carryOver,
                style: TextStyle(
                  fontSize: TextSize.body,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(BudgetWords.carryOverHint, style: mutedSmall),
            ],
          ),
        ),
        TickSwitch(
          value: _carry,
          color: AppColors.accent,
          label: BudgetWords.carryOver,
          onChanged: (on) => setState(() => _carry = on),
        ),
      ],
    ),
  );
}

/// This month's use of a budget on a bar, filled up to [limit], with a
/// line where [warning] (a percentage) falls.
class _UsageBar extends StatelessWidget {
  const _UsageBar({
    required this.used,
    required this.limit,
    required this.warning,
    required this.color,
  });

  final int used;
  final int limit;
  final int warning;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final share = limit == 0 ? 0.0 : (used / limit).clamp(0.0, 1.0);
        final line = box.maxWidth * warning / 100;
        return SizedBox(
          height: 18,
          child: Stack(
            clipBehavior: Clip.none,
            alignment: Alignment.centerLeft,
            children: [
              _track(AppColors.white),
              FractionallySizedBox(widthFactor: share, child: _track(color)),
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
