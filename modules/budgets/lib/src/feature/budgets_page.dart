import 'package:core/foundation_values.dart' show YearMonth;
import 'package:ledger_budgets/src/model/words.dart';
import 'package:flutter/material.dart';

import 'package:design/glyphs.dart';
import 'package:design/motion.dart';
import 'package:design/theme.dart';
import 'package:design/design_system.dart';

import '../calc/budget_month.dart';
import '../calc/budget_status.dart';

import 'package:ledger_entries/model/budget.dart';

import 'budgets_book.dart';
import 'budget_editor.dart';

import 'package:shell/book.dart' show ShellNav;

import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/words/words.dart';

import 'budgets_pace.dart';
import 'budgets_month_picker.dart';
import 'month_line.dart';

/// The colour of 預算管理, as on 更多.
const _budgetColor = Palette.green;

/// 預算管理: the month in big words (tapped to pick another), the main
/// card with what is left, what is used of the total and a bar of the
/// month's days (swiped to change month), what can be spent a day and
/// where the month is heading, and each category's and tag's allowance as
/// squares, overspent and nearly used up first.
class BudgetsPage extends StatefulWidget {
  const BudgetsPage({super.key, required this.book, required this.nav});

  final BudgetsBook book;
  final ShellNav nav;

  @override
  State<BudgetsPage> createState() => _BudgetsPageState();
}

class _BudgetsPageState extends State<BudgetsPage> {
  late var _month = _now;

  BudgetsBook get book => widget.book;

  late final _months = BudgetMonths(book.reads);

  YearMonth get _now => _months.now;

  YearMonth get _first => _months.first;

  void _step(int by) {
    final next = _months.step(_month, by);
    if (next != null) setState(() => _month = next);
  }

  Future<void> _edit(String category) =>
      editBudget(context, book, book.reads.budgetFor(category));

  Future<void> _addLimit() async {
    final picked = await showSheet<String>(
      context,
      (_) => BudgetAddLimit(book: book),
    );
    if (picked != null && mounted) await _edit(picked);
  }

  Future<void> _pickMonth() async {
    final picked = await showSheet<YearMonth>(
      context,
      (_) => BudgetMonthPicker(
        book: book,
        chosen: _month,
        first: _first,
        last: _now,
      ),
    );
    if (picked != null && mounted) setState(() => _month = picked);
  }

  /// The month's main card, or what to do when it has no budget; swiped
  /// sideways, it goes to the month before or after.
  Widget _monthCard(
    BudgetMonth shown, {
    required int year,
    required int month,
    required bool current,
  }) {
    final spent = shown.spent;
    final total = shown.total;
    final whole = shown.whole;
    return GestureDetector(
      onHorizontalDragEnd: (d) {
        final v = d.primaryVelocity ?? 0;
        if (v.abs() >= Motion.flingSpeed) _step(v < 0 ? 1 : -1);
      },
      child: total == 0
          ? _NoBudget(
              book: book,
              spent: spent,
              month: month,
              current: current,
              onSet: () => _edit(allSpending),
            )
          : _Main(
              book: book,
              year: year,
              month: month,
              current: current,
              spent: spent,
              total: total,
              whole: whole,
              onEdit: () => _edit(allSpending),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      // Spending and budgets only: a price or a card change leaves it.
      listenable: book.watch(),
      builder: (context, _) {
        final YearMonth(:year, :month) = _month;
        final shown = budgetMonthOf(book, _month);
        final spent = shown.spent;
        final total = shown.total;
        final current = _month == _now;
        return HeadedList(
          padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s8),
          header: CenterHeader(BudgetWords.title, onBack: widget.nav.back),
          children: [
            _MonthRow(
              month: month,
              current: current,
              canBack: _months.canGoBack(_month),
              onPick: _pickMonth,
              onBack: () => _step(-1),
              onNext: () => _step(1),
              onToday: () => setState(() => _month = _now),
            ),
            const SizedBox(height: Space.s2),
            _monthCard(shown, year: year, month: month, current: current),
            if (total > 0) ...[
              const SizedBox(height: Space.s2),
              BudgetPaceCard(
                book: book,
                year: year,
                month: month,
                spent: spent,
                total: total,
              ),
            ],
            _LimitsHeading(month: month, current: current),
            CardGrid(
              gap: 10,
              fit: BudgetLimit.fitOf([
                for (final line in shown.lines)
                  BudgetLimit.figureOf(
                    book,
                    line.budget,
                    used: line.spent,
                    limit: line.allowance,
                  ),
              ]),
              [
                for (final line in shown.lines)
                  BudgetLimit(
                    book: book,
                    budget: line.budget,
                    used: line.spent,
                    limit: line.allowance,
                    onTap: () => _edit(line.budget.category),
                  ),
                _AddLimitCard(onTap: _addLimit),
              ],
            ),
          ],
        );
      },
    );
  }
}

