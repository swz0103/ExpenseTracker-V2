import 'package:design/design_system.dart';
import 'package:design/dialogs.dart';
import 'package:design/display/amount.dart' show AmountSense;
import 'package:design/display/date.dart';
import 'package:design/glyphs.dart';
import 'package:design/motion.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/words/status_words.dart';
import 'package:design/words/words.dart';
import 'package:domain/investments.dart' show Holding;
import 'package:flutter/material.dart';
import 'package:ledger_entries/model.dart' show EntryType;
import 'package:shell/book.dart' show BookTopic, ShellNav;

import '../calc/short_names.dart' show longestGivenName;
import '../model/investments_book.dart';
import '../model/words.dart';
import 'investments_hero.dart';
import 'investments_module.dart' show InvestmentsPages;
import 'investments_page_book.dart';
import 'investments_returns.dart';
import 'stock_card.dart';

/// 投資: what is held as a ring, what it made, then 持股, a card for each
/// stock, two to a row, or 股息, what they pay.
class InvestmentsPage extends StatefulWidget {
  const InvestmentsPage({
    super.key,
    required this.book,
    required this.nav,
    required this.onFees,
  });

  final InvestmentsPageBook book;
  final ShellNav nav;

  /// Opens what the broker charges.
  final VoidCallback onFees;

  @override
  State<InvestmentsPage> createState() => _InvestmentsPageState();
}

class _InvestmentsPageState extends State<InvestmentsPage> {
  /// 持股 or 股息.
  var _tab = 0;

  /// Where the two tabs start, to bring them to the top.
  final _tabs = GlobalKey();

  InvestmentsPageBook get _book => widget.book;

  void _open(Holding held) =>
      widget.nav.open(InvestmentsPages.holding, id: held.code);

  void _openPast() => widget.nav.open(InvestmentsPages.past);

