import 'dart:async';

import 'package:flutter/material.dart';
import 'package:ledger_investments/ledger_investments.dart' show shortNameOf;
import 'package:design/sizes.dart';
import 'package:ledger_trade_costs/rules/instruments.dart' show isEtf;

import '../../../core/ledger/ledger.dart';
import '../../../core/messages/trade_messages.dart' show allHoldingsWords;

import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:design/design_system.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';

// The holdings a trade on the entry form is of, to choose from: a row of
// pills, and the page of them all.

/// The holdings as one row of pills that slides sideways, [picked]
/// ringed, one picked that is not held yet first; the square at the
/// right end, kept still, opens them all and 新增 ([onAll]). The one picked
/// is brought into sight, as a sale opened from its own page starts on it
/// (A56, G33).
class HoldingCodeRow extends StatefulWidget {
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
  State<HoldingCodeRow> createState() => _HoldingCodeRowState();
}

class _HoldingCodeRowState extends State<HoldingCodeRow> {
  final _scroll = ScrollController();
  final _chosen = GlobalKey();

  @override
  void initState() {
    super.initState();
    _bringIn();
  }

  @override
  void didUpdateWidget(HoldingCodeRow old) {
    super.didUpdateWidget(old);
    if (widget.picked != old.picked) _bringIn();
  }

  /// Slides the row, and only the row, until the one picked is in the
  /// middle of it, or as near as the row goes.
  void _bringIn() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final pill = _chosen.currentContext?.findRenderObject();
    if (!mounted || pill == null || !_scroll.hasClients) return;
    unawaited(_scroll.position.ensureVisible(pill, alignment: 0.5));
  });

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final code = widget.picked, holdings = widget.holdings;
    final known = {for (final h in holdings) h.code};
    return Padding(
      padding: const EdgeInsets.only(top: Space.s2),
      child: Row(
        children: [
          Expanded(
            child: SingleChildScrollView(
              controller: _scroll,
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
                      key: h.code == code ? _chosen : null,
                      code: h.code,
                      name: shortHoldingName(h),
                      picked: h.code == code,
                      onTap: () => widget.onPick(h.code),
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
          SquareIconButton(
            icon: Glyph.categories,
            label: allHoldingsWords,
            onTap: widget.onAll,
          ),
        ],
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
