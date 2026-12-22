import 'package:core/foundation_values.dart' show YearMonth;
import 'package:ledger_budgets/src/model/words.dart';
import 'package:flutter/material.dart';

import 'package:design/display/amount.dart';

import 'package:design/words/status_words.dart';

import 'package:design/glyphs.dart';

import 'package:design/theme.dart';
import 'package:design/design_system.dart';

import 'package:ledger_accounts/model.dart' show Category;

import '../calc/budget_month.dart';
import '../model/budget_book.dart';
import '../calc/budget_status.dart';
import 'budgets_book.dart';

import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/words/words.dart';

import 'budgets_page.dart';

/// A year of months, each saying how much of its whole budget was used:
/// red when over, gold from the budget's own warning share (提醒比例).
class BudgetMonthPicker extends StatefulWidget {
  const BudgetMonthPicker({
    super.key,
    required this.book,
    required this.chosen,
    required this.first,
    required this.last,
  });

  final BudgetsBook book;
  final YearMonth chosen;
  final YearMonth first;
  final YearMonth last;

  @override
  State<BudgetMonthPicker> createState() => _MonthPickerState();
}

class _MonthPickerState extends State<BudgetMonthPicker> {
  late var _year = widget.chosen.year;

  /// The shown year's twelve months, kept until the year, the book or
  /// its day moves on: a rebuild reads none of them again (review 101,
  /// R101-10). The book is in the key as itself too: another book's
  /// revision may be the same number (review 117, R117-4).
  List<BudgetMonth> _months = const [];
  (int, int, DateTime, BudgetBook)? _monthsFor;

  List<BudgetMonth> get _shownMonths {
    final reads = widget.book.reads;
    final key = (_year, reads.revision, reads.today, reads);
    if (_monthsFor != key) {
      _monthsFor = key;
      _months = [
        for (var m = 1; m <= DateTime.monthsPerYear; m++)
          budgetMonthOf(widget.book, YearMonth(_year, m)),
      ];
    }
    return _months;
  }