  /// 持股, from the ring's smaller holdings: brought to the top of the
  /// page.
  void _showHoldings() {
    setState(() => _tab = 0);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final tabs = _tabs.currentContext;
      if (tabs == null) return;
      Scrollable.ensureVisible(
        tabs,
        duration: Motion.of(context, Motion.medium2),
        curve: Curves.easeInOut,
      );
    });
  }

  /// Asks what to call [held] on this page, and keeps it; the name it
  /// goes by on its own takes the person's away.
  Future<void> _rename(Holding held) async {
    final own = _book.shortNames(given: false)[held.code] ?? held.code;
    final name = await askText(
      context,
      ListWords.rename,
      initial: _book.shortNames()[held.code] ?? own,
      body: ListWords.renameWhy(own, longestGivenName),
    );
    if (name == null) return;
    _book.reads.shortNames.keep(
      held.code,
      name == own ? null : name.characters.take(longestGivenName).toString(),
    );
  }

  /// Asks which stock to rename: the way there without a long press.
  Future<void> _renameOne() async {
    final names = _book.shortNames();
    final held = await chooseOne<Holding>(
      context,
      [..._book.held, ..._book.soldOut],
      title: ListWords.renameWhich,
      label: (h) => names[h.code] ?? h.code,
      detail: (h) => h.name.isEmpty ? h.code : '${h.code} · ${h.name}',
    );
    if (held != null && mounted) await _rename(held);
  }

  /// What the holdings cost, and when their closes came or why they did
  /// not; a tap on that fetches them now, as pulling the page down does.
  Widget _costAndCloses(Quotes? market) {
    final cost = KeepFigures(
      child: Text(
        InvestWords.cost(_book.money(_book.reads.costBasis)),
        semanticsLabel: InvestWords.cost(
          _book.spoken(_book.reads.costBasis, sense: AmountSense.plain),
        ),
        style: mutedSmall,
      ),
    );
    final busy = market?.busy ?? false;
    final words = switch ((market?.problem, _book.reads.quotedOn)) {
      (final problem?, _) => problem,
      (_, null) => InvestWords.offline,
      _ when busy => InvestWords.updating,
      (_, final day?) => InvestWords.closedOn(formatMd(day)),
    };
    final said = WholeText(words, lines: 2, style: mutedSmall);
    final closes = market == null
        ? said
        : Semantics(
            button: true,
            enabled: !busy,
            hint: ListWords.update,
            child: InkWell(
              onTap: busy ? null : () => market.refresh(force: true),
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: Space.target),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(child: said),
                    const SizedBox(width: Space.s1),
                    const GlyphIcon(
                      Glyph.reset,
                      size: 16,
                      color: AppColors.muted,
                    ),
                  ],
                ),
              ),
            ),
          );
    return Padding(
      padding: const EdgeInsets.only(top: Space.s2),
      // Beside each other, or one under another when both do not fit: a
      // large book's 成本 left the closes' day too little room beside it,
      // and 10/2 broke.
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: Space.s2,
        children: [if (_book.reads.holdings.isNotEmpty) cost, closes],
      ),
    );
  }

  List<Widget> _holdingsTab(Quotes? market) {
    final book = _book;
    if (book.reads.holdings.isEmpty) {
      return [
        _costAndCloses(market),
        EmptyState(
          glyph: Glyph.pie,
          color: Palette.indigo,
          message: InvestWords.noHoldings,
          action: InvestWords.firstBuy,
          onAction: () => widget.nav.compose(type: EntryType.buy),
        ),
        Center(
          child: TextButton(
            onPressed: _openPast,
            style: wordButton(AppColors.accent),
            child: const Text(PastWords.title),
          ),
        ),
      ];
    }
    final names = book.shortNames();
    // Sold-out stocks are listed apart and not counted as holdings.
    final groups = [
      (
        ListWords.etf,
        [
          for (final h in book.held)
            if (book.reads.isEtf(h.code)) h,
        ],
      ),
      (
        InvestWords.shares,
        [
          for (final h in book.held)
            if (!book.reads.isEtf(h.code)) h,
        ],
      ),
      (StatusWords.soldOut, book.soldOut),
    ];
    return [
      _costAndCloses(market),
      for (final (name, stocks) in groups)
        if (stocks.isNotEmpty)
          StockGroup(
            key: ValueKey(name),
            book: book,
            name: name,
            stocks: stocks,
            names: names,
            onOpen: _open,
            onRename: _rename,
          ),
      Center(
        child: TextButton.icon(
          onPressed: _renameOne,
          icon: const GlyphIcon(Glyph.edit, size: 16),
          label: const Text(ListWords.rename),
          style: wordButton(AppColors.accent),
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final book = _book;
    final market = book.reads.quotes;
    final names = book.reads.shortNames;
    return ListenableBuilder(
      listenable: Listenable.merge([
        book.view.watch(const {BookTopic.entries, BookTopic.market}),
        if (market != null) _Heard(market.addListener, market.removeListener),
        _Heard(names.addListener, names.removeListener),
      ]),
      builder: (context, _) {
        final list = HeadedList(
          // Pulled down to fetch the closes again, even when empty.
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s4),
          header: CenterHeader(
            ListWords.title,
            onBack: widget.nav.back,
            actions: [
              HeaderButton(
                glyph: Glyph.clockDollar,
                label: PastWords.title,
                onTap: _openPast,
              ),
              HeaderButton(
                glyph: Glyph.percent,
                label: Words.brokerFee,
                onTap: widget.onFees,
              ),
            ],
          ),
          children: [
            if (book.reads.holdings.isNotEmpty)
              InvestHero(book: book, onOthers: _showHoldings),
            const SizedBox(height: Space.s2),
            Segments(
              key: _tabs,
              labels: const [InvestWords.holdings, Words.dividend],
              selected: _tab,
              onChanged: (i) => setState(() => _tab = i),
            ),
            if (_tab == 0)
              ..._holdingsTab(market)
            else
              InvestReturns(book: book),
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

/// The app's closes, or its short names, heard as any other change.
final class _Heard implements Listenable {
  const _Heard(this._add, this._remove);

  final void Function(VoidCallback listener) _add;
  final void Function(VoidCallback listener) _remove;

  @override
  void addListener(VoidCallback listener) => _add(listener);

  @override
  void removeListener(VoidCallback listener) => _remove(listener);
}
