import 'dart:math' as math;

import 'package:core/time/utc_days.dart';
import 'package:design/design_system.dart';
import 'package:design/display/amount.dart';
import 'package:design/display/date.dart';
import 'package:design/glyphs.dart';
import 'package:design/shape.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/words/status_words.dart';
import 'package:flutter/material.dart';

import '../calc/recurring_schedule.dart';
import '../calc/recurring_totals.dart';
import '../model/words.dart';
import 'period_look.dart';
import 'recurring_looks.dart';
import 'recurring_rows.dart';

/// What a month is done with, folded into one line: 已入帳 3 筆 and what
/// they come to, with how many were let go and how many are not asked
/// for. A tap opens the rows under it, another folds them. Open from the
/// start when nothing is left to book, as there is nothing else to see.
class RecurringSettled extends StatefulWidget {
  const RecurringSettled({
    super.key,
    required this.scope,
    required this.agenda,
    required this.totals,
  });

  final RecurringScope scope;
  final MonthAgenda agenda;
  final RecurringTotals totals;

  @override
  State<RecurringSettled> createState() => _RecurringSettledState();
}

class _RecurringSettledState extends State<RecurringSettled> {
  /// As last tapped; null until then.
  bool? _tapped;

  RecurringScope get scope => widget.scope;
  MonthAgenda get agenda => widget.agenda;

  @override
  Widget build(BuildContext context) {
    final open = _tapped ?? agenda.open.isEmpty;
    final rows = [...agenda.booked, ...agenda.skipped, ...agenda.notAsked];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _line(open),
        if (open) ...[
          const SizedBox(height: Space.s1),
          for (final (i, x) in rows.indexed)
            _row(x, above: i > 0, below: i < rows.length - 1),
        ],
      ],
    );
  }

  Widget _line(bool open) {
    final counts = [
      if (agenda.booked case final list when list.isNotEmpty)
        RecurringWords.settledCount(StatusWords.booked, list.length),
      if (agenda.skipped case final list when list.isNotEmpty)
        RecurringWords.settledCount(StatusWords.skipped, list.length),
      if (agenda.notAsked case final list when list.isNotEmpty)
        RecurringWords.settledCount(RecurringWords.nothingToBook, list.length),
    ];
    final detail = [..._sums(scope.shown.money), ...counts.skip(1)].join(' · ');
    final said = [
      counts.first,
      ..._sums((n) => scope.shown.spoken(n, sense: AmountSense.plain)),
      ...counts.skip(1),
    ].join('，');
    void tap() => setState(() => _tapped = !open);
    final radius = BorderRadius.circular(Radii.large);
    return Semantics(
      button: true,
      expanded: open,
      onTap: tap,
      label: said,
      excludeSemantics: true,
      child: Material(
        color: AppColors.surface,
        borderRadius: radius,
        child: InkWell(
          borderRadius: radius,
          onTap: tap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: Controls.tall),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: Space.s3,
                vertical: Space.s2,
              ),
              child: Row(
                children: [
                  Expanded(
                    child: Wrap(
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: Space.s2,
                      children: [
                        Text(
                          counts.first,
                          style: const TextStyle(
                            fontSize: TextSize.body,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (detail.isNotEmpty)
                          KeepFigures(child: Text(detail, style: mutedSmall)),
                      ],
                    ),
                  ),
                  const SizedBox(width: Space.s2),
                  Transform.rotate(
                    angle: open ? math.pi / 2 : 0,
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
      ),
    );
  }

  /// What the booked days come to, spending and income apart, each only
  /// when there is some.
  List<String> _sums(String Function(int amount) write) {
    bool any(bool income) => agenda.booked.any((x) => x.item.income == income);
    int sum(bool income) => widget.totals.onDay(agenda.booked, income: income);
    return [
      if (any(false)) RecurringWords.spendingOf(write(sum(false))),
      if (any(true)) RecurringWords.incomeOf(write(sum(true))),
    ];
  }

  /// A day done with, in grey: one booked opens its entry, one let go has
  /// 恢復, and one not asked for says why.
  Widget _row(Due x, {required bool above, required bool below}) {
    final today = dayOf(scope.today);
    final booked = x.booked;
    final status = recurringLook(x.statusOn(today)).words;
    return RecurringLineRow(
      scope: scope,
      item: x.item,
      color: AppColors.faint,
      line: booked != null
          ? RecurringWords.line(status, formatDay(booked.date, today: today))
          : x.skipped
          ? RecurringWords.line(status, formatDay(x.day, today: today))
          : RecurringWords.notAsked,
      above: above,
      below: below,
      onTap: () => booked != null
          ? scope.nav.showEntry(booked)
          : scope.edit(context, item: x.item),
      actions: x.skipped
          ? Align(
              alignment: AlignmentDirectional.centerEnd,
              child: RecurringRestore(
                item: x.item,
                onPressed: () => scope.looks.refusalShown(
                  context,
                  () => scope.book.unskip(x.item, x.day),
                ),
              ),
            )
          : null,
    );
  }
}
