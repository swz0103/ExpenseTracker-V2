import 'package:core/foundation_values.dart' show Currency;
import 'package:design/design_system.dart';
import 'package:design/display/amount.dart' show currencyLabel, currencyName;
import 'package:design/glyphs.dart';
import 'package:design/places/flag_mark.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

import '../calc/exchange.dart';
import '../model/words.dart';

/// The two ends of an exchange, as those of a transfer are drawn: the sum
/// on the left, tapped to type another, what it is in the other currency
/// on the right, and between them the button that turns them round.
class ExchangeEnds extends StatelessWidget {
  const ExchangeEnds({
    super.key,
    required this.asked,
    required this.worth,
    required this.onSum,
    required this.onSwap,
  });

  final Exchange asked;

  /// What one unit of the foreign currency is worth; null for no rate.
  final double? worth;
  final VoidCallback onSum;
  final VoidCallback onSwap;

  @override
  Widget build(BuildContext context) {
    final worth = this.worth;
    final large = largeText(context);
    final home = _End(
      code: null,
      sum: asked.back ? _got(worth) : RateWords.typed(asked.hundredths),
      onTap: asked.back ? null : onSum,
      last: asked.back && !large,
    );
    final away = _End(
      code: asked.code,
      sum: asked.back ? RateWords.typed(asked.hundredths) : _got(worth),
      onTap: asked.back ? onSum : null,
      last: !asked.back && !large,
    );
    final (from, to) = asked.back ? (away, home) : (home, away);
    final swap = SwapButton(onPressed: onSwap, glyph: Glyph.transfer);
    // One over the other with large text, as a transfer's ends are.
    if (large) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          from,
          Center(child: RotatedBox(quarterTurns: 1, child: swap)),
          to,
        ],
      );
    }
    return Stack(
      alignment: Alignment.center,
      children: [
        Row(
          children: [
            Expanded(child: from),
            const SizedBox(width: Space.s2),
            Expanded(child: to),
          ],
        ),
        swap,
      ],
    );
  }

  String _got(double? worth) =>
      worth == null ? '—' : RateWords.amount(asked.at(worth));
}

/// One end: the flag of [code], or NT$ for none, its name and the sum.
class _End extends StatelessWidget {
  const _End({
    required this.code,
    required this.sum,
    required this.onTap,
    required this.last,
  });

  final String? code;
  final String sum;

  /// Types another sum; null for the end worked out.
  final VoidCallback? onTap;

  /// Whether the button between the two is over its left side.
  final bool last;

  static const _mark = IconTile.row;

  @override
  Widget build(BuildContext context) {
    final code = this.code;
    final name = currencyName(code ?? Currency.ntd);
    final typed = onTap != null;
    return Semantics(
      container: true,
      button: typed,
      label: typed
          ? RateWords.spokenSum(name, sum)
          : RateWords.spokenEnd(name, sum),
      onTap: onTap,
      excludeSemantics: true,
      child: GroupBox(
        onTap: onTap,
        padding: EdgeInsets.fromLTRB(
          last ? Space.s6 : Space.s3,
          Space.s3,
          last ? Space.s2 : Space.s5,
          Space.s3,
        ),
        child: Row(
          children: [
            code == null ? const _HomeMark(_mark) : FlagMark(code, size: _mark),
            const SizedBox(width: Space.s2),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  OneLine(
                    name,
                    style: mutedSmall.copyWith(fontWeight: FontWeight.w600),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      children: [
                        Text(
                          sum,
                          style: const TextStyle(
                            fontSize: TextSize.large,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        if (typed) ...[
                          const SizedBox(width: Space.s1),
                          const GlyphIcon(
                            Glyph.pencil,
                            size: 13,
                            color: AppColors.accent,
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// NT$ in a round as large as a flag.
class _HomeMark extends StatelessWidget {
  const _HomeMark(this.size);

  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: solidFill(AppColors.accent),
    ),
    child: Text(
      currencyLabel(Currency.ntd),
      // As large as the flags, which do not grow with the words.
      textScaler: TextScaler.noScaling,
      style: TextStyle(
        fontSize: TextSize.tiny,
        fontWeight: FontWeight.w800,
        color: solidInk(AppColors.accent),
      ),
    ),
  );
}
