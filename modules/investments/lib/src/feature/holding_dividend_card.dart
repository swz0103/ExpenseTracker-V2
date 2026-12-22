import 'package:design/design_system.dart';
import 'package:design/display/amount.dart';
import 'package:design/display/amount_text.dart' show AmountText;
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/words/words.dart';
import 'package:flutter/material.dart';

import '../calc/returns.dart';
import '../model/words.dart';
import 'investments_page_book.dart';

/// The colour of dividends on a holding's page: its card, its months and
/// its button.
const dividendColor = Palette.gold;

/// 股息 on its gold tint: the total, when the next one is due and about
/// how much, and the twelve months with those it pays in filled.
class HoldingDividendCard extends StatelessWidget {
  const HoldingDividendCard({
    super.key,
    required this.book,
    required this.total,
    required this.next,
    required this.months,
    required this.realized,
  });

  final InvestmentsPageBook book;
  final int total;
  final DividendGuess? next;
  final List<int> months;
  final int realized;

  @override
  Widget build(BuildContext context) {
    final ink = deepOf(dividendColor);
    return ColorCard(
      color: dividendColor,
      amount: 0.22,
      padding: const EdgeInsets.fromLTRB(
        Space.s4,
        Space.s3,
        Space.s4,
        Space.s4,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _totalAndNext(ink),
          if (realized != 0)
            AmountText.within(
              InvestWords.realized(book.orDots(signed(realized))),
              realized,
              // Read 賺 or 賠, 金額已隱藏 while hidden (review 146 LOW-5).
              sense: AmountSense.gain,
              hidden: book.view.amountsHidden,
              style: TextStyle(fontSize: TextSize.caption, color: ink),
            ),
          if (months.isNotEmpty) ...[
            const SizedBox(height: Space.s2),
            _payingMonths(),
          ],
        ],
      ),
    );
  }

  /// The dividends paid in all, and when the next is due and about how
  /// much, in [ink].
  Widget _totalAndNext(Color ink) {
    final coming = next;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                Words.dividend,
                style: TextStyle(
                  fontSize: TextSize.small,
                  fontWeight: FontWeight.w800,
                  color: ink,
                ),
              ),
              Text(
                book.money(total),
                semanticsLabel: book.spoken(total, sense: AmountSense.plain),
                style: const TextStyle(
                  fontSize: TextSize.large,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
        ),
        if (coming != null)
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                InvestWords.nextIn(coming.month.month),
                style: TextStyle(fontSize: TextSize.caption, color: ink),
              ),
              Text(
                // Exception to amounts with their currency: a guess, not
                // an entry, and the dividend card is in NT\$ throughout
                // (its total and 已實現 too).
                InvestWords.about(book.money(coming.amount)),
                semanticsLabel: InvestWords.about(
                  book.spoken(coming.amount, sense: AmountSense.plain),
                ),
                style: TextStyle(fontSize: TextSize.caption, color: ink),
              ),
            ],
          ),
      ],
    );
  }

  /// The twelve months, those it pays in filled.
  Widget _payingMonths() => Semantics(
    label: InvestWords.payingMonths(months),
    child: ExcludeSemantics(
      child: Row(
        children: [
          for (var m = 1; m <= 12; m++) ...[
            if (m > 1) const SizedBox(width: Space.s1),
            Expanded(
              child: Container(
                height: 12,
                decoration: BoxDecoration(
                  color: months.contains(m)
                      ? markOf(dividendColor)
                      : AppColors.white.withValues(alpha: 0.7),
                  borderRadius: BorderRadius.circular(Radii.extraSmall),
                ),
              ),
            ),
          ],
        ],
      ),
    ),
  );
}
