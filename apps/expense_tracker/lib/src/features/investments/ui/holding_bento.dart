import 'package:flutter/material.dart';

import '../../../../design_system/display/amount.dart';
import '../../../core/design_system/theme.dart';
import '../../../core/design_system/design_system.dart';
import '../../../core/ledger/ledger.dart';
import 'investments.dart' show returnsOf, yearlyRate;
import '../../../core/widgets/shown_amounts.dart';
import '../../../core/design_system/spacing.dart';
import 'holding_page.dart';

/// A block of the holding's bento: a label, a big figure and a line or
/// two, on [color]'s tint.
class _Bento extends StatelessWidget {
  const _Bento({
    required this.color,
    required this.label,
    required this.value,
    required this.lines,
    this.amounts = const [],
    this.hidden = false,
  });

  final Color color;
  final String label;
  final String value;
  final List<String> lines;

  /// The amount with a sign in [value], then in each of [lines] (null
  /// for none), read out in words ([readOut]); hidden while [hidden].
  final List<int?> amounts;
  final bool hidden;

  String? _said(String text, int i) => switch (amounts.elementAtOrNull(i)) {
    final a? => readOut(text, a, hidden: hidden),
    null => null,
  };

  @override
  Widget build(BuildContext context) {
    final ink = deepOf(color);
    return ColorCard(
      color: color,
      amount: 0.22,
      padding: const EdgeInsets.fromLTRB(
        Space.s4,
        Space.s3,
        Space.s3,
        Space.s3,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: TextSize.small,
              fontWeight: FontWeight.w800,
              color: ink,
            ),
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: Alignment.centerLeft,
            child: Text(
              value,
              semanticsLabel: _said(value, 0),
              style: const TextStyle(
                fontSize: TextSize.large,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          for (final (i, line) in lines.indexed)
            Text(
              line,
              semanticsLabel: _said(line, i + 1),
              style: TextStyle(fontSize: TextSize.caption, color: ink),
            ),
        ],
      ),
    );
  }
}

/// The holding's bento: what [held] made and what it is worth now side by
/// side, over its 股息.
Widget holdingBento(Ledger ledger, String code, Holding held, bool quoted) {
  final tone = AppColors.ofMarket(held.gain);
  final returns = returnsOf(ledger);
  final rate = returns.rate(code: code);
  final next = returns.nextDividend(code);
  return Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      CardGrid(gap: 10, [
        _Bento(
          color: tone,
          label: held.gain < 0 ? '賠了' : '賺了',
          value: ledger.orDots(signed(held.gain)),
          amounts: [held.gain],
          hidden: ledger.amounts.hidden,
          lines: [
            '${percentOf(held.gain, held.cost)}'
                '${rate == null ? '' : ' · 年化 ${yearlyRate(rate)}'}',
          ],
        ),
        _Bento(
          color: AppColors.faint,
          label: '現在值',
          value: ledger.orDots(groupDigits(held.value)),
          lines: [
            '${ledger.orDots(groupDigits(held.shares))} 股 · '
                '成本 ${ledger.orDots(groupDigits(held.cost))}',
            if (quoted) '今天 ${ledger.orDots(signed(held.change))}',
          ],
          amounts: [null, null, if (quoted) held.change],
          hidden: ledger.amounts.hidden,
        ),
      ]),
      const SizedBox(height: Space.s2),
      HoldingDividendCard(
        ledger: ledger,
        total: held.dividends,
        next: next,
        months: returns.payingMonths(code),
        realized: held.realized,
      ),
    ],
  );
}
