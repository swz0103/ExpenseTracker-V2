import 'package:design/display/amount.dart' show AmountSense, stockPrice;
import 'package:design/display/date.dart';
import 'package:design/glyphs.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:ledger_entries/model/capture.dart';

import '../calc/trade_draft.dart';
import '../model/words.dart';
import 'capture_group_frame.dart';
import 'capture_row.dart';
import 'capture_tick.dart';
import 'captures_looks.dart';

/// The trades in shares that wait (股票交易), all settled on one account,
/// which the button at the head asks for: a row for each, with a tick for
/// those that can be booked as they stand, and 略過 for the others.
class TradeGroupCard extends StatelessWidget {
  const TradeGroupCard({
    super.key,
    required this.scope,
    required this.drafts,
    required this.onTick,
    required this.onOpen,
    required this.onPickAccount,
    required this.onSkip,
    this.onAll,
  });

  final CapturesScope scope;
  final List<TradeDraft> drafts;
  final ValueChanged<TradeDraft> onTick;

  /// A tap on a trade: to change it first, or to say what stock it is of.
  final ValueChanged<TradeDraft> onOpen;
  final VoidCallback onPickAccount;
  final ValueChanged<TradeDraft> onSkip;

  /// Shows the rest of a long group; null once all of it is.
  final VoidCallback? onAll;

  static const look = (Glyph.investment, AppColors.investment);

  /// What is to be looked at before [draft] is booked.
  static List<String> _doubtsOf(TradeDraft draft) => [
    if (draft.capture.unverified) CaptureWords.notVerified,
    if (draft.code == null) CaptureWords.whichStock,
    if (draft.known)
      CaptureWords.inBook
    else if (draft.twice)
      CaptureWords.toldTwice
    else if (draft.beyond)
      CaptureWords.beyond,
    if (!draft.trade.agrees) CaptureWords.differs,
  ];

  Widget _row(BuildContext context, TradeDraft draft) {
    final TradeDraft(:capture, :trade) = draft;
    final title = tradeTitle(trade, code: draft.code);
    final doubts = _doubtsOf(draft);
    final [first, ...rest] = tradeLines(scope, capture, trade, draft.code);
    return CaptureRow(
      key: ValueKey('capture:${capture.id}'),
      mark: look,
      title: title,
      line: TextSpan(text: first),
      more: [for (final line in rest) TextSpan(text: line)],
      below: [
        for (final doubt in doubts)
          TextSpan(
            text: doubt,
            style: const TextStyle(
              color: AppColors.goldText,
              fontWeight: FontWeight.w700,
            ),
          ),
      ],
      spoken: CaptureWords.spokenLine([
        title,
        scope.shown.spoken(trade.paid, sense: AmountSense.plain),
        ...spokenTrade(scope, capture, trade, draft.code),
        ...doubts,
      ]),
      // Exception to amounts with their currency: read in NT$ only.
      amount: scope.money(trade.paid),
      tone: AppColors.ink,
      onTap: () => onOpen(draft),
      end: draft.ready
          ? CaptureTick(
              key: ValueKey('capture-tick:${capture.id}'),
              on: draft.ticked,
              shop: title,
              onTap: () => onTick(draft),
            )
          : Padding(
              padding: const EdgeInsets.only(left: Space.s2),
              child: CaptureGroupButton(
                CaptureWords.skip,
                () => onSkip(draft),
                spoken: '${CaptureWords.skip} $title',
              ),
            ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final account = drafts.first.account?.name;
    return CaptureGroupFrame(
      look: look,
      name: CaptureWords.trades,
      button: CaptureGroupButton(
        account ?? CaptureWords.pickPayer,
        onPickAccount,
        spoken: account == null ? null : CaptureWords.spokenSettler(account),
      ),
      count: drafts.length,
      row: (context, i) => _row(context, drafts[i]),
      onAll: onAll,
    );
  }
}

/// What [trade] is called in a list: 買進 and the stock, by its [code] where
/// the statement says no name.
String tradeTitle(CaptureTrade trade, {String? code}) => CaptureWords.traded(
  trade.name.isEmpty ? code ?? trade.code ?? '' : trade.name,
  sell: trade.sell,
);

/// What is told of [trade] under its name, of the stock [code]: its day and
/// stock; the shares and the price of one; the fee and the tax; and the day
/// it is settled on, which what it came to stands beside. Of the figures
/// only dots while amounts are hidden.
List<String> tradeLines(
  CapturesScope scope,
  Capture capture,
  CaptureTrade trade,
  String? code,
) {
  final facts = _factsOf(scope, capture, trade, code);
  return [
    CaptureWords.line(facts.what),
    CaptureWords.line(facts.shares),
    if (facts.charges.isNotEmpty) CaptureWords.line(facts.charges),
    ?facts.settles,
  ];
}

/// [tradeLines] as a screen reader says them after what the trade came to,
/// with none of the figures while amounts are hidden: that says so already.
List<String> spokenTrade(
  CapturesScope scope,
  Capture capture,
  CaptureTrade trade,
  String? code,
) {
  final facts = _factsOf(scope, capture, trade, code);
  return [
    ...facts.what,
    if (!scope.shown.hidden) ...[...facts.shares, ...facts.charges],
    ?facts.settles,
  ];
}

({
  List<String> what,
  List<String> shares,
  List<String> charges,
  String? settles,
})
_factsOf(
  CapturesScope scope,
  Capture capture,
  CaptureTrade trade,
  String? code,
) {
  final today = scope.book.today;
  final shown = scope.shown;
  return (
    what: [
      relativeDay(capture.at, today: today),
      if (trade.name.isNotEmpty) ?code ?? trade.code,
    ],
    shares: [
      CaptureWords.sharesOf(shown.shares(trade.shares)),
      if (trade.price case final price?) shown.orDots(stockPrice(price)),
    ],
    charges: [
      if (trade.fee > 0) CaptureWords.fee(shown.money(trade.fee)),
      if (trade.tax > 0) CaptureWords.tax(shown.money(trade.tax)),
    ],
    settles: switch (trade.settles) {
      final day? => CaptureWords.settles(formatDay(day, today: today)),
      null => null,
    },
  );
}