/// The heading over the allowances: 分類與標籤額度, and on the right how
/// they are ordered this month or which month they are.
class _LimitsHeading extends StatelessWidget {
  const _LimitsHeading({required this.month, required this.current});

  final int month;

  /// Whether [month] is this month.
  final bool current;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(Space.s1, Space.s6, Space.s1, Space.s3),
    child: Row(
      children: [
        const Expanded(
          child: OneLine(
            BudgetWords.limitsHeading,
            style: TextStyle(
              fontSize: TextSize.heading,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        Text(
          current ? BudgetWords.overFirst : BudgetWords.monthName(month),
          style: mutedSmall,
        ),
      ],
    ),
  );
}

/// The last square of the allowances: tapped, it sets one for another
/// category or tag.
class _AddLimitCard extends StatelessWidget {
  const _AddLimitCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ColorCard(
    color: AppColors.faint,
    amount: 0.22,
    onTap: onTap,
    label: BudgetWords.addLimitLabel,
    padding: const EdgeInsets.symmetric(vertical: Space.s6),
    child: const Column(
      children: [
        GlyphIcon(Glyph.add, size: 24, color: AppColors.accent),
        SizedBox(height: Space.s2),
        Text(
          BudgetWords.addLimit,
          style: TextStyle(
            fontSize: TextSize.body,
            fontWeight: FontWeight.w800,
            color: AppColors.accent,
          ),
        ),
      ],
    ),
  );
}

/// 「11 月 ⌄」 big on the left, tapped to pick a month, and two round
/// buttons to step on the right, on one line as on 定期交易; 回到本月, when
/// another month is shown, between them, or under the month when the line
/// has no room for it (a narrow phone, large text): the arrows stay on the
/// month's line. At large text the month itself may wrap, never cut.
class _MonthRow extends StatelessWidget {
  const _MonthRow({
    required this.month,
    required this.current,
    required this.canBack,
    required this.onPick,
    required this.onBack,
    required this.onNext,
    required this.onToday,
  });

  final int month;
  final bool current;
  final bool canBack;
  final VoidCallback onPick;
  final VoidCallback onBack;
  final VoidCallback onNext;
  final VoidCallback onToday;

  @override
  Widget build(BuildContext context) {
    Widget round(Glyph glyph, String label, VoidCallback? onTap) => Padding(
      padding: const EdgeInsets.only(left: Space.s2),
      child: Material(
        color: onTap == null ? AppColors.paper : AppColors.surface,
        shape: const CircleBorder(),
        child: IconButton(
          tooltip: label,
          onPressed: onTap,
          icon: GlyphIcon(
            glyph,
            size: 20,
            color: onTap == null ? AppColors.faint : AppColors.ink,
          ),
        ),
      ),
    );
    // The arrows on the month's line, their middles lined up; 回到本月
    // between, or under them when the line has no room (MonthLine).
    return MonthLine(
      gap: Space.s2,
      month: ReadAsButton(
        label: BudgetWords.pickMonth(month),
        onTap: onPick,
        child: InkWell(
          onTap: onPick,
          borderRadius: BorderRadius.circular(Radii.medium),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              vertical: Space.s1,
              horizontal: Space.s1,
            ),
            // As wide as its words, so 回到本月 has the rest of the line.
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    BudgetWords.monthName(month),
                    style: const TextStyle(
                      fontSize: TextSize.big,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                const SizedBox(width: Space.s2),
                Transform.rotate(
                  angle: 1.5708,
                  child: const GlyphIcon(
                    Glyph.next,
                    size: 16,
                    color: AppColors.muted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      aside: current
          ? null
          : TextButton(
              onPressed: onToday,
              style: wordButton(
                AppColors.accent,
                fill: AppColors.selected,
                minimumSize: Size(0, Space.target),
                radius: Radii.largeIncreased,
              ),
              child: const Text(
                BudgetWords.backToThisMonth,
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
      arrows: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          round(Glyph.back, Words.previousMonth, canBack ? onBack : null),
          round(Glyph.next, Words.nextMonth, current ? null : onNext),
        ],
      ),
    );
  }
}

/// The main card: what is left, what is used of the total (with what came
/// over from last month), and the month's days as a bar.
class _Main extends StatelessWidget {
  const _Main({
    required this.book,
    required this.year,
    required this.month,
    required this.current,
    required this.spent,
    required this.total,
    required this.whole,
    required this.onEdit,
  });

  final BudgetsBook book;
  final int year;
  final int month;
  final bool current;
  final int spent;
  final int total;
  final Budget whole;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final service = book.reads.service;
    final carried = service.carriedIn(whole, year, month);
    final (passed, days) = service.daysGone(year, month);
    final next = YearMonth(year, month).addMonths(1);
    // What the month after was given of this one's (review 158, R158-7):
    // what is left of this month's own limit, not of what came over.
    final carriedOn = current
        ? 0
        : service.carriedIn(whole, next.year, next.month);
    return HeroCard(
      padding: const EdgeInsets.fromLTRB(
        Space.s4,
        Space.s4,
        Space.s3,
        Space.s4,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _head(
            budgetStatus(
              spent: spent,
              limit: total,
              warningPercent: whole.warning,
            ),
          ),
          Text.rich(
            TextSpan(
              children: [
                const TextSpan(text: BudgetWords.used),
                TextSpan(
                  text: book.money(spent),
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                TextSpan(
                  text:
                      '${BudgetWords.ofTotal(book.money(total))}'
                      '${carried > 0 ? BudgetWords.withCarried(book.money(carried)) : ''}'
                      '${current ? '' : BudgetWords.ended}',
                ),
              ],
            ),
            style: mutedBody,
          ),
          const SizedBox(height: Space.s2),
          DayBar(passed: current ? passed : days, days: days, today: current),
          const SizedBox(height: Space.s2),
          if (current)
            _dayMarks(passed, days)
          else if (carriedOn > 0)
            Text(
              BudgetWords.carriedTo(book.money(carriedOn), next.month),
              style: mutedSmall,
            ),
        ],
      ),
    );
  }

  /// 剩 or 超支 over what is left, and the button to change the total.
  Widget _head(BudgetStatus status) {
    final over = status is BudgetOver;
    const ink = AppColors.accent;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                '${BudgetWords.monthOf(month, current: current)}${book.looks.lead(status)}',
                style: TextStyle(
                  fontSize: TextSize.body,
                  fontWeight: FontWeight.w800,
                  color: over ? AppColors.negative : ink,
                ),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(
                  book.money(book.looks.figure(status)),
                  style: TextStyle(
                    fontSize: TextSize.big,
                    fontWeight: FontWeight.w800,
                    color: over ? AppColors.negative : AppColors.ink,
                  ),
                ),
              ),
            ],
          ),
        ),
        Material(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(Radii.large),
          child: IconButton(
            tooltip: BudgetWords.editTotal,
            onPressed: onEdit,
            icon: const GlyphIcon(
              Glyph.edit,
              size: 18,
              color: AppColors.accent,
            ),
          ),
        ),
      ],
    );
  }

  /// The first day, today and the last day under this month's bar: today
  /// in the middle, wrapped at large text rather than running off.
  Widget _dayMarks(int passed, int days) {
    return Row(
      children: [
        Text('$month/1', style: mutedSmall),
        Expanded(
          child: Text(
            BudgetWords.today(month, passed),
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: TextSize.small,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        Text('$month/$days', style: mutedSmall),
      ],
    );
  }
}

/// No total budget yet: what the month has cost, and 設定預算.
class _NoBudget extends StatelessWidget {
  const _NoBudget({
    required this.book,
    required this.spent,
    required this.month,
    required this.current,
    required this.onSet,
  });

  final BudgetsBook book;
  final int spent;
  final int month;
  final bool current;
  final VoidCallback onSet;

  @override
  Widget build(BuildContext context) {
    return HeroCard(
      padding: const EdgeInsets.fromLTRB(
        Space.s4,
        Space.s3,
        Space.s3,
        Space.s3,
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                OneLine(
                  BudgetWords.spentIn(
                    BudgetWords.monthOf(month, current: current),
                  ),
                  style: const TextStyle(
                    fontSize: TextSize.small,
                    fontWeight: FontWeight.w800,
                    color: AppColors.accent,
                  ),
                ),
                OneLine(
                  book.money(spent),
                  style: const TextStyle(
                    fontSize: TextSize.figure,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: Space.s2),
          FilledButton(
            onPressed: onSet,
            style: solidButton(
              _budgetColor,
              minimumSize: Size(0, Space.target),
              radius: Radii.large,
              padding: const EdgeInsets.symmetric(horizontal: Space.s4),
            ),
            child: const Text(
              BudgetWords.setBudget,
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
    );
  }
}

/// [month] of [book]'s budgets as the page shows it.
BudgetMonth budgetMonthOf(BudgetsBook book, YearMonth month) =>
    BudgetMonth.of(month, book: book.reads, service: book.reads.service);
