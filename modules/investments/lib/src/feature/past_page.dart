import 'package:design/design_system.dart';
import 'package:design/display/amount.dart';
import 'package:design/display/date.dart';
import 'package:design/glyphs.dart';
import 'package:design/motion.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:domain/investments.dart' show Holding;
import 'package:flutter/material.dart';
import 'package:ledger_entries/model.dart';
import 'package:shell/book.dart' show BookTopic, ShellNav;

import '../model/words.dart';
import 'investments_looks.dart';
import 'past_trade_sheet.dart';
import 'statement_import.dart';
import 'traded_price.dart';

/// 過往投資: what was bought before the book was kept, a card for each
/// stock, worth what it is today; a trade added by hand or read from a
/// broker's statements.
class PastInvestmentsPage extends StatefulWidget {
  const PastInvestmentsPage({
    super.key,
    required this.scope,
    required this.nav,
  });

  final PastScope scope;
  final ShellNav nav;

  @override
  State<PastInvestmentsPage> createState() => _PastInvestmentsPageState();
}

class _PastInvestmentsPageState extends State<PastInvestmentsPage> {
  PastScope get _scope => widget.scope;

  /// Statements are being chosen or read.
  var _reading = false;

  Future<void> _import() async {
    setState(() => _reading = true);
    try {
      await importStatements(context, _scope);
    } finally {
      if (mounted) setState(() => _reading = false);
    }
  }

  void _add() => editPastTrade(context, _scope).ignore();

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _scope.book.view.watch(const {
      BookTopic.entries,
      BookTopic.market,
    }),
    builder: (context, _) {
      final stocks = PastStock.of(_scope);
      return HeadedList(
        padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s4),
        header: CenterHeader(PastWords.title, onBack: widget.nav.back),
        children: [
          if (stocks.isEmpty)
            EmptyState(
              glyph: Glyph.investment,
              color: Palette.indigo,
              message: PastWords.none,
              action: PastWords.add,
              onAction: _add,
            )
          else ...[
            HeroFigure(
              icon: Glyph.investment,
              label: PastWords.intoWorth,
              value: _scope.book.money(
                stocks.fold(0, (sum, each) => sum + each.worth),
              ),
              sub: PastWords.apart,
            ),
            for (final stock in stocks)
              Padding(
                padding: const EdgeInsets.only(top: Space.s2),
                child: PastStockCard(
                  key: ValueKey(stock.held.code),
                  scope: _scope,
                  stock: stock,
                ),
              ),
            const SizedBox(height: Space.s3),
            DashedButton(label: PastWords.add, onTap: _add),
          ],
          if (_scope.past.choosesFiles) ...[
            const SizedBox(height: Space.s2),
            PanelButton(
              _reading ? PastWords.reading : PastWords.import,
              onTap: _reading ? null : _import,
            ),
          ],
        ],
      );
    },
  );
}

/// A stock of 過往投資: its past [trades], newest first, the [splits] they
/// have been through, and the [shares] of them still held.
final class PastStock {
  const PastStock(
    this.held, {
    required this.trades,
    required this.splits,
    required this.shares,
  });

  /// The stocks of [scope], the one worth most first.
  static List<PastStock> of(PastScope scope) {
    final trades = <String, List<Entry>>{};
    for (final e in scope.past.written) {
      if (e.holding case final code?) (trades[code] ??= []).add(e);
    }
    return [
      for (final MapEntry(key: code, value: each) in trades.entries)
        PastStock(
          scope.book.reads.everHeld(code) ??
              Holding(code, '', shares: 0, price: 0, cost: 0, change: 0),
          trades: each,
          splits: scope.past.splitsOf(code),
          shares: scope.past.sharesOf(code),
        ),
    ]..sort((a, b) => b.worth.compareTo(a.worth));
  }

  final Holding held;
  final List<Entry> trades;
  final List<Entry> splits;
  final int shares;

  /// What they are worth today.
  int get worth => held.copyWith(shares: shares).value;
}