  @override
  Widget build(BuildContext context) {
    Widget arrow(Glyph glyph, String label, bool on, int by) => FaceIconButton(
      glyph: glyph,
      label: label,
      color: AppColors.ink,
      face: on ? PressColors.choice : AppColors.paper,
      radius: Radii.full,
      onPressed: on ? () => setState(() => _year += by) : null,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s5),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              arrow(
                Glyph.back,
                BudgetWords.previousYear,
                _year > widget.first.year,
                -1,
              ),
              Expanded(
                child: Text(
                  '$_year',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: TextSize.heading,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
              arrow(
                Glyph.next,
                BudgetWords.nextYear,
                _year < widget.last.year,
                1,
              ),
            ],
          ),
          const SizedBox(height: Space.s4),
          CardGrid(columns: 4, gap: 8, [
            for (final month in _shownMonths) _monthCell(context, month),
          ]),
          const SizedBox(height: Space.s3),
          const Text(
            BudgetWords.pickerHint,
            textAlign: TextAlign.center,
            style: mutedSmall,
          ),
        ],
      ),
    );
  }

  Widget _monthCell(BuildContext context, BudgetMonth sums) {
    final month = sums.month;
    final m = month.month;
    final on =
        month.compareTo(widget.first) >= 0 && month.compareTo(widget.last) <= 0;
    final total = sums.total;
    // Over and near are decided by the budget rules on the amounts:
    // 50,174 of 50,000 is over, though its rounded share is 100%.
    final status = sums.status;
    final over = status is BudgetOver;
    final share = total == 0 ? null : percent(sums.spent, total);
    final chosen = month == widget.chosen;
    final tone = switch (status) {
      BudgetOver() => AppColors.negative,
      BudgetNear() => AppColors.goldText,
      _ => AppColors.muted,
    };
    final pick = on ? () => Navigator.of(context).pop(month) : null;
    return ReadAsButton(
      selected: chosen,
      enabled: on,
      label: BudgetWords.monthName(m),
      onTap: pick,
      child: Material(
        color: pickedFill(
          AppColors.accent,
          picked: chosen,
          rest: chosen ? AppColors.selected : AppColors.surface,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.large),
          side: chosen && !Shade.dark
              ? const BorderSide(color: AppColors.accent, width: 2)
              : BorderSide.none,
        ),
        child: InkWell(
          borderRadius: BorderRadius.circular(Radii.large),
          onTap: pick,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.s2),
            child: Column(
              children: [
                Text(
                  BudgetWords.monthName(m),
                  style: TextStyle(
                    fontSize: TextSize.title,
                    fontWeight: FontWeight.w800,
                    color: pickedInk(
                      AppColors.accent,
                      picked: chosen,
                      rest: on ? AppColors.ink : AppColors.faint,
                    ),
                  ),
                ),
                Text(
                  !on || share == null
                      ? ' '
                      : over
                      ? StatusWords.over
                      : '$share%',
                  style: TextStyle(
                    fontSize: TextSize.small,
                    fontWeight: FontWeight.w700,
                    color: pickedInk(
                      AppColors.accent,
                      picked: chosen,
                      rest: tone,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 幫哪個設額度: the spending categories without one, as squares, and the
/// tags without one, as chips.
class BudgetAddLimit extends StatelessWidget {
  const BudgetAddLimit({super.key, required this.book});

  final BudgetsBook book;

  @override
  Widget build(BuildContext context) {
    final categories = [
      for (final c in book.reads.spendingCategories)
        if (book.reads.budgetFor(c.name).limit == 0) c,
    ];
    final tags = [
      for (final tag in book.reads.tags)
        if (book.reads.budgetFor('#$tag').limit == 0) tag,
    ];
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Center(
            child: Text(
              BudgetWords.addLimitTitle,
              style: TextStyle(
                fontSize: TextSize.heading,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          if (categories.isNotEmpty) ...[
            const RuleHead(Words.category),
            CardGrid(columns: 4, gap: 8, [
              for (final c in categories)
                _CategoryChoice(category: c, glyph: book.glyphOf(c.icon)),
            ]),
          ],
          if (tags.isNotEmpty) ...[
            const RuleHead(Words.tag),
            _TagChoices(tags: tags),
          ],
          const SizedBox(height: Space.s4),
          const Text(
            BudgetWords.addLimitHint,
            textAlign: TextAlign.center,
            style: mutedSmall,
          ),
        ],
      ),
    );
  }
}

/// A category to give an allowance, as a square of its colour with its
/// icon and name; a tap picks it.
class _CategoryChoice extends StatelessWidget {
  const _CategoryChoice({required this.category, required this.glyph});

  final Category category;

  /// The category's icon.
  final Glyph glyph;

  @override
  Widget build(BuildContext context) {
    return ColorCard(
      color: shownColor(Color(category.color)),
      radius: Radii.large,
      label: category.name,
      onTap: () => Navigator.of(context).pop(category.name),
      padding: const EdgeInsets.symmetric(
        vertical: Space.s2,
        horizontal: Space.half,
      ),
      child: Column(
        children: [
          GlyphIcon(glyph, size: 26, color: shownColor(Color(category.color))),
          const SizedBox(height: Space.s2),
          WholeText(
            category.name,
            style: TextStyle(
              fontSize: TextSize.small,
              fontWeight: FontWeight.w700,
              color: deepOf(shownColor(Color(category.color))),
            ),
          ),
        ],
      ),
    );
  }
}

/// The tags to give an allowance, each as a chip; a tap picks it.
class _TagChoices extends StatelessWidget {
  const _TagChoices({required this.tags});

  final List<String> tags;

  @override
  Widget build(BuildContext context) {
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final tag in tags)
          ActionChip(
            backgroundColor: PressColors.choice,
            side: BorderSide.none,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(Radii.large),
            ),
            label: Text(
              '#$tag',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
            onPressed: () => Navigator.of(context).pop('#$tag'),
          ),
      ],
    );
  }
}
