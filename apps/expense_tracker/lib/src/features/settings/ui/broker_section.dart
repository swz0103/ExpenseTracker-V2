import 'package:flutter/material.dart';

import 'package:design/design_system.dart';
import 'package:design/findable.dart';
import 'package:design/settings_colors.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';

import '../../../core/ledger/ledger.dart';
import '../../../core/ledger/trading.dart';
import '../../../core/messages/trade_messages.dart';

/// 券商手續費, opened from the top of 投資: what a trade of a board lot and
/// one of odd lots would be charged as things stand, the discount, and
/// the least a trade is charged, each a tap (2026-12-25; it had been two
/// cards of 外觀與操作, each a panel).
class BrokerSection extends StatelessWidget {
  const BrokerSection({
    super.key,
    required this.book,
    required this.setBroker,
    required this.bookChanges,
  });

  /// The book's settings, which keep the broker's terms (D146); [setBroker]
  /// keeps new ones, and [bookChanges] tells when they changed.
  final BookSettingsReader book;
  final void Function(BrokerSettings) setBroker;
  final Listenable bookChanges;

  // What search finds here (N8): each topic marks its group.
  static const topics = [BrokerTopics.discount, BrokerTopics.minimumFee];

  static const _color = SettingsColors.brokerDiscount;

  /// The two trades shown: a board lot, and odd lots small enough for the
  /// least fee to show.
  static const _boardLot = (amount: 100000, said: '100,000', shares: 1000);
  static const _oddLot = (amount: 1000, said: '1,000', shares: 10);

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: bookChanges,
    builder: (context, _) {
      final now = book.broker;
      final least = now.minimums;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CardRow([
            _example(BrokerMinimumText.boardLot, _boardLot, now),
            _example(BrokerMinimumText.oddLot, _oddLot, now),
          ]),
          const RuleHead(BrokerDiscountText.short),
          Findable(
            topic: BrokerTopics.discount,
            child: Column(
              children: [
                for (final (i, row) in BrokerDiscountText.rows.indexed) ...[
                  if (i > 0) const SizedBox(height: Space.s2),
                  Segments(
                    labels: [for (final d in row) discountName(d)],
                    selected: row.indexOf(now.discount),
                    selectedColor: _color,
                    onChanged: (k) => setBroker(now.copyWith(discount: row[k])),
                  ),
                ],
              ],
            ),
          ),
          const SizedBox(height: Space.s2),
          const Text(BrokerDiscountText.ofAccount, style: mutedSmall),
          const RuleHead(BrokerMinimumText.short),
          Findable(
            topic: BrokerTopics.minimumFee,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(BrokerMinimumText.boardLot, style: mutedSmall),
                const SizedBox(height: Space.s1),
                _least(
                  BrokerMinimumText.boardLots,
                  least.boardLot,
                  (fee) => setBroker(now.copyWith(minimumFee: fee)),
                ),
                const SizedBox(height: Space.s3),
                const Text(BrokerMinimumText.oddLot, style: mutedSmall),
                const SizedBox(height: Space.s1),
                _least(
                  BrokerMinimumText.oddLots,
                  least.oddLot,
                  (fee) => setBroker(now.copyWith(oddLotFee: fee)),
                ),
              ],
            ),
          ),
        ],
      );
    },
  );

  /// A [trade] of [lot] and what it is charged under [terms].
  Widget _example(
    String lot,
    ({int amount, String said, int shares}) trade,
    BrokerSettings terms,
  ) {
    final fee = brokerFee(
      trade.amount,
      trade.shares,
      discount: terms.discount,
      minimums: terms.minimums,
    );
    return ColorCard(
      color: _color,
      amount: 0.16,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          OneLine(BrokerMinimumText.trade(lot, trade.said), style: mutedSmall),
          const SizedBox(height: Space.s1),
          OneLine(
            BrokerMinimumText.fee(fee),
            style: const TextStyle(
              fontSize: TextSize.big,
              fontWeight: FontWeight.w800,
            ),
          ),
        ],
      ),
    );
  }

  /// The least [fees] to choose from, [chosen] marked.
  static Widget _least(
    List<int> fees,
    int chosen,
    void Function(int fee) pick,
  ) => Segments(
    labels: [for (final f in fees) BrokerMinimumText.fee(f)],
    selected: fees.indexOf(chosen),
    selectedColor: _color,
    onChanged: (k) => pick(fees[k]),
  );
}
