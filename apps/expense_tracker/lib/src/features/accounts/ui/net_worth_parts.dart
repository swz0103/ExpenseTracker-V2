import 'package:design/design_system.dart';
import 'package:design/display/amount.dart';
import 'package:design/display/shown.dart';
import 'package:design/glyphs.dart';
import 'package:design/sizes.dart' show IconTile;
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/words/words.dart';
import 'package:flutter/material.dart';

import '../../../core/ledger/services/worth_trend.dart';
import '../../../core/messages/net_worth_messages.dart';
import 'net_worth_change.dart' show movedColor;

/// 組成: what the net worth is made of today, a tinted card for each
/// side, with how much it moved over the range.
class WorthParts extends StatelessWidget {
  const WorthParts({
    super.key,
    required this.period,
    required this.over,
    required this.hidden,
  });

  final WorthPeriod period;

  /// The range in words: 近 1 個月.
  final String over;
  final bool hidden;

  static const _figure = TextStyle(
    fontSize: TextSize.heading,
    fontWeight: FontWeight.w800,
    height: 1.2,
  );

  @override
  Widget build(BuildContext context) {
    final (now, before) = (period.now, period.before);
    final parts = [
      _Part(Words.assets, Glyph.bank, AppColors.bank, now.saved, before.saved),
      _Part(
        Words.investment,
        Glyph.investment,
        AppColors.holdings,
        now.invested,
        before.invested,
      ),
      _Part(
        Words.lend,
        Glyph.transfer,
        AppColors.receivable,
        now.lent,
        before.lent,
      ),
      _Part(
        Words.debts,
        Glyph.card,
        AppColors.card,
        now.owed,
        before.owed,
        // Owing more leaves less.
        sign: -1,
      ),
    ];
    final shown = Shown(hidden);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle(NetWorthWords.madeOf),
        CardGrid(
          fit: FigureFit(
            [for (final p in parts) shown.money(p.now)],
            _figure,
            across: Space.s4 * 2,
          ),
          [for (final p in parts) _card(p, shown)],
        ),
      ],
    );
  }

  Widget _card(_Part part, Shown shown) {
    final moved = part.now - part.before;
    return ColorCard(
      color: part.color,
      label: NetWorthWords.part(
        part.name,
        shown.spoken(part.now, sense: AmountSense.plain),
        over,
        moved == 0 && !hidden ? NetWorthWords.unmoved : shown.spoken(moved),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SquareIcon(part.glyph, part.color, size: IconTile.small),
              const SizedBox(width: Space.s2),
              Expanded(
                child: OneLine(
                  part.name,
                  style: TextStyle(
                    fontSize: TextSize.small,
                    fontWeight: FontWeight.w700,
                    color: deepOf(part.color),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.s2),
          OneLine(shown.money(part.now), style: _figure),
          OneLine(
            shown.orDots(moved == 0 ? NetWorthWords.unmoved : signed(moved)),
            style: TextStyle(
              fontSize: TextSize.small,
              fontWeight: FontWeight.w700,
              color: wordsOver(
                tintOf(part.color),
                movedColor(moved * part.sign),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// One side of the net worth, today and where the range starts.
final class _Part {
  const _Part(
    this.name,
    this.glyph,
    this.color,
    this.now,
    this.before, {
    this.sign = 1,
  });

  final String name;
  final Glyph glyph;
  final Color color;
  final int now;
  final int before;

  /// Whether more of it is more net worth (1) or less (-1).
  final int sign;
}
