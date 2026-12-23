import 'package:design/design_system.dart';
import 'package:design/display/amount.dart';
import 'package:design/display/date.dart';
import 'package:design/shape.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/words/words.dart';
import 'package:flutter/material.dart';

import 'package:ledger_entries/model/recurring.dart';

import '../calc/recurring_schedule.dart';
import '../calc/subscriptions.dart' show perMonth;
import '../model/words.dart';
import 'period_look.dart';
import 'recurring_looks.dart';

/// A day still to book on the month's line: the item in the page's
/// orange, 到期 in red once its day has come, and 略過 beside 入帳 when it
/// may be booked now ([MonthAgenda.offers]), on a deeper tint.
class RecurringDayRow extends StatelessWidget {
  const RecurringDayRow({
    super.key,
    required this.scope,
    required this.due,
    required this.today,
    required this.above,
    required this.below,
    required this.onTap,
    this.actions,
  });

  final RecurringScope scope;
  final Due due;
  final DateTime today;
  final bool above;
  final bool below;
  final VoidCallback onTap;

  /// What 略過 and 入帳 do; null when neither is offered.
  final ({VoidCallback skip, VoidCallback book})? actions;

  @override
  Widget build(BuildContext context) {
    final item = due.item;
    final late = due.dueOn(today);
    final account = scope.book.accountOf(item.account).name;
    return RecurringLineRow(
      scope: scope,
      item: item,
      color: ToolColors.recurring,
      // Its day is the heading over it.
      line: late
          ? RecurringWords.line(
              recurringLook(due.statusOn(today)).words,
              account,
            )
          : account,
      late: late,
      above: above,
      below: below,
      onTap: onTap,
      actions: switch (actions) {
        null => null,
        (:final skip, :final book) => Row(
          children: [
            Expanded(
              child: _button(
                RecurringWords.skipDay,
                PressColors.raised,
                skip,
                ink: pressInk(deepOf(ToolColors.recurring)),
                key: Keys.recurringSkip(item.id, due.day),
              ),
            ),
            const SizedBox(width: Space.s2),
            Expanded(
              child: _button(RecurringWords.book, ToolColors.recurring, book),
            ),
          ],
        ),
      },
    );
  }

  Widget _button(
    String words,
    Color fill,
    VoidCallback onPressed, {
    Color? ink,
    Key? key,
  }) => FilledButton(
    key: key,
    onPressed: onPressed,
    style: solidButton(
      fill,
      ink: ink,
      radius: Radii.medium,
      padding: const EdgeInsets.symmetric(horizontal: Space.s3),
    ),
    child: Text(
      words,
      semanticsLabel: RecurringWords.actOn(words, due.item.name),
      style: const TextStyle(fontWeight: FontWeight.w800),
    ),
  );
}

/// An item on the month's line: its category's mark in [color], its name
/// over [line], its amount, and [actions] under them. With large text the
/// amount goes under the words.
class RecurringLineRow extends StatelessWidget {
  const RecurringLineRow({
    super.key,
    required this.scope,
    required this.item,
    required this.color,
    required this.line,
    required this.above,
    required this.below,
    required this.onTap,
    this.late = false,
    this.actions,
  });

  final RecurringScope scope;
  final Recurring item;
  final Color color;
  final String line;

  /// Its day has come and it is not booked: [line] in red.
  final bool late;
  final bool above;
  final bool below;
  final VoidCallback onTap;
  final Widget? actions;

  @override
  Widget build(BuildContext context) {
    return TimelineRecord.custom(
      leading: RoundIcon(
        scope.glyphOf(item),
        _grey ? AppColors.muted : color,
        size: IconTile.small,
      ),
      color: color,
      // Told apart from the days it only shows.
      tint: actions != null && !_grey ? 0.28 : 0.14,
      body: Semantics(
        button: true,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            _NameAndAmount(scope, item, grey: _grey),
            KeepFigures(
              child: Text(
                line,
                style: late
                    ? mutedSmall.copyWith(
                        fontWeight: FontWeight.w700,
                        color: deepOf(AppColors.negative),
                      )
                    : mutedSmall,
              ),
            ),
            if (largeText(context)) _RecurringAmount(scope, item, grey: _grey),
          ],
        ),
      ),
      actions: actions,
      onTap: onTap,
      above: above,
      below: below,
    );
  }

  bool get _grey => color == AppColors.faint;
}

/// [item]'s name with its amount at the end of the line, so what is under
/// them has the whole width. With large text the name alone: the amount
/// goes under the rest ([_RecurringAmount]), where a figure such as 3/15
/// beside it would have no room on a small phone (review 128).
class _NameAndAmount extends StatelessWidget {
  const _NameAndAmount(this.scope, this.item, {required this.grey});

  final RecurringScope scope;
  final Recurring item;
  final bool grey;

  @override
  Widget build(BuildContext context) {
    final name = WholeText(
      item.name,
      lines: 2,
      style: const TextStyle(
        fontSize: TextSize.body,
        fontWeight: FontWeight.w700,
      ),
    );
    if (largeText(context)) return name;
    return Row(
      children: [
        Expanded(child: name),
        const SizedBox(width: Space.s2),
        _RecurringAmount(scope, item, grey: grey),
      ],
    );
  }
}

/// [item]'s amount in its account's currency: an income in green, others
/// in ink.
class _RecurringAmount extends StatelessWidget {
  const _RecurringAmount(this.scope, this.item, {required this.grey});

