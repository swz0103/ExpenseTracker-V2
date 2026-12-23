import 'dart:math';

import 'package:design/sizes.dart';
import 'package:flutter/material.dart';

import 'package:design/display/amount.dart';

import '../ledger/ledger.dart' show Ledger;

import 'package:design/glyphs.dart';
import 'package:design/haptics.dart';
import 'package:design/theme.dart';
import 'package:design/components.dart';

import '../messages/amount_messages.dart' show percentShown;
import 'shown_amounts.dart';

import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/words/words.dart';

/// The page's main card for a stretch of time: what is left of [income]
/// after [expense] as the figure, in ink or in the spending colour when
/// more went out than came in; under it one bar of what came in against
/// what went out, and the two sums at its ends, [middle] between them.
/// No blocks inside the card: the bar says the share at a glance.
class BalanceHero extends StatelessWidget {
  const BalanceHero({
    super.key,
    required this.ledger,
    required this.icon,
    required this.label,
    required this.income,
    required this.expense,
    this.middle,
    this.note,
    this.rate = true,
    this.size,
    this.hides = false,
    this.inLabel = Words.income,
    this.outLabel = Words.expense,
    this.currency,
  });

  /// Writes the amounts, as dots while they are hidden.
  final Ledger ledger;

  /// Whether an eye beside the label hides and shows the amounts.
  final bool hides;
  final Glyph icon;
  final String label;
  final int income;
  final int expense;

  /// A third figure between the two, such as 其中股息: its label and words.
  final (String, String)? middle;

  /// A few words at the right of the label, such as 轉帳 2 筆.
  final String? note;

  /// Whether 存下 N% (多花 N% when more went out) shows at the right of the
  /// figure, when there is income.
  final bool rate;

  /// The figure's size; [TextSize.big] when null.
  final double? size;

  /// The names under the bar of what came in and what went out: 收入 and
  /// 支出, or 流入 and 流出 for one account's money (R159-1).
  final String inLabel;
  final String outLabel;

  /// The currency every figure is in; null for NT\$.
  final String? currency;

  String _money(int value) => switch (currency) {
    final code? => ledger.moneyIn(value, code),
    null => ledger.money(value),
  };

  @override
  Widget build(BuildContext context) {
    // A block of its own that reads the balance, no button: the eye in
    // its corner is the one thing in it to press (A11Y-02).
    return Semantics(container: true, child: _card());
  }

  Widget _card() {
    return HeroCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              SquareIcon(icon, AppColors.accent, size: IconTile.small),
              const SizedBox(width: Space.s2),
              Expanded(child: OneLine(label, style: accentLabel)),
              if (note case final words?) OneLine(words, style: mutedSmall),
              // The eye that hides every amount, in the corner.
              if (hides) _HideAmounts(ledger),
            ],
          ),
          const SizedBox(height: Space.s1),
          _figure(),
          const SizedBox(height: Space.s2),
          _bar(),
          const SizedBox(height: Space.s2),
          _Ends(
            ends: [
              (inLabel, _money(income), AppColors.positive),
              if (middle case (final n, final v)) (n, v, AppColors.ink),
              (outLabel, _money(expense), AppColors.negative),
            ],
          ),
        ],
      ),
    );
  }

  /// What is left as the figure, with 存下 N% at the right on its line.
  Widget _figure() {
    final left = income - expense;
    final kept = percent(left, income);
    // 存下 goes under the figure when both do not fit on the line, as
    // with a large book's nine digits (R111-4).
    return Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: Space.s2,
      runSpacing: Space.s1,
      children: [
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(
            _money(left),
            style: TextStyle(
              fontSize: size ?? TextSize.big,
              fontWeight: FontWeight.w800,
              height: 1.15,
              color: AppColors.ofBalance(left),
            ),
          ),
        ),
        // What was kept of the income, or how much more than it went
        // out; none with no income: not 存下 0% (UX-04).
        if (rate && income > 0)
          left >= 0
              ? Pill(
                  '${Words.kept} ${percentShown(kept)}',
                  color: AppColors.positive,
                  tinted: true,
                )
              : Pill(
                  '${Words.overspent} ${percentShown(-kept)}',
                  color: AppColors.negative,
                  tinted: true,
                ),
      ],
    );
  }

  /// One bar of what came in against what went out.
  Widget _bar() {
    final total = income + expense;
    // Each side at least a sliver of the bar, so a small one still shows.
    int share(int v) => total == 0
        ? 1
        : max(1, (max(v / total, v == 0 ? 0 : 0.06) * 1000).round());
    return SizedBox(
      height: 8,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (total == 0)
            const Expanded(child: _Bar(AppColors.line))
          else ...[
            if (income > 0)
              Expanded(
                flex: share(income),
                child: const _Bar(AppColors.positive),
              ),
            if (income > 0 && expense > 0) const SizedBox(width: Space.half),
            if (expense > 0)
              Expanded(
                flex: share(expense),
                child: const _Bar(AppColors.negative),
              ),
          ],
        ],
      ),
    );
  }
}

