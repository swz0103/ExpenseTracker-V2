import 'package:flutter/material.dart';
import 'package:design/sizes.dart';

import '../../../core/messages/amount_messages.dart';

import 'package:design/display/amount.dart';
import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:design/design_system.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/words/words.dart';

// The cards of a trade on the entry form: its figures and the sums it
// settles at. The holdings to choose from are in holding_cards.dart.

/// A white card to tap for a figure of a trade, such as 股數: a grey
/// mark and the name on the left, the figure large on the right, or under
/// its name where the card is half of a narrow page; ringed while [current].
class TradeFigureCard extends StatelessWidget {
  const TradeFigureCard({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
    this.current = false,
    this.under,
    this.warned = false,
  });

  final Glyph icon;
  final String label;
  final String value;
  final VoidCallback onTap;
  final bool current;

  /// A few words under its name, such as 持有 3,000 股; in gold when
  /// [warned].
  final String? under;
  final bool warned;

  Color _inkOf(Color rest) =>
      pickedInk(AppColors.investment, picked: current, rest: rest);

  /// Its name, its figure, shrunk where the room is less, and what is
  /// said under them.
  (Widget, Widget, Widget?) _words() => (
    Text(
      label,
      style: TextStyle(
        fontSize: TextSize.caption,
        fontWeight: FontWeight.w700,
        color: _inkOf(PressColors.quiet),
      ),
    ),
    FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerRight,
      child: Text(
        value,
        style: TextStyle(
          fontSize: TextSize.large,
          fontWeight: FontWeight.w700,
          color: _inkOf(AppColors.ink),
        ),
      ),
    ),
    switch (under) {
      final under? => OneLine(
        under,
        style: TextStyle(
          fontSize: TextSize.caption,
          fontWeight: FontWeight.w600,
          color: _inkOf(warned ? AppColors.goldText : PressColors.quiet),
        ),
      ),
      null => null,
    },
  );

  /// Its mark, name and figure, and what is said under them: the figure
  /// beside its name, or under it where the room is less.
  Widget _content(BuildContext context) {
    final mark = SquareIcon(icon, AppColors.accent, size: IconTile.small);
    const gap = SizedBox(width: Space.s2);
    final (name, figure, below) = _words();
    final figureUnder = Align(alignment: Alignment.centerRight, child: figure);
    // With the phone's largest text the figure goes under its name, where
    // it has the card's whole width.
    if (textGrowth(context) > 1.6) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.s2),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                mark,
                gap,
                Flexible(child: name),
              ],
            ),
            ?below,
            figureUnder,
          ],
        ),
      );
    }
    // Two cards share the row of a page until [largeText] gives each its
    // own: in half of a crowded one, a figure of five digits beside its
    // name would shrink until it cannot be read.
    final half = crowdedPage(context) && !largeText(context);
    return Padding(
      padding: EdgeInsets.symmetric(vertical: half ? Space.s1 : 0),
      child: Row(
        children: [
          mark,
          gap,
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (half) ...[
                  name,
                  figureUnder,
                ] else
                  Row(
                    children: [
                      name,
                      const SizedBox(width: Space.s1),
                      Expanded(child: figure),
                    ],
                  ),
                ?below,
              ],
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(Radii.large);
    return ReadAsButton(
      label: ['$label：$value', ?under].join('，'),
      onTap: onTap,
      child: Material(
        color: pickedFill(
          AppColors.investment,
          picked: current,
          rest: PressColors.figure,
        ),
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: current && !Shade.dark
              ? const BorderSide(color: AppColors.investment, width: 2)
              : BorderSide.none,
        ),
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: Controls.row),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.s3),
              child: _content(context),
            ),
          ),
        ),
      ),
    );
  }
}

/// One sum in the line a trade settles at, such as 成交 1,000: its name
/// over the figure; white with a pen when it can be changed.
class SettlementBox extends StatelessWidget {
  const SettlementBox(this.label, this.value, this.onTap, {super.key});

