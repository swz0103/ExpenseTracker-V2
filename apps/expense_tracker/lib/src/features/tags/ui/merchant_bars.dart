import 'package:domain/data_exchange.dart' show shopName;
import 'package:flutter/material.dart';

import 'package:design/design_system.dart';
import 'package:design/display/amount.dart';
import 'package:design/display/shown.dart';
import 'package:design/shape.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';

import '../../../core/messages/tags_messages.dart';
import '../model/merchant_ranks.dart';

/// The colour of 商家 where there is no one merchant's to take.
const merchantColor = Palette.orange;

/// A merchant of 常去的商家 on the page itself, no card under it: its
/// initial in a circle, its name with what a visit comes to on the right,
/// and a bar in its colour as long as its visits, or what was spent
/// there, beside [most]'s.
class MerchantBar extends StatelessWidget {
  const MerchantBar(
    this.merchant, {
    super.key,
    required this.most,
    required this.by,
    required this.shown,
    required this.onTap,
  });

  final MerchantRank merchant;

  /// The merchant with the longest bar.
  final MerchantRank most;

  /// What the bar measures and says.
  final RankBy by;

  /// The amounts as the book shows them, dots while they are hidden.
  final Shown shown;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = nameColor(merchant.name);
    final each = merchant.each;
    final name = OneLine(
      shopName(merchant.name),
      style: const TextStyle(
        fontSize: TextSize.body,
        fontWeight: FontWeight.w700,
      ),
    );
    final average = each == null
        ? null
        : Text(TagsWords.each(shown.money(each)), style: mutedSmall);
    return ReadAsButton(
      label: _spoken(),
      onTap: onTap,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(Radii.medium),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.s2),
            child: Row(
              children: [
                // The initial a record's row has for the same merchant.
                RoundIcon.letter(
                  merchant.name.trim().characters.first,
                  color,
                  size: IconTile.row,
                ),
                const SizedBox(width: Space.s3),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (average == null)
                        name
                      else if (largeText(context)) ...[
                        name,
                        KeepFigures(child: average),
                      ] else
                        Row(
                          children: [
                            Expanded(child: name),
                            const SizedBox(width: Space.s2),
                            average,
                          ],
                        ),
                      const SizedBox(height: Space.s1),
                      _bar(color),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The bar with its figure at its start: on the bar where it is long
  /// enough, running on over its pale track where it is not, so a short
  /// bar is never drawn longer than it is.
  Widget _bar(Color color) => ClipRRect(
    borderRadius: BorderRadius.circular(Radii.small),
    child: Stack(
      children: [
        Positioned.fill(child: ColoredBox(color: trackOf(color, 0.1))),
        Positioned.fill(
          child: FractionallySizedBox(
            alignment: AlignmentDirectional.centerStart,
            widthFactor: merchant.shareOf(most, by),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: tintOf(color, 0.3),
                borderRadius: BorderRadius.circular(Radii.small),
              ),
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: Space.s2,
            vertical: Space.s1,
          ),
          child: OneLine(
            _figure(),
            style: TextStyle(
              fontSize: TextSize.small,
              fontWeight: FontWeight.w800,
              color: deepOf(color),
            ),
          ),
        ),
      ],
    ),
  );

  String _figure() => merchant.visits == 0
      ? TagsWords.notYet
      : switch (by) {
          RankBy.visits => countOf(merchant.visits, CountUnit.times),
          RankBy.spending => shown.money(merchant.spent),
        };

  String _spoken() {
    final each = merchant.each;
    return each == null
        ? TagsWords.unvisited(shopName(merchant.name))
        : TagsWords.visited(
            shopName(merchant.name),
            countOf(merchant.visits, CountUnit.times),
            shown.spoken(merchant.spent, sense: AmountSense.plain),
            shown.spoken(each, sense: AmountSense.plain),
          );
  }
}
