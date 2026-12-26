import 'dart:math';

import 'package:flutter/material.dart';

import 'package:design/sizes.dart';
import 'package:design/glyphs.dart';

import '../../../core/widgets/icons.dart';

import 'package:design/theme.dart';
import 'package:design/design_system.dart';

import '../../../core/ledger/ledger.dart';

import 'package:design/shape.dart';
import 'package:design/spacing.dart';

import '../../../core/widgets/shown_amounts.dart';

// The cards of the entry form's fields: a split's bar, a choice and the
// two ends of a transfer.

/// The parts of a split as one thin bar, each a stretch as wide as its
/// share (2026-12-25): how much each is stands under its category in the
/// row below, so a small share has no words to be cut, and any number of
/// parts keeps the form at one height. Read by no screen reader: the row
/// says it all.
class SplitBar extends StatelessWidget {
  const SplitBar({super.key, required this.parts});

  final List<(Category, int)> parts;

  static const _height = 10.0;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: Space.s3),
    child: SizedBox(
      height: _height,
      child: LayoutBuilder(
        builder: (context, box) {
          const gap = Space.half;
          final widths = shareWidths([
            for (final (_, amount) in parts) amount,
          ], box.maxWidth - gap * (parts.length - 1));
          return Row(
            children: [
              for (final (i, (category, _)) in parts.indexed) ...[
                if (i > 0) const SizedBox(width: gap),
                Container(
                  width: widths[i],
                  decoration: BoxDecoration(
                    color: solidFill(Color(category.color)),
                    borderRadius: BorderRadius.circular(_height / 2),
                  ),
                ),
              ],
            ],
          );
        },
      ),
    ),
  );

  /// How wide each part of [amounts] is in [room]: as its share, but
  /// never narrower than it is high, or than an even share where there
  /// are too many for that, the others giving up the difference by their
  /// shares.
  static List<double> shareWidths(List<int> amounts, double room) {
    final n = amounts.length;
    if (n == 0) return const [];
    final least = min(_height, room / n);
    final weights = [for (final a in amounts) max(a, 0)];
    final fixed = List.filled(n, false);
    while (true) {
      final left = room - least * fixed.where((f) => f).length;
      var total = 0;
      for (var i = 0; i < n; i++) {
        if (!fixed[i]) total += weights[i];
      }
      // Nothing shared out yet: all alike.
      if (total == 0) return List.filled(n, room / n);
      final small = [
        for (var i = 0; i < n; i++)
          if (!fixed[i] && left * weights[i] / total < least) i,
      ];
      if (small.isEmpty) {
        return [
          for (var i = 0; i < n; i++)
            fixed[i] ? least : left * weights[i] / total,
        ];
      }
      for (final i in small) {
        fixed[i] = true;
      }
    }
  }
}

/// A white card with a mark and what was chosen, such as the account or
/// the day; [label] names it for a screen reader, unless [value] starts
/// with it already.
class PickCard extends StatelessWidget {
  const PickCard({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    required this.onTap,
    this.valueColor = AppColors.ink,
  });

  final Glyph icon;
  final String label;
  final String value;

