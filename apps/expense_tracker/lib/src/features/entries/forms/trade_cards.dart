import 'package:flutter/material.dart';
import 'package:ledger_investments/ledger_investments.dart' show shortNameOf;
import 'package:design/sizes.dart';
import 'package:ledger_trade_costs/rules/instruments.dart' show isEtf;

import '../../../core/messages/amount_messages.dart';
import '../../../core/ledger/ledger.dart';

import 'package:design/display/amount.dart';
import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:design/design_system.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/words/words.dart';

// The cards of a trade on the entry form: its figures, the sums it
// settles at, and the holdings to choose from.

/// A white card to tap for a figure of a trade, such as 股數: a grey
/// mark and the name on the left, the figure large on the right; ringed
/// while [current].
class TradeFigureCard extends StatelessWidget {
  const TradeFigureCard({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
    this.current = false,
  });

  final Glyph icon;
  final String label;
  final String value;
  final VoidCallback onTap;
  final bool current;

  Color _inkOf(Color rest) =>
      pickedInk(AppColors.investment, picked: current, rest: rest);

  /// Its name, and its figure, shrunk where the room is less.
  (Widget, Widget) _words() => (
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
  );

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(Radii.large);
    final mark = SquareIcon(icon, AppColors.accent, size: IconTile.small);
    const gap = SizedBox(width: Space.s2);
    final (name, figure) = _words();
    return ReadAsButton(
      label: '$label：$value',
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
              // With the phone's largest text the figure goes under its
              // name, where it has the card's whole width.
              child: textGrowth(context) > 1.6
                  ? Padding(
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
                          Align(
                            alignment: Alignment.centerRight,
                            child: figure,
                          ),
                        ],
                      ),
                    )
                  : Row(
                      children: [
                        mark,
                        gap,
                        name,
                        const SizedBox(width: Space.s1),
                        Expanded(child: figure),
                      ],
                    ),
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
                  WholeText(
                    label,
                    style: const TextStyle(
                      fontSize: TextSize.tiny,
                      fontWeight: FontWeight.w700,
                      color: PressColors.quiet,
                    ),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      tap == null ? value : '$value ✎',
                      style: const TextStyle(
                        fontSize: TextSize.title,
                        fontWeight: FontWeight.w700,
                      ),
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

/// A holding as a pill in one row: its code bold, then its name cut
/// short; tinted and ringed when [picked].
class HoldingCodePill extends StatelessWidget {
  const HoldingCodePill({
    super.key,
    required this.code,
    required this.name,
    required this.picked,
    required this.onTap,
  });

  final String code;
  final String name;
  final bool picked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return TapArea(
      onTap: onTap,
      selected: picked,
      label: name.isEmpty ? code : '$code $name',
      child: TintedChip(
        color: AppColors.investment,
        picked: picked,
        edge: 2,
        minHeight: Controls.chip,
        padding: const EdgeInsets.symmetric(
          horizontal: Space.s3,
          vertical: Space.s1,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              code,
              style: TextStyle(
                fontSize: TextSize.small,
                fontWeight: FontWeight.w800,
                color: TintedChip.inkOf(AppColors.investment, picked: picked),
              ),
            ),
            if (name.isNotEmpty) ...[
              const SizedBox(width: Space.s2),
              Text(
                name,
                style: TextStyle(
                  fontSize: TextSize.small,
                  color: TintedChip.inkOf(
                    AppColors.investment,
                    picked: picked,
                    rest: AppColors.muted,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// [h]'s name as 投資's cards write it, a fund's without the house it
/// starts with when it is long, such as 永續高股息 for 國泰永續高股息;
/// empty while its name is not known, when the name is only its code
/// again.
String shortHoldingName(Holding h) => h.name.isEmpty || h.name == h.code
    ? ''
    : isEtf(h.code)
    ? shortNameOf(h.name)
    : h.name;

/// One holding in the page of them all: its code large, its short name
/// and how many shares are held; tinted and ringed when [picked].
class HoldingCard extends StatelessWidget {
  const HoldingCard({
    super.key,
    required this.code,
    required this.name,
    required this.held,
    required this.picked,
    required this.onTap,
  });

  final String code;
  final String name;
  final String held;
  final bool picked;
  final VoidCallback onTap;

  Color _inkOf(Color rest) =>
      pickedInk(AppColors.investment, picked: picked, rest: rest);

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(Radii.large);
    return TintedChip(
      color: AppColors.investment,
      picked: picked,
      radius: Radii.large,
      edge: 2,
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(Space.s3),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              OneLine(
                code,
                style: TextStyle(
                  fontSize: TextSize.title,
                  fontWeight: FontWeight.w800,
                  color: TintedChip.inkOf(AppColors.investment, picked: picked),
                ),
              ),
              WholeText(
                name,
                style: TextStyle(
                  fontSize: TextSize.small,
                  fontWeight: FontWeight.w700,
                  color: _inkOf(AppColors.ink),
                ),
              ),
              WholeText(
                held,
                style: TextStyle(
                  fontSize: TextSize.small,
                  color: _inkOf(PressColors.quiet),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A grey square with a mark, such as the one that opens every holding.
class SquareIconButton extends StatelessWidget {
  const SquareIconButton({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
  });

  final Glyph icon;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return TapArea(
      onTap: onTap,
      label: label,
      child: Container(
        width: Controls.chip,
        height: Controls.chip,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: PressColors.choice,
          borderRadius: BorderRadius.circular(Radii.medium),
        ),
        child: GlyphIcon(icon, size: 19, color: AppColors.muted),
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
    return Row(
      children: [
        Expanded(child: SettlementBox('成交', groupDigits(amount), onAmount)),
        _operator(sell ? '−' : '＋'),
        Expanded(child: _charge(Words.fee, fee, suggestedFee, onFee)),
        if (sell) ...[
          _operator('−'),
          Expanded(child: _charge('證交稅', tax, suggestedTax, onTax)),
        ],
      ],
    );
  }
}

/// The holdings as one row of pills that slides sideways, [picked]
/// ringed, one picked that is not held yet first; the square at the
/// right end, kept still, opens them all and 新增 ([onAll]).
class HoldingCodeRow extends StatelessWidget {
  const HoldingCodeRow({
    super.key,
    required this.holdings,
    required this.picked,
    required this.onPick,
    required this.onAll,
  });

  final List<Holding> holdings;
  final String? picked;
  final ValueChanged<String> onPick;
  final VoidCallback onAll;

  @override
  Widget build(BuildContext context) {
    final code = picked;
    final known = {for (final h in holdings) h.code};
    return Padding(
      padding: const EdgeInsets.only(top: Space.s2),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  if (code != null && !known.contains(code))
                    HoldingCodePill(
                      code: code,
                      name: '',
                      picked: true,
                      onTap: () {},
                    ),
                  for (final h in holdings) ...[
                    const SizedBox(width: Space.s2),
                    HoldingCodePill(
                      code: h.code,
                      name: shortHoldingName(h),
                      picked: h.code == code,
                      onTap: () => onPick(h.code),
                    ),
                  ],
                ],
              ),
            ),
          ),
          Container(
            width: 1,
            height: 24,
            margin: const EdgeInsets.only(left: Space.s1),
            color: AppColors.line,
          ),
          SquareIconButton(icon: Glyph.categories, label: '全部標的', onTap: onAll),
        ],
      ),
    );
  }
}