/// 收入 at the left and 支出 at the right, each its name beside its
/// figure; its name over it when both do not fit half the width, or with
/// a third figure between; one under another, each name and figure on a
/// line, when a figure would not fit its share, as with large text on a
/// narrow phone, rather than broken over two lines.
class _Ends extends StatelessWidget {
  const _Ends({required this.ends});

  final List<(String, String, Color)> ends;

  static const _name = mutedCaption;

  static TextStyle _figure(Color color) => TextStyle(
    fontSize: TextSize.title,
    fontWeight: FontWeight.w800,
    color: color,
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final each = box.maxWidth / ends.length;
      final fit = ends.every(
        (end) => wordsWidth(context, end.$2, _figure(end.$3)) <= each,
      );
      if (!fit) return _stacked();
      final beside =
          ends.length < 3 &&
          ends.every(
            (end) =>
                wordsWidth(context, end.$1, _name) +
                    Space.s2 * 2 +
                    wordsWidth(context, end.$2, _figure(end.$3)) <=
                each,
          );
      return beside ? _beside() : _side();
    },
  );

  Widget _stacked() => Column(
    children: [
      for (final (name, value, color) in ends)
        Row(
          children: [
            Expanded(child: Text(name, style: _name)),
            Text(value, style: _figure(color)),
          ],
        ),
    ],
  );

  Widget _beside() => Row(
    mainAxisAlignment: MainAxisAlignment.spaceBetween,
    children: [
      for (final (name, value, color) in ends)
        Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.baseline,
          textBaseline: TextBaseline.alphabetic,
          children: [
            Text(name, style: _name),
            const SizedBox(width: Space.s2),
            Text(value, style: _figure(color)),
          ],
        ),
    ],
  );

  Widget _side() {
    return Row(
      children: [
        for (final (i, (name, value, color)) in ends.indexed)
          Expanded(
            child: Column(
              crossAxisAlignment: i == 0
                  ? CrossAxisAlignment.start
                  : i == ends.length - 1
                  ? CrossAxisAlignment.end
                  : CrossAxisAlignment.center,
              children: [
                Text(name, style: _name),
                Text(value, style: _figure(color)),
              ],
            ),
          ),
      ],
    );
  }
}

/// A rounded piece of the income and spending bar.
class _Bar extends StatelessWidget {
  const _Bar(this.color);

  final Color color;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: markOf(color),
      borderRadius: BorderRadius.circular(Radii.extraSmall),
    ),
  );
}

/// The eye beside a balance: hides every amount in the app, or shows
/// them again.
class _HideAmounts extends StatelessWidget {
  const _HideAmounts(this.ledger);

  final Ledger ledger;

  @override
  Widget build(BuildContext context) {
    final hidden = ledger.amounts.hidden;
    final name = hidden ? Words.showAmounts : Words.hideAmounts;
    void toggle() {
      Haptics.selection();
      ledger.amounts.toggle();
    }

    // Drawn small beside the label, tapped as a full 48 dp square. To a
    // screen reader a button of its own, named for what it does: without
    // its own node its press went to the whole card, and a double tap on
    // the balance hid every amount in the app (A11Y-02).
    return SizedBox(
      width: 36,
      height: 28,
      child: OverflowBox(
        maxWidth: 48,
        maxHeight: 48,
        child: Semantics(
          container: true,
          button: true,
          label: name,
          onTap: toggle,
          excludeSemantics: true,
          child: Tooltip(
            message: name,
            child: InkResponse(
              onTap: toggle,
              radius: 20,
              child: SizedBox.square(
                dimension: 48,
                child: Center(
                  child: GlyphIcon(
                    hidden ? Glyph.eyeOff : Glyph.eye,
                    size: 18,
                    color: AppColors.accent,
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
