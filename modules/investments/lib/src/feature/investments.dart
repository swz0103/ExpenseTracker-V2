import 'package:design/sizes.dart';
import 'package:flutter/material.dart';

import 'package:design/display/amount.dart';

import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:design/design_system.dart';

import 'package:design/display/date.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/words/words.dart';

import 'investments_hero.dart';
import 'investments_returns.dart';

import 'package:design/words/status_words.dart';
import 'package:ledger_entries/model.dart' show EntryType;
import 'package:shell/book.dart' show BookTopic, ShellNav;

import '../model/investments_book.dart';
import 'investments_page_book.dart';
import '../model/words.dart';
import 'investments_module.dart' show InvestmentsPages;

/// 投資與股息: unrealised and realised profit, dividends by month, and
/// each holding's profit as a bar on a shared scale.
class InvestmentsPage extends StatefulWidget {
  const InvestmentsPage({super.key, required this.book, required this.nav});

  final InvestmentsPageBook book;
  final ShellNav nav;

  @override
  State<InvestmentsPage> createState() => _InvestmentsPageState();
}

class _InvestmentsPageState extends State<InvestmentsPage> {
  /// Opens one holding's page.
  void _holding(String code) =>
      widget.nav.open(InvestmentsPages.holding, id: code);

  /// 持股 or 股息.
  var _tab = 0;

  /// The book's month as of this build: a page left open past a month's
  /// end moves on with it.
  (int, int) get _month {
    final today = widget.book.view.today;
    return (today.year, today.month);
  }

  /// 持股: the holdings by kind, with the cost and when the closes came.
  /// 持股, its cost, and when the closes came or why they did not.
  Widget _holdingsHead(Quotes? market) {
    final book = widget.book;
    const title = Text(
      InvestWords.holdings,
      style: TextStyle(fontSize: TextSize.heading, fontWeight: FontWeight.w800),
    );
    // The cost lives here rather than on the main card.
    final cost = KeepFigures(
      child: Text(
        InvestWords.cost(book.money(book.reads.costBasis)),
        style: mutedSmall,
      ),
    );
    final large = largeText(context);
    final status = WholeText(
      switch ((market?.problem, book.reads.quotedOn)) {
        (final problem?, _) => problem,
        (_, null) => InvestWords.offline,
        _ when market?.busy ?? false => InvestWords.updating,
        (_, final d?) => InvestWords.pullToUpdate(formatMd(d)),
      },
      textAlign: large ? TextAlign.start : TextAlign.end,
      style: mutedSmall,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.s1, 0, Space.s1, Space.s2),
      // With large text a large book's 成本 left the closes' day too little
      // room beside it, and 10/2 broke (review 143): one under another.
      child: large
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [title, cost, status],
            )
          : Row(
              children: [
                title,
                const SizedBox(width: Space.s2),
                cost,
                const SizedBox(width: Space.s2),
                Expanded(child: status),
              ],
            ),
    );
  }

  List<Widget> _holdingsTab(Quotes? market) {
    final book = widget.book;
    return [
      _holdingsHead(market),
      if (book.reads.holdings.isEmpty)
        EmptyState(
          glyph: Glyph.pie,
          color: Palette.indigo,
          message: InvestWords.noHoldings,
          action: InvestWords.firstBuy,
          onAction: () => widget.nav.compose(type: EntryType.buy),
        )
      else
        // Sold-out stocks are listed apart and not counted as holdings.
        for (final (name, group) in [
          (
            InvestWords.shares,
            [
              for (final h in book.held)
                if (!book.reads.isEtf(h.code)) h,
            ],
          ),
          (
            'ETF',
            [
              for (final h in book.held)
                if (book.reads.isEtf(h.code)) h,
            ],
          ),
          (StatusWords.soldOut, book.soldOut),
        ])
          if (group.isNotEmpty) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(
                Space.s1,
                Space.s2,
                Space.s1,
                Space.s2,
              ),
              child: Text(
                InvestWords.group(
                  name,
                  countOf(group.length, CountUnit.stocks),
                ),
                style: const TextStyle(
                  fontSize: TextSize.small,
                  fontWeight: FontWeight.w800,
                  color: AppColors.muted,
                ),
              ),
            ),
            QuoteBoard([
              for (final h in group..sort((a, b) => b.value.compareTo(a.value)))
                HoldingRow(book: book, held: h, onTap: () => _holding(h.code)),
            ]),
            const SizedBox(height: Space.s2),
          ],
    ];
  }

  /// 股息: this month's and all the dividends, then what they return.
  List<Widget> _dividendsTab(int year, int month) {
    final book = widget.book;
    return [
      Container(
        padding: const EdgeInsets.fromLTRB(
          Space.s4,
          Space.s3,
          Space.s4,
          Space.s3,
        ),
        decoration: BoxDecoration(
          color: AppColors.group,
          borderRadius: BorderRadius.circular(Radii.largeIncreased),
        ),
        child: Row(
          children: [
            const SquareIcon(
              Glyph.dividend,
              Palette.gold,
              size: IconTile.medium,
            ),
            const SizedBox(width: Space.s3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(InvestWords.paidIn(month), style: mutedSmall),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      book.orDots(
                        groupDigits(book.reads.dividendsIn(year, month)),
                      ),
                      style: const TextStyle(
                        fontSize: TextSize.large,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: Space.s2),
            // Long sums shrink to fit rather than run into each other.
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  const Text(InvestWords.paidInAll, style: mutedSmall),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerRight,
                    child: Text(
                      book.money(book.reads.dividendsPaid),
                      style: const TextStyle(
                        fontSize: TextSize.heading,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      InvestReturns(book: book),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final book = widget.book;
    final market = widget.book.reads.quotes;
    return ListenableBuilder(
      listenable: Listenable.merge([
        widget.book.view.watch(const {BookTopic.entries, BookTopic.market}),
        if (market != null) _Heard(market),
      ]),
      builder: (context, _) {
        final (year, month) = _month;
        final list = HeadedList(
          // Pulled down to fetch the closes again, even when empty.
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s4),
          header: CenterHeader(InvestWords.title, onBack: widget.nav.back),
          children: [
            InvestHero(book: book),
            const SizedBox(height: Space.s3),
            BigSegments(
              items: const [
                (Glyph.pie, InvestWords.holdings, Palette.indigo),
                (Glyph.dividend, Words.dividend, Palette.gold),
              ],
              selected: _tab,
              onChanged: (i) => setState(() => _tab = i),
            ),
            const SizedBox(height: Space.s4),
            if (_tab == 0)
              ..._holdingsTab(market)
            else
              ..._dividendsTab(year, month),
          ],
        );
        if (market == null) return list;
        return RefreshIndicator(
          onRefresh: () => market.refresh(force: true),
          child: list,
        );
      },
    );
  }
}

/// The app's closes heard as any other change.
final class _Heard implements Listenable {
  const _Heard(this.quotes);

  final Quotes quotes;

  @override
  void addListener(VoidCallback listener) => quotes.addListener(listener);

  @override
  void removeListener(VoidCallback listener) => quotes.removeListener(listener);
}
