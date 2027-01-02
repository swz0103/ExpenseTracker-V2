import 'dart:math';

import 'package:flutter/material.dart';

import '../../../../core/charts/bar_scale.dart';

import 'package:design/display/amount.dart';
import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:design/words/words.dart';
import 'package:design/design_system.dart';

import '../../../../core/ledger/ledger.dart';
import '../../../../core/navigation/nav.dart';
import '../../../../core/widgets/entry_tile.dart' show holdingLabel;
import '../../../../core/widgets/shown_amounts.dart';

import 'package:design/display/date.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';

import '../../../../core/messages/market_messages.dart' show marketDayMove;

/// 投資行情: today's profit and the market value, then each holding's move
/// as a bar; a tap on one shows its value and gain so far.
class MarketSection extends StatefulWidget {
  const MarketSection({super.key, required this.ledger, required this.nav});

  final Ledger ledger;
  final Nav nav;

  @override
  State<MarketSection> createState() => _MarketSectionState();
}

class _MarketSectionState extends State<MarketSection> {
  String? _holding;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      // Only what it shows: a change elsewhere leaves it as it is.
      listenable: widget.ledger.watch(const {Topic.entries, Topic.market}),
      builder: (context, _) {
        final parts = _market();
        // Nothing to show before the first trade.
        if (parts.isEmpty) return const SizedBox.shrink();
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: parts,
        );
      },
    );
  }

  List<Widget> _market() {
    final ledger = widget.ledger;
    // Only the stocks still held: one sold out is no longer a holding.
    final held = ledger.holdings.held;
    if (held.isEmpty) return const [];
    final late = ledger.holdings.lateCloses;
    final largest = held.fold(0, (m, h) => max(m, h.change.abs()));
    final anyLoss = held.any((h) => h.change < 0);
    final code = _holding;
    final picked = code == null ? null : ledger.holding(code);
    return [
      SectionTitle(
        '投資行情',
        trailing: Text(switch (ledger.marketData.quotedOn) {
          final d? => '${formatMd(d)} 收盤',
          null => '尚未取得收盤價',
        }, style: mutedSmall),
      ),
      CardRow(
        // One under the other when a large book's figure would be shrunk
        // beside the other, at every text size, 100% too, as
        // for every pair of figure cards (docs/design.md): a book worth
        // billions does not fit two to a row on a small phone even then.
        // [wordsWidth] keeps each width measured.
        fit: FigureCard.fitOf([
          ledger.orDots(marketMove(ledger.holdings.dayChange)),
          ledger.money(ledger.holdings.marketValue),
        ]),
        [
          _dayCard(),
          FigureCard(
            icon: Glyph.briefcase,
            color: ToolColors.investments,
            label: '持股市值',
            value: ledger.money(ledger.holdings.marketValue),
            sub: countOf(held.length, CountUnit.stocks),
            onTap: () => widget.nav.open(AppRoutes.investments),
          ),
        ],
      ),
      if (late > 0)
        Padding(
          padding: const EdgeInsets.only(top: Space.s2),
          child: Text(
            Words.closesLate(countOf(late, CountUnit.stocks)),
            style: mutedSmall,
          ),
        ),
      const SizedBox(height: Space.s2),
      LayoutBuilder(
        builder: (context, box) => _moveRows(
          context,
          held,
          largest,
          anyLoss ? 0.5 : 0,
          room: box.maxWidth - 2 * Space.s1,
        ),
      ),
      if (picked != null) _pickedLine(picked),
    ];
  }

  /// 當日損益: how the stocks with a close of the latest day moved on it.
  Widget _dayCard() {
    final ledger = widget.ledger;
    final quoted = ledger.marketData.quotedOn != null;
    final change = ledger.holdings.dayChange;
    final before = ledger.holdings.worthBeforeDay;
    // Before any close there is no move to tell, not a move of zero; nor
    // while no holding has a close of the day.
    final known = quoted && before != 0;
    final hidden = ledger.amounts.hidden;
    return FigureCard(
      icon: Glyph.investment,
      color: ToolColors.investments,
      label: '當日損益',
      // Red is spending's colour too on this page: the arrow and
      // 漲／跌 say it is the market's rise.
      value: known ? ledger.orDots(marketMove(change)) : '—',
      spokenValue: known
          ? ledger.spoken(change, sense: AmountSense.market)
          : null,
      // The dots hide which way the book moved: neither the colour
      // nor the line under them tells it.
      valueColor: hidden || !known ? AppColors.ink : AppColors.ofMarket(change),
      sub: switch (known) {
        true => marketDayMove(change, before, hidden: hidden),
        false => quoted ? null : '尚無收盤價',
      },
    );
  }

  /// The line under the rows for the holding picked: its value, and
  /// what it gained or lost in all.
  Widget _pickedLine(Holding picked) {
    final ledger = widget.ledger;
    final hidden = ledger.amounts.hidden;
    return Padding(
      padding: const EdgeInsets.only(top: Space.s2),
      child: Text.rich(
        TextSpan(
          style: mutedSmall,
          children: [
            TextSpan(
              text: '${holdingLabel(picked)}　',
              style: const TextStyle(
                color: AppColors.ink,
                fontWeight: FontWeight.w600,
              ),
            ),
            TextSpan(text: '市值 ${ledger.money(picked.value)}　累計 '),
            TextSpan(
              text: ledger.orDots(
                '${marketMove(picked.gain)}'
                '（${percentOf(picked.gain, picked.cost)}）',
              ),
              semanticsLabel: hidden
                  ? hiddenSpoken
                  : '${ledger.spoken(picked.gain, sense: AmountSense.gain)}'
                        '（${percentOf(picked.gain, picked.cost)}）',
              // Dots in the gain's colour would tell it.
              style: TextStyle(
                color: hidden ? AppColors.ink : AppColors.ofMarket(picked.gain),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Each holding's move as a row: its name, a bar from an axis they
  /// share, and the amount in a column as wide as the widest of them, as
  /// it is written, never wider than [room] (a column of
  /// a fixed 50 dp put 「▲」 on a line and 「22,500」 on the next, and broke
  /// 1,235,000 in two). Where the name, the amount and a bar do not fit on
  /// one line, as with large text on a small phone, the bar and the amount
  /// go under the name.
  Widget _moveRows(
    BuildContext context,
    List<Holding> held,
    int largest,
    double axis, {
    required double room,
  }) {
    final moves = [for (final h in held) _moveOf(h)];
    var widest = 0.0;
    for (final (text, _) in moves) {
      widest = max(widest, wordsWidth(context, text, _moveStyle));
    }
    // A pixel more than measured, as a width rounds.
    final figure = min(widest + 1, room);
    final name = largeText(context)
        ? 112 * textGrowth(context).clamp(1.0, 1.4)
        : 112.0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, h) in held.indexed)
          _moveRow(
            h,
            moves[i],
            largest,
            axis,
            bar: held.length > 1,
            name: name,
            figure: figure,
            under: name + figure + _leastBar > room,
          ),
      ],
    );
  }

  /// What [h]'s row writes for its move, and the colour it is written in:
  /// dots in ink while amounts are hidden, as their colour would tell
  /// the move; a dash where it is not known ([_quoted]).
  (String, Color) _moveOf(Holding h) {
    final ledger = widget.ledger;
    if (!_quoted(h)) return ('—', AppColors.muted);
    return (
      ledger.orDots(marketMove(h.change)),
      ledger.amounts.hidden ? AppColors.ink : AppColors.ofMarket(h.change),
    );
  }

  /// Whether what [h] moved on the day over the rows is known: not before
  /// its first close, nor when its close is of an earlier day or was typed
  /// by hand, nor on a day no exchange told it
  /// ([HoldingReader.moveTold]).
  bool _quoted(Holding h) {
    final market = widget.ledger.marketData;
    final holdings = widget.ledger.holdings;
    return holdings.hasQuote(h.code) &&
        holdings.moveTold(h.code) &&
        market.quotedOn != null &&
        market.olderQuote(h.code) == null &&
        !market.typedQuotes.contains(h.code);
  }

  /// One holding as a row of a bar chart: its name, today's move as a bar
  /// from a shared axis, and the amount, [figure] wide; with [under], the
  /// bar and the amount on a line under the name.
  Widget _moveRow(
    Holding h,
    (String, Color) move,
    int largest,
    double axis, {
    required bool bar,
    required double name,
    required double figure,
    required bool under,
  }) {
    final picked = h.code == _holding;
    final title = WholeText(
      h.name,
      style: TextStyle(
        fontSize: TextSize.small,
        color: pickedInk(AppColors.accent, picked: picked),
      ),
    );
    final chart = Expanded(
      child: _moveBar(h, largest, axis, bar: bar, picked: picked),
    );
    final (words, tone) = move;
    final amount = _moveAmount(h, (
      words,
      pickedInk(AppColors.accent, picked: picked, rest: tone),
    ), figure);
    return InkWell(
      onTap: () => setState(() => _holding = picked ? null : h.code),
      borderRadius: BorderRadius.circular(Radii.small),
      child: Container(
        constraints: const BoxConstraints(minHeight: Space.target),
        padding: const EdgeInsets.symmetric(horizontal: Space.s1),
        decoration: BoxDecoration(
          color: !picked
              ? null
              : pickedFill(
                  AppColors.accent,
                  picked: true,
                  rest: AppColors.selected.withValues(alpha: 0.6),
                ),
          borderRadius: BorderRadius.circular(Radii.small),
        ),
        child: under
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  title,
                  Row(children: [chart, amount]),
                ],
              )
            : Row(
                children: [
                  // Wider with large text, and the whole name on more
                  // lines; as before at 130%.
                  SizedBox(width: name, child: title),
                  chart,
                  amount,
                ],
              ),
      ),
    );
  }

  /// [h]'s move as a bar from the axis the rows share, or nothing: a
  /// single holding's bar would only ever be full; with the amounts
  /// hidden, its side, colour and length would tell which way each
  /// moved, and by how much against the others.
  Widget _moveBar(
    Holding h,
    int largest,
    double axis, {
    required bool bar,
    required bool picked,
  }) => bar && _quoted(h) && !widget.ledger.amounts.hidden
      ? AxisBar(
          value: h.change,
          largest: largest,
          axis: axis,
          height: 8,
          minimum: 0.08,
          positive: AppColors.rise,
          negative: AppColors.fall,
          ink: picked && Shade.dark ? solidInk(AppColors.accent) : null,
        )
      : const SizedBox.shrink();

  /// [h]'s move as [move] writes it, [figure] wide: as wide as the
  /// widest move, so at the standard sizes it fits on its line as a plain
  /// Text, measured no more (test/perf/rebuild_gate); with large text
  /// kept whole, and shrunk where the room is less.
  Widget _moveAmount(Holding h, (String, Color) move, double figure) {
    final (text, colour) = move;
    final style = _moveStyle.copyWith(color: colour);
    final spoken = _quoted(h)
        ? widget.ledger.spoken(h.change, sense: AmountSense.market)
        : null;
    return SizedBox(
      width: figure,
      child: largeText(context)
          ? OneLine(
              text,
              semanticsLabel: spoken,
              textAlign: TextAlign.end,
              alignment: AlignmentDirectional.centerEnd,
              style: style,
            )
          : Text(
              text,
              semanticsLabel: spoken,
              textAlign: TextAlign.end,
              maxLines: 1,
              softWrap: false,
              overflow: TextOverflow.ellipsis,
              style: style,
            ),
    );
  }
}

/// A holding's move as its row writes it.
const _moveStyle = TextStyle(
  fontSize: TextSize.small,
  fontWeight: FontWeight.w600,
);

/// The least a row's bar takes beside its name and amount; with less, the
/// bar and the amount go under the name.
const _leastBar = 40.0;
