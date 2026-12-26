import 'package:flutter/material.dart';

import '../components/colours.dart';
import '../shape.dart';
import '../spacing.dart';
import '../theme.dart';

/// What the finger on a chart reads, in a wash of the line's own [color]
/// over the page: [when], [price] large, and [more] about it, [strong] for
/// more than a remark, such as how many were bought.
class PricePill extends StatelessWidget {
  const PricePill({
    super.key,
    required this.when,
    required this.price,
    this.more,
    this.strong = false,
    required this.color,
  });

  final String when;
  final String? price;
  final String? more;
  final bool strong;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final ink = deepOf(color);
    final price = this.price;
    final more = this.more;
    return Container(
      height: 28,
      padding: const EdgeInsets.symmetric(horizontal: Space.s3),
      decoration: BoxDecoration(
        color: Color.alphaBlend(color.withValues(alpha: 0.14), AppColors.paper),
        borderRadius: BorderRadius.circular(Radii.small),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(when, style: mutedCaption),
          if (price != null) ...[
            const SizedBox(width: Space.s2),
            Text(
              price,
              style: TextStyle(
                fontSize: TextSize.title,
                fontWeight: FontWeight.w800,
                color: ink,
              ),
            ),
          ],
          if (more != null) ...[
            const SizedBox(width: Space.s2),
            Text(
              more,
              style: strong
                  ? TextStyle(
                      fontSize: TextSize.caption,
                      fontWeight: FontWeight.w700,
                      color: ink,
                    )
                  : mutedCaption,
            ),
          ],
        ],
      ),
    );
  }
}