/// The shares of a past trade: 1,000 股, 賣出 500 股 or 配股 100 股. Dotted
/// while amounts are hidden, as is [pastTradeWords].
String pastSharesWords(PastScope scope, Entry e) =>
    PastWords.sharesOf(switch (e.type) {
      EntryType.sell => '${InvestWords.sell} ',
      EntryType.dividend => '${InvestWords.stockDividend} ',
      _ => '',
    }, scope.book.shares(e.shares.abs()));

/// A past trade among several: its shares, and the price of a buy or a
/// sale.
String pastTradeWords(PastScope scope, Entry e) => [
  pastSharesWords(scope, e),
  if (e.type != EntryType.dividend)
    scope.book.orDots(
      e.shares == 0
          ? ''
          : tradedPrice(e.price, amount: e.amount, shares: e.shares),
    ),
].join(' · ');

String _dayWords(Entry e) =>
    e.isUndated ? PastWords.undated : formatYMd(e.date);

/// One stock: a tap opens its one trade, or folds out its several.
class PastStockCard extends StatefulWidget {
  const PastStockCard({super.key, required this.scope, required this.stock});

  final PastScope scope;
  final PastStock stock;

  @override
  State<PastStockCard> createState() => _PastStockCardState();
}

class _PastStockCardState extends State<PastStockCard> {
  var _open = false;

  PastScope get _scope => widget.scope;
  PastStock get _stock => widget.stock;

  @override
  Widget build(BuildContext context) {
    final trades = _stock.trades;
    final one = trades.length == 1;
    final held = _stock.held;
    final named = held.name.isNotEmpty && held.name != held.code;
    final book = _scope.book;
    return GroupBox(
      padding: const EdgeInsets.symmetric(
        horizontal: Space.s4,
        vertical: Space.s3,
      ),
      onTap: () => one
          ? _scope.open(context, trades.single)
          : setState(() => _open = !_open),
      child: MotionSize(
        duration: Motion.of(context, Motion.medium1),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text.rich(
                        TextSpan(
                          text: named ? held.name : held.code,
                          style: const TextStyle(
                            fontSize: TextSize.title,
                            fontWeight: FontWeight.w700,
                          ),
                          children: [
                            if (named)
                              TextSpan(
                                text: ' ${held.code}',
                                style: mutedSmall,
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(height: Space.half),
                      Text(
                        one
                            ? '${pastSharesWords(_scope, trades.single)} · '
                                  '${_dayWords(trades.single)}'
                            : PastWords.trades(
                                countOf(trades.length, CountUnit.entries),
                                book.shares(_stock.shares),
                              ),
                        style: mutedSmall,
                      ),
                      for (final split in _stock.splits)
                        Text(_splitWords(split), style: mutedSmall),
                    ],
                  ),
                ),
                const SizedBox(width: Space.s2),
                KeepFigures(
                  child: Text(
                    book.money(_stock.worth),
                    semanticsLabel: book.spoken(
                      _stock.worth,
                      sense: AmountSense.plain,
                    ),
                    style: const TextStyle(
                      fontSize: TextSize.large,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            if (_open && !one)
              for (final e in trades) _trade(e),
          ],
        ),
      ),
    );
  }

  String _splitWords(Entry split) => PastWords.splitBy(
    // The day it was in effect; it is kept on the day before.
    formatYMd(split.date.add(const Duration(days: 1))),
    _scope.book.shares(split.shares.abs()),
    more: split.shares > 0,
  );

  Widget _trade(Entry e) => InkWell(
    onTap: () => _scope.open(context, e),
    child: ConstrainedBox(
      constraints: const BoxConstraints(minHeight: Space.target),
      child: Row(
        children: [
          Expanded(
            child: Text(
              pastTradeWords(_scope, e),
              style: const TextStyle(fontSize: TextSize.body),
            ),
          ),
          Text(_dayWords(e), style: mutedSmall),
          const SizedBox(width: Space.s1),
          const GlyphIcon(Glyph.next, size: 16, color: AppColors.muted),
        ],
      ),
    ),
  );
}
