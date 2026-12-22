import 'package:design/design_system.dart';
import 'package:design/display/amount.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/words/status_words.dart';
import 'package:domain/investments.dart' show Holding;
import 'package:flutter/material.dart';

import '../model/words.dart';
import 'investments_page_book.dart';

/// The top of the page of a stock no longer held: 已賣光, what it made in
/// all ([Holding.made], as the investments hero counts it: an opening
/// position's cost and a reduction's cash included), and under it the
/// realised part and the dividends it paid.
class HoldingSoldOut extends StatelessWidget {
  const HoldingSoldOut({super.key, required this.book, required this.held});

  final InvestmentsPageBook book;

  /// The stock as the trades left it; null when none was ever held.
  final Holding? held;

  @override
  Widget build(BuildContext context) {
    final settled = held?.realized ?? 0;
    final dividends = held?.dividends ?? 0;
    final made = held?.made ?? 0;
    // The realised part, and the dividends when it paid any.
    String parts(String settled, String paid) =>
        InvestWords.realized(settled) +
        (dividends == 0 ? '' : InvestWords.dividendsAfter(paid));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.s2),
      child: Column(
        children: [
          const Text(
            StatusWords.soldOut,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: TextSize.small,
              fontWeight: FontWeight.w700,
              color: AppColors.muted,
            ),
          ),
          OneLine(
            book.orDots(signed(made)),
            alignment: Alignment.center,
            textAlign: TextAlign.center,
            semanticsLabel: book.spoken(made, sense: AmountSense.gain),
            style: TextStyle(
              fontSize: TextSize.big,
              fontWeight: FontWeight.w800,
              height: 1.15,
              color: book.tone(made),
            ),
          ),
          KeepFigures(
            textAlign: TextAlign.center,
            child: Text(
              parts(book.orDots(signed(settled)), book.money(dividends)),
              textAlign: TextAlign.center,
              // 賺 or 賠 in words, 金額已隱藏 for dots (review 146 LOW-5).
              semanticsLabel: parts(
                book.spoken(settled, sense: AmountSense.gain),
                book.spoken(dividends, sense: AmountSense.plain),
              ),
              style: mutedSmall,
            ),
          ),
        ],
      ),
    );
  }
}
