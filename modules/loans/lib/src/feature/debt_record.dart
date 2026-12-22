import 'package:design/design_system.dart';
import 'package:design/display/amount_text.dart';
import 'package:design/glyphs.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

/// One dealing with a person or one payment of a loan, on the line of its
/// list as every record is ([TimelineRecord]): its mark, what it was over
/// its [details], and the amount at the end with [tag] under it. A large
/// amount, or any with large text, goes under the words with its tag,
/// where they have the row's whole width.
class DebtRecord extends StatelessWidget {
  const DebtRecord({
    super.key,
    required this.glyph,
    required this.color,
    required this.title,
    this.details = const [],
    this.tag,
    required this.amount,
    required this.spoken,
    this.ink = AppColors.ink,
    this.onTap,
    required this.line,
  });

  final Glyph glyph;
  final Color color;
  final String title;
  final List<String> details;
  final Widget? tag;
  final String amount;

  /// [amount] as a screen reader says it.
  final String spoken;
  final Color ink;
  final VoidCallback? onTap;

  /// Whether the line goes on to the row before and to the next.
  final ({bool above, bool below}) line;

  /// The most of the screen's width an amount takes beside the words.
  static const _beside = 0.34;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: TextSize.title,
      fontWeight: FontWeight.w700,
      color: ink,
    );
    final under =
        largeText(context) ||
        wordsWidth(context, amount, style) >
            MediaQuery.sizeOf(context).width * _beside;
    return TimelineRecord.custom(
      leading: RoundIcon(glyph, color, size: IconTile.small),
      color: color,
      above: line.above,
      below: line.below,
      onTap: onTap,
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          WholeText(
            title,
            style: const TextStyle(
              fontSize: TextSize.body,
              fontWeight: FontWeight.w700,
            ),
          ),
          for (final detail in details) OneLine(detail, style: mutedSmall),
          if (under)
            Wrap(
              spacing: Space.s2,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OneLine(amount, semanticsLabel: spoken, style: style),
                ?tag,
              ],
            ),
        ],
      ),
      amount: under
          ? const SizedBox.shrink()
          : Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: [
                AmountText(amount, spoken: spoken, style: style),
                ?tag,
              ],
            ),
    );
  }
}

/// [count] rows of a list on one line, from [row] at its place, each
/// built as it comes on screen; [empty] when there is none.
LineRun debtRecords(
  int count,
  Widget Function(int i, ({bool above, bool below}) line) row, {
  required String empty,
}) => count == 0
    ? LineRun.one(EmptyState.inline(empty))
    : LineRun(count, (i) => row(i, (above: i > 0, below: i < count - 1)));