  /// What pressing it does; none while the entry is only looked at, when
  /// it is read out as its words, not as a button that cannot be pressed.
  final VoidCallback? onTap;
  final Color valueColor;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(Radii.large);
    final card = Material(
      color: onTap == null ? AppColors.group : PressColors.figure,
      borderRadius: radius,
      child: InkWell(
        borderRadius: radius,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Controls.tall),
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: Space.s3,
              vertical: Space.s2,
            ),
            child: Row(
              children: [
                SquareIcon(icon, AppColors.accent, size: IconTile.small),
                const SizedBox(width: Space.s2),
                Expanded(
                  child: WholeText(
                    value,
                    style: TextStyle(
                      fontSize: TextSize.title,
                      fontWeight: FontWeight.w700,
                      color: onTap == null ? valueColor : pressInk(valueColor),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    // Words that already name the card (手續費 30) are read as they are.
    final said = value.startsWith(label) ? value : '$label：$value';
    return onTap == null
        ? Semantics(label: said, excludeSemantics: true, child: card)
        : ReadAsButton(label: said, onTap: onTap, child: card);
  }
}

/// One end of a transfer on a grey card: the account's mark on the left,
/// its name over what it will hold once the transfer is made. [end] is
/// the right-hand card, with room on its inner side for the arrow.
class TransferEndCard extends StatelessWidget {
  const TransferEndCard({
    super.key,
    required this.account,
    required this.after,
    required this.label,
    required this.onTap,
    this.end = false,
  });

  final Account account;

  /// What the account holds afterwards, as words.
  final String after;

  /// What a screen reader calls it: 轉出帳戶 or 轉入帳戶.
  final String label;
  final VoidCallback onTap;
  final bool end;

  @override
  Widget build(BuildContext context) {
    final radius = BorderRadius.circular(Radii.large);
    return ReadAsButton(
      label: '$label：${account.name}，$after',
      onTap: onTap,
      child: Material(
        color: PressColors.choice,
        borderRadius: radius,
        child: InkWell(
          borderRadius: radius,
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: Controls.tall),
            child: Padding(
              padding: EdgeInsets.fromLTRB(
                end ? Space.s6 : Space.s3,
                Space.s2,
                end ? Space.s2 : Space.s6,
                Space.s2,
              ),
              child: Row(
                children: [
                  Container(
                    width: 34,
                    height: 34,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: AppColors.white,
                      borderRadius: BorderRadius.circular(Radii.medium),
                    ),
                    child: GlyphIcon(
                      accountIcon(account),
                      size: 17,
                      color: AppColors.muted,
                    ),
                  ),
                  const SizedBox(width: Space.s2),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        WholeText(
                          account.name,
                          style: const TextStyle(
                            fontSize: TextSize.body,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        WholeText(
                          after,
                          style: const TextStyle(
                            fontSize: TextSize.caption,
                            color: PressColors.quiet,
                          ),
                        ),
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

/// One thing written with an entry: its name small, what it is under.
class ViewFieldTile extends StatelessWidget {
  const ViewFieldTile({super.key, required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.fromLTRB(Space.s3, Space.s2, Space.s3, Space.s2),
    decoration: BoxDecoration(
      color: AppColors.group,
      borderRadius: BorderRadius.circular(Radii.large),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        OneLine(label, style: mutedCaption),
        WholeText(
          value,
          lines: 2,
          style: const TextStyle(
            fontSize: TextSize.body,
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    ),
  );
}

/// A transfer's two ends side by side, [from] and [to], each with what
/// it holds now, or once [amount] moves (then [fromAfter] and [toAfter]);
/// 對調 between them swaps the two.
class TransferEnds extends StatelessWidget {
  const TransferEnds({
    super.key,
    required this.ledger,
    required this.from,
    required this.to,
    required this.amount,
    required this.fromAfter,
    required this.toAfter,
    required this.onPickFrom,
    required this.onPickTo,
    required this.onSwap,
  });

  final Ledger ledger;
  final Account from;
  final Account to;
  final int amount;
  final int fromAfter;
  final int toAfter;
  final VoidCallback onPickFrom;
  final VoidCallback onPickTo;
  final VoidCallback onSwap;

  String _held(Account a, int value) => ledger.moneyIn(value, a.currency);

  @override
  Widget build(BuildContext context) {
    final moved = amount > 0;
    final fromNow = ledger.balanceService.balance(from.id);
    final toNow = ledger.balanceService.balance(to.id);
    final fromCard = TransferEndCard(
      account: from,
      label: '轉出帳戶',
      after: moved
          ? '剩 ${_held(from, fromAfter)}'
          : '餘額 ${_held(from, fromNow)}',
      onTap: onPickFrom,
    );
    Widget toCard({required bool end}) => TransferEndCard(
      account: to,
      label: '轉入帳戶',
      end: end,
      after: moved ? '變 ${_held(to, toAfter)}' : '餘額 ${_held(to, toNow)}',
      onTap: onPickTo,
    );
    final swap = IconButton(
      tooltip: '對調',
      onPressed: onSwap,
      style: IconButton.styleFrom(
        backgroundColor: AppColors.white,
        elevation: 2,
        shadowColor: AppColors.lift,
      ),
      icon: const GlyphIcon(Glyph.arrow, size: 18, color: AppColors.transfer),
    );
    // With large text one above the other, each as wide as the page: side
    // by side, half a phone leaves a nine-digit balance no room.
    if (largeText(context)) {
      return Padding(
        padding: const EdgeInsets.only(top: Space.s3),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            fromCard,
            Center(child: RotatedBox(quarterTurns: 1, child: swap)),
            toCard(end: false),
          ],
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: Space.s3),
      child: Stack(
        alignment: Alignment.center,
        children: [
          Row(
            children: [
              Expanded(child: fromCard),
              const SizedBox(width: Space.s2),
              Expanded(child: toCard(end: true)),
            ],
          ),
          swap,
        ],
      ),
    );
  }
}
