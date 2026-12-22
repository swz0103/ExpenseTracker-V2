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
import 'next_draw.dart' show collectedWords;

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
    final left = _period.claimDaysLeft(scope.today);
    return [
      Row(
        children: [
          const SquareIcon(
            Glyph.trophy,
            ToolColors.lottery,
            size: IconTile.small,
          ),
          const SizedBox(width: Space.s2),
          Expanded(
            child: Text(
              LotteryWords.wonIn(_period),
              style: TextStyle(
                fontSize: TextSize.body,
                fontWeight: FontWeight.w700,
                color: deepOf(ToolColors.lottery),
              ),
            ),
          ),
        ],
      ),
      const SizedBox(height: Space.s1),
      OneLine(
        scope.money(check.won),
        semanticsLabel: scope.spoken(check.won),
        style: _big,
      ),
      Text(
        LotteryWords.line([
          LotteryWords.wins(check.wins.length),
          LotteryWords.checked(check.invoices.length),
        ]),
        style: mutedSmall,
      ),
      Text(
        left == null
            ? LotteryWords.over
            : LotteryWords.line([
                if (_period.claimFrom.isAfter(scope.today))
                  LotteryWords.claimFrom(_period.claimFrom),
                LotteryWords.claimUntil(_period.claimUntil),
                left == 0 ? LotteryWords.lastDay : LotteryWords.inDays(left),
              ]),
        style: mutedSmall,
      ),
    ];
  }

  List<Widget> _nothing() => [
    Text(LotteryWords.noWin(_period), style: _plain),
    Text(LotteryWords.checked(check.invoices.length), style: mutedSmall),
  ];

  List<Widget> _noInvoices() => const [
    Text(LotteryWords.noInvoices, style: _plain),
    Text(LotteryWords.from, style: mutedSmall),
  ];

  List<Widget> _notDrawn() {
    final invoices = check.invoices;
    return [
      Text(LotteryWords.waits(_period), style: _plain),
      Text(
        LotteryWords.line([
          LotteryWords.drawsOn(_period.drawnOn),
          LotteryWords.inDays(_period.drawnOn.difference(scope.today).inDays),
        ]),
        style: mutedSmall,
      ),
      Text(
        invoices.isEmpty
            ? LotteryWords.noneYet
            : collectedWords(scope, invoices),
        semanticsLabel: invoices.isEmpty
            ? null
            : collectedWords(scope, invoices, spoken: true),
        style: mutedSmall,
      ),
      const Text(LotteryWords.from, style: mutedCaption),
    ];
  }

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
