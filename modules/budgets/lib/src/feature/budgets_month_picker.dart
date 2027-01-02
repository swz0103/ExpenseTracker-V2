import 'package:core/foundation_values.dart' show YearMonth;
import 'package:ledger_budgets/src/model/words.dart';
import 'package:flutter/material.dart';

import 'package:design/display/amount.dart';

import 'package:design/words/status_words.dart';

import 'package:design/glyphs.dart';

import 'package:design/theme.dart';
import 'package:design/design_system.dart';

import 'package:ledger_entries/model/budget.dart' show allInvesting;
import 'package:ledger_entries/rules.dart' show lineOf;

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
  /// its day moves on: a rebuild reads none of them again.
  /// The book is in the key as itself too: another book's
  /// revision may be the same number.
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
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s5),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          YearRow(
            year: _year,
            first: widget.first.year,
            last: widget.last.year,
            onChanged: (year) => setState(() => _year = year),
          ),
          const SizedBox(height: Space.s2),
          CardGrid(columns: 4, gap: 8, [
            for (final month in _shownMonths) _monthCell(context, month),
          ]),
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
    final share = total == 0 ? null : percent(sums.spent, total);
    return PeriodCard(
      BudgetWords.monthName(m),
      // A line even with nothing to say: the cards stay as tall.
      under: !on || share == null
          ? ' '
          : status is BudgetOver
          ? StatusWords.over
          : '$share%',
      underTone: switch (status) {
        BudgetOver() => AppColors.negative,
        BudgetNear() => AppColors.goldText,
        _ => AppColors.muted,
      },
      chosen: month == widget.chosen,
      onTap: on ? () => Navigator.of(context).pop(month) : null,
    );
  }
}

/// 幫哪個設額度: what has none yet, buying shares (投資買進) and the
/// spending categories as squares, the tags as chips.
class BudgetAddLimit extends StatelessWidget {
  const BudgetAddLimit({super.key, required this.book});

  final BudgetsBook book;

  @override
  Widget build(BuildContext context) {
    final categories = [
      for (final c in book.reads.spendingCategories)
        if (book.reads.budgetFor(c.name).limit == 0) c,
    ];
    final investing = book.reads.budgetFor(allInvesting).limit == 0;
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
          if (investing || categories.isNotEmpty) ...[
            const RuleHead(Words.category),
            CardGrid(columns: 4, gap: 8, [
              for (final key in [
                if (investing) allInvesting,
                for (final c in categories) c.name,
              ])
                _Choice(
                  face: book.faceOf(key),
                  onTap: () => Navigator.of(context).pop(key),
                ),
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

/// 哪些不算進總預算: the spending categories as squares, those left out
/// solid; 完成 gives them back. One under a category left out goes with it.
/// One left out and archived since is still left out, so it is under
/// 已封存, to be counted again.
class BudgetLeaveOut extends StatefulWidget {
  const BudgetLeaveOut({super.key, required this.book, required this.outside});

  final BudgetsBook book;

  /// The categories left out as the form has them.
  final Set<String> outside;

  @override
  State<BudgetLeaveOut> createState() => _BudgetLeaveOutState();
}

class _BudgetLeaveOutState extends State<BudgetLeaveOut> {
  late final _outside = {...widget.outside};

  /// The archived ones left out, in the book or as the form has them: one
  /// counted again stays here until that is saved.
  late final List<String> _archived = [
    for (final name in {...widget.book.reads.outside, ...widget.outside})
      if (widget.book.reads.category(name).archived) name,
  ];

  /// Whether [name] sits under a category left out.
  bool _goesAlong(String name) =>
      lineOf(name, widget.book.reads.parentOf).skip(1).any(_outside.contains);

  @override
  Widget build(BuildContext context) {
    final book = widget.book;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Center(
            child: Text(
              BudgetWords.leaveOutTitle,
              style: TextStyle(
                fontSize: TextSize.heading,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          const SizedBox(height: Space.s3),
          _squares([for (final c in book.reads.spendingCategories) c.name]),
          if (_archived.isNotEmpty) ...[
            const RuleHead(Words.archivedHead),
            _squares(_archived),
          ],
          const SizedBox(height: Space.s4),
          const Text(
            BudgetWords.leaveOutHint,
            textAlign: TextAlign.center,
            style: mutedSmall,
          ),
          const SizedBox(height: Space.s4),
          PanelButton(
            Words.done,
            color: AppColors.accent,
            onTap: () => Navigator.of(context).pop(_outside),
          ),
        ],
      ),
    );
  }

  Widget _squares(List<String> names) => CardGrid(columns: 4, gap: 8, [
    for (final name in names)
      _Choice(
        face: widget.book.faceOf(name),
        chosen: _outside.contains(name) || _goesAlong(name),
        onTap: _goesAlong(name)
            ? null
            : () => setState(() => _outside.remove(name) || _outside.add(name)),
      ),
  ]);
}

/// A category (or 投資買進) to pick, as a square of its colour with its
/// icon and name, solid when [chosen] among several.
class _Choice extends StatelessWidget {
  const _Choice({required this.face, required this.onTap, this.chosen});

  final BudgetFace face;
  final VoidCallback? onTap;

  /// Whether it is picked, where several may be; null where a tap picks
  /// one and closes.
  final bool? chosen;

  @override
  Widget build(BuildContext context) {
    final color = shownColor(face.color);
    final solid = chosen ?? false;
    final card = ColorCard(
      color: color,
      ground: solid ? solidFill(color) : null,
      radius: Radii.large,
      label: face.name,
      onTap: onTap,
      padding: const EdgeInsets.symmetric(
        vertical: Space.s2,
        horizontal: Space.half,
      ),
      child: Column(
        children: [
          GlyphIcon(
            face.glyph,
            size: 26,
            color: solid ? solidInk(color) : color,
            tinted: !solid,
          ),
          const SizedBox(height: Space.s2),
          WholeText(
            face.name,
            style: TextStyle(
              fontSize: TextSize.small,
              fontWeight: FontWeight.w700,
              color: solid ? solidInk(color) : deepOf(color),
            ),
          ),
        ],
      ),
    );
    return chosen == null
        ? card
        : MergeSemantics(
            child: Semantics(selected: solid, child: card),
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