  final String label;
  final String value;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final tap = onTap;
    final radius = BorderRadius.circular(Radii.large);
    return Semantics(
      button: tap != null,
      label: '$label：$value',
      onTap: tap,
      excludeSemantics: true,
      child: Material(
        color: tap == null ? AppColors.surface : PressColors.button,
        shape: RoundedRectangleBorder(
          borderRadius: radius,
          side: tap == null
              ? BorderSide.none
              : const BorderSide(color: AppColors.line),
        ),
        child: InkWell(
          borderRadius: radius,
          onTap: tap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: Controls.row),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: Space.s2,
                vertical: Space.s2,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  OneLine(
                    label,
                    style: const TextStyle(
                      fontSize: TextSize.tiny,
                      fontWeight: FontWeight.w700,
                      color: PressColors.quiet,
                    ),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          value,
                          style: const TextStyle(
                            fontSize: TextSize.title,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (tap != null) ...[
                          const SizedBox(width: Space.s1),
                          const GlyphIcon(
                            Glyph.edit,
                            size: 12,
                            color: AppColors.muted,
                          ),
                        ],
                      ],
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
}

/// What a trade comes to beyond its sums, on a grey block: its name and
/// what it rests on on the left, the figure on the right in [color].
class TradeOutcomeCard extends StatelessWidget {
  const TradeOutcomeCard({
    super.key,
    required this.title,
    required this.sub,
    required this.color,
    this.value,
    this.spokenValue,
  });

  final String title;
  final String sub;
  final String? value;

  /// What a screen reader says for [value]: its direction in words.
  final String? spokenValue;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final figure = value;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Space.s4,
        vertical: Space.s2,
      ),
      decoration: BoxDecoration(
        color: AppColors.group,
        borderRadius: BorderRadius.circular(Radii.large),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: TextSize.small,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(sub, style: mutedCaption),
              ],
            ),
          ),
          if (figure != null)
            Text(
              figure,
              semanticsLabel: spokenValue,
              style: TextStyle(
                fontSize: TextSize.large,
                fontWeight: FontWeight.w700,
                color: color,
              ),
            ),
        ],
      ),
    );
  }
}

/// What a trade settles at, as a sum: the trade, then the fee added to a
/// buy or taken off a sale, and a sale's tax taken off. A charge still at
/// what was worked out for it says （試算）. Each is tapped to change it
/// ([onAmount], [onFee], [onTax]); none while only looked at.
class SettlementRow extends StatelessWidget {
  const SettlementRow({
    super.key,
    required this.sell,
    required this.amount,
    required this.fee,
    required this.suggestedFee,
    required this.tax,
    required this.suggestedTax,
    required this.onAmount,
    required this.onFee,
    required this.onTax,
  });

  final bool sell;
  final int amount;
  final int fee;
  final int suggestedFee;
  final int tax;
  final int suggestedTax;
  final VoidCallback? onAmount;
  final VoidCallback? onFee;
  final VoidCallback? onTax;

  static Widget _operator(String sign) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: Space.s1),
    child: Text(
      sign,
      // Read as a word: a screen reader may skip the sign itself.
      semanticsLabel: spokenSign(sign),
      // It carries meaning, so it reads at 4.5:1 (hint), not faint.
      style: const TextStyle(
        fontSize: TextSize.title,
        fontWeight: FontWeight.w700,
        color: AppColors.hint,
      ),
    ),
  );

  static Widget _charge(
    String label,
    int value,
    int suggested,
    VoidCallback? onTap,
  ) => SettlementBox(
    value == suggested ? '$label（試算）' : label,
    groupDigits(value),
    onTap,
  );

  @override
  Widget build(BuildContext context) {
    final trade = SettlementBox('成交', groupDigits(amount), onAmount);
    final charges = [
      (sell ? '−' : '＋', _charge(Words.fee, fee, suggestedFee, onFee)),
      if (sell) ('−', _charge('證交稅', tax, suggestedTax, onTax)),
    ];
    // One under another with large text: a third of a narrow phone would
    // shrink a figure of five digits until it cannot be read.
    if (largeText(context)) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Space.s1,
        children: [
          trade,
          for (final (sign, charge) in charges)
            Row(
              children: [
                _operator(sign),
                Expanded(child: charge),
              ],
            ),
        ],
      );
    }
    return Row(
      children: [
        Expanded(child: trade),
        for (final (sign, charge) in charges) ...[
          _operator(sign),
          Expanded(child: charge),
        ],
      ],
    );
  }
}