  final RecurringScope scope;
  final Recurring item;

  /// Nothing more to do for it, or paused: an income is not told apart.
  final bool grey;

  @override
  Widget build(BuildContext context) => KeepFigures(
    child: Text(
      scope.amountOf(item),
      semanticsLabel: scope.spokenOf(item),
      style: TextStyle(
        fontSize: TextSize.title,
        fontWeight: FontWeight.w700,
        // A step deeper, to read on the deeper tint of a row to act on.
        color: item.income && !grey
            ? deepOf(AppColors.positive)
            : AppColors.ink,
      ),
    ),
  );
}

/// An item as one card (全部項目, 已暫停): its mark, its name and amount,
/// how often and from where beside the next date, and what it costs a year
/// ([yearly] of [total]); [trailing] after it all.
class RecurringRow extends StatelessWidget {
  const RecurringRow({
    super.key,
    required this.scope,
    required this.item,
    required this.onTap,
    this.grey = false,
    this.trailing,
    this.yearly,
    this.total = 0,
  });

  final RecurringScope scope;
  final Recurring item;
  final VoidCallback onTap;
  final bool grey;
  final Widget? trailing;

  /// What it costs a year, out of the [total] of them all; null when that
  /// is not counted (income, or a currency with no rate).
  final int? yearly;
  final int total;

  @override
  Widget build(BuildContext context) {
    final color = grey ? AppColors.faint : ToolColors.recurring;
    final next = grey
        ? ''
        : switch (scope.book.nextDate(item)) {
            final d? => formatDay(d, today: scope.today),
            null => '',
          };
    final rhythm = rhythmOf(item);
    return ColorCard(
      color: color,
      amount: 0.14,
      radius: Radii.large,
      onTap: onTap,
      controlsInside: trailing != null,
      label: [
        RecurringWords.rowLabel(
          item.name,
          RecurringWords.line(rhythm, scope.book.accountOf(item.account).name),
          next,
        ),
        ..._yearParts(
          (n) => scope.shown.spoken(n, sense: AmountSense.plain),
          monthly: true,
        ),
      ].join('，'),
      spoken: scope.spokenOf(item),
      padding: const EdgeInsets.fromLTRB(
        Space.s2,
        Space.s2,
        Space.s3,
        Space.s2,
      ),
      child: Row(
        children: [
          RoundIcon(
            scope.glyphOf(item),
            grey ? AppColors.muted : color,
            size: IconTile.row,
          ),
          const SizedBox(width: Space.s3),
          // Read in the card's label already.
          Expanded(
            child: ExcludeSemantics(child: _words(context, rhythm, next)),
          ),
          if (trailing case final t?) ...[const SizedBox(width: Space.s2), t],
        ],
      ),
    );
  }

  /// 一年 12,000 and 佔 8%, each amount written by [write], and read out
  /// with 每月 1,000 between them ([monthly]) when that is not the amount
  /// beside it already. None for an item not counted.
  List<String> _yearParts(
    String Function(int amount) write, {
    bool monthly = false,
  }) {
    final yearly = this.yearly;
    if (yearly == null) return const [];
    final aMonth = perMonth(yearly);
    return [
      RecurringWords.aYear(write(yearly)),
      if (monthly && aMonth != scope.book.worth(item))
        RecurringWords.aMonth(write(aMonth)),
      RecurringWords.shareOf(wholePercent(yearly, total)),
    ];
  }

  /// The name beside the amount, its [rhythm] beside the [next] date, and
  /// what a year of it costs across the whole card, where every figure has
  /// room. The account is on the item's own form, and read out here.
  Widget _words(BuildContext context, String rhythm, String next) {
    final yearly = _yearParts(scope.shown.money);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _NameAndAmount(scope, item, grey: grey),
        // The next date goes under the rest where both do not fit a line.
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: Space.s2,
          children: [
            KeepFigures(child: Text(rhythm, style: mutedSmall)),
            if (next.isNotEmpty)
              KeepFigures(
                child: Text(
                  RecurringWords.next(next),
                  style: mutedSmall.copyWith(
                    fontWeight: FontWeight.w700,
                    color: deepOf(ToolColors.recurring),
                  ),
                ),
              ),
          ],
        ),
        // Each part whole on its line: never 佔 on one and 6% on the next.
        Wrap(
          spacing: Space.s1,
          children: [
            for (final (i, part) in yearly.indexed)
              Text(
                i < yearly.length - 1 ? '$part ·' : part,
                style: mutedCaption,
              ),
          ],
        ),
        if (largeText(context)) _RecurringAmount(scope, item, grey: grey),
      ],
    );
  }
}

/// 恢復 on a day let go or a paused item.
class RecurringRestore extends StatelessWidget {
  const RecurringRestore({
    super.key,
    required this.item,
    required this.onPressed,
  });

  final Recurring item;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => FilledButton(
    onPressed: onPressed,
    style: solidButton(
      PressColors.raised,
      ink: pressInk(deepOf(ToolColors.recurring)),
      radius: Radii.medium,
      padding: const EdgeInsets.symmetric(horizontal: Space.s3),
    ),
    child: Text(
      Words.unarchive,
      semanticsLabel: RecurringWords.actOn(Words.unarchive, item.name),
      style: const TextStyle(fontWeight: FontWeight.w800),
    ),
  );
}
