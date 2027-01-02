import 'dart:async';

import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:design/shape.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

import '../calc/draw_period.dart';
import '../calc/period_check.dart';
import '../model/words.dart';
import 'lottery_scope.dart';

/// What came of a period, on gold: what its invoices won and how long it
/// can be claimed, or that none did. On grey while there is nothing to
/// tell: no invoices, not drawn yet, or its numbers not here, with a way
/// to get them.
class ResultCard extends StatelessWidget {
  const ResultCard({
    super.key,
    required this.scope,
    required this.check,
    required this.onType,
  });

  final LotteryScope scope;
  final PeriodCheck check;

  /// Opens the form the numbers are typed in.
  final VoidCallback onType;

  DrawPeriod get _period => check.period;

  /// Whether there is a result: invoices, and numbers to hold them to.
  bool get _told => check.isChecked && check.invoices.isNotEmpty;

  static const _big = TextStyle(
    fontSize: TextSize.big,
    fontWeight: FontWeight.w800,
  );
  static const _plain = TextStyle(
    fontSize: TextSize.heading,
    fontWeight: FontWeight.w800,
  );

  @override
  Widget build(BuildContext context) => _told
      ? ColorCard(
          color: ToolColors.lottery,
          amount: 0.24,
          radius: Radii.largeIncreased,
          padding: const EdgeInsets.symmetric(
            horizontal: Space.s4,
            vertical: Space.s3,
          ),
          child: _columns(check.wins.isEmpty ? _nothing() : _won()),
        )
      : GroupBox(
          child: _columns(
            check.isChecked
                ? _noInvoices()
                : _period.isDrawnBy(scope.today)
                ? _noNumbers()
                : _notDrawn(),
          ),
        );

  Widget _columns(List<Widget> children) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: children,
  );

  List<Widget> _won() {
    final left = scope.claimDaysLeft(_period);
    return [
      Row(
        children: [
          const SquareIcon(
            Glyph.trophy,
            ToolColors.lottery,
            size: IconTile.small,
          ),
          const SizedBox(width: Space.s2),
          // What they come to beside how many, or under it with large text.
          Expanded(
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: Space.s2,
              children: [
                Text(
                  LotteryWords.wins(check.wins.length),
                  style: TextStyle(
                    fontSize: TextSize.title,
                    fontWeight: FontWeight.w800,
                    color: deepOf(ToolColors.lottery),
                  ),
                ),
                OneLine(
                  scope.money(check.won),
                  semanticsLabel: scope.spoken(check.won),
                  style: _big,
                ),
              ],
            ),
          ),
        ],
      ),
      Text(
        left == null
            ? LotteryWords.over
            : _period.claimFrom.isAfter(scope.today)
            ? LotteryWords.line([
                LotteryWords.claimFrom(_period.claimFrom),
                LotteryWords.claimUntil(scope.claimUntil(_period)),
              ])
            : LotteryWords.line([
                LotteryWords.claimUntil(scope.claimUntil(_period)),
                left == 0 ? LotteryWords.lastDay : LotteryWords.inDays(left),
              ]),
        style: mutedSmall,
      ),
    ];
  }

  List<Widget> _nothing() => const [Text(LotteryWords.noWin, style: _plain)];

  List<Widget> _noInvoices() => const [
    Text(LotteryWords.noInvoices, style: _plain),
    Text(LotteryWords.from, style: mutedSmall),
  ];

  /// The invoices there are so far have a row of their own under it.
  List<Widget> _notDrawn() => [
    const Text(LotteryWords.waits, style: _plain),
    Text(
      LotteryWords.line([
        LotteryWords.drawsOn(_period.drawnOn),
        LotteryWords.inDays(_period.drawnOn.difference(scope.today).inDays),
      ]),
      style: mutedSmall,
    ),
    if (check.invoices.isEmpty)
      const Text(LotteryWords.from, style: mutedSmall),
  ];

  /// Why the numbers are not here, then 重新下載 and 自己輸入.
  List<Widget> _noNumbers() => [
    Text(
      scope.book.fetching ? LotteryWords.looking : LotteryWords.noNumbers,
      style: _plain,
    ),
    if (!scope.book.fetching)
      Text(
        scope.book.problem ??
            (_period.drawnOn == scope.today
                ? LotteryWords.outToday
                : LotteryWords.notListed),
        style: mutedSmall,
      ),
    const SizedBox(height: Space.s3),
    Row(
      children: [
        if (scope.book.canFetch) ...[
          Expanded(
            child: ActionButton(
              icon: Glyph.download,
              label: LotteryWords.download,
              solid: true,
              onTap: () => unawaited(scope.book.fetch(force: true)),
            ),
          ),
          const SizedBox(width: Space.s2),
        ],
        Expanded(
          child: ActionButton(
            icon: Glyph.edit,
            label: LotteryWords.typeIn,
            onTap: onType,
          ),
        ),
      ],
    ),
  ];
}
