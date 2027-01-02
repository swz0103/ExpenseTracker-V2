import 'package:core/money/amount_format.dart' show trimmedDecimals;
import 'package:design/design_system.dart';
import 'package:design/display/amount.dart';
import 'package:design/display/date.dart';
import 'package:design/glyphs.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/words/words.dart';
import 'package:flutter/material.dart';

import '../calc/past_drafts.dart';
import '../calc/statement.dart';
import '../calc/stock_names.dart';
import '../model/words.dart';
import 'investments_looks.dart';
import 'stock_picker.dart';

/// What was added of the statements, and what takes it back.
typedef StatementDone = ({String words, VoidCallback undo});

/// 匯入對帳單: the trades [found], the new ones ticked, and under them
/// those the book has already. Nothing is kept until 加入.
class StatementPage extends StatefulWidget {
  const StatementPage({
    super.key,
    required this.scope,
    required this.found,
    required this.files,
    required this.names,
  });

  final PastScope scope;
  final Statement found;

  /// How many files it was read of.
  final int files;
  final StockNames names;

  @override
  State<StatementPage> createState() => _StatementPageState();
}

class _StatementPageState extends State<StatementPage> {
  /// The stock a name of the statement is, as the person said.
  final _told = <String, String>{};

  late var _rows = _read();

  /// The places in [_rows] of those to add.
  late final _ticked = {
    for (final (i, row) in _rows.indexed)
      if (row.ready) i,
  };

  List<StatementRow> _read() => statementRows(
    widget.found,
    names: widget.names,
    told: _told,
    tradesOf: widget.scope.book.reads.tradesOf,
  );

  void _tap(int i) {
    if (_rows[i].code == null) {
      _ask(i).ignore();
      return;
    }
    setState(() => _ticked.contains(i) ? _ticked.remove(i) : _ticked.add(i));
  }

  /// Asks which stock the row at [i] is of; every row of its name is then.
  Future<void> _ask(int i) async {
    final name = _rows[i].trade.name;
    final code = await pickStock(
      context,
      names: Future.value(widget.names),
      held: widget.scope.book.reads.holdings,
      title: name,
    );
    if (code == null || !mounted) return;
    setState(() {
      _told[name] = code;
      _rows = _read();
      for (final (i, row) in _rows.indexed) {
        if (row.trade.name == name && row.ready) _ticked.add(i);
      }
    });
  }

  void _add() {
    final trades = statementEntries([
      for (final (i, row) in _rows.indexed)
        if (_ticked.contains(i)) row,
    ], newId: widget.scope.past.newId);
    final undo = widget.scope.keep(context, trades);
    if (undo == null) return;
    Navigator.of(context).pop<StatementDone>((
      words: PastWords.addedMany(countOf(trades.length, CountUnit.entries)),
      undo: undo,
    ));
  }

  @override
  Widget build(BuildContext context) {
    final fresh = [
      for (final (i, row) in _rows.indexed)
        if (!row.known) i,
    ];
    final known = [
      for (final (i, row) in _rows.indexed)
        if (row.known) i,
    ];
    return Scaffold(
      backgroundColor: AppColors.paper,
      // The foot stands under a note said on the page.
      bottomNavigationBar: SafeArea(child: _foot()),
      body: SafeArea(
        bottom: false,
        child: HeadedList.lazy(
          padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s4),
          header: CenterHeader(
            PastWords.importTitle,
            onBack: () => Navigator.of(context).pop(),
          ),
          runs: [
            LineRun.one(_hero()),
            LineRun(fresh.length, (i) => _row(fresh[i])),
            if (known.isNotEmpty)
              LineRun.one(const SectionTitle(PastWords.known)),
            LineRun(known.length, (i) => _row(known[i])),
          ],
        ),
      ),
    );
  }

  Widget _hero() {
    final off = _rows.where((row) => !row.trade.agrees).length;
    final unread = widget.found.unread;
    return HeroFigure(
      icon: Glyph.fileInvoice,
      label: PastWords.found(countOf(widget.files, CountUnit.pieces)),
      value: countOf(_rows.length, CountUnit.entries),
      sub: off == 0
          ? PastWords.allAgree
          : PastWords.disagree(countOf(off, CountUnit.entries)),
      child: unread == 0
          ? null
          : Text(
              PastWords.unread(countOf(unread, CountUnit.entries)),
              style: mutedSmall,
            ),
    );
  }

  Widget _row(int i) => Padding(
    key: ValueKey(i),
    padding: const EdgeInsets.only(top: Space.s2),
    child: StatementTradeRow(
      scope: widget.scope,
      row: _rows[i],
      name: switch (_rows[i]) {
        StatementRow(trade: StatementTrade(name: ''), :final code) =>
          widget.names.names[code] ?? '',
        StatementRow(:final trade) => trade.name,
      },
      ticked: _ticked.contains(i),
      onTap: () => _tap(i),
    ),
  );

  Widget _foot() {
    final count = countOf(_ticked.length, CountUnit.entries);
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        Space.s5,
        Space.s2,
        Space.s5,
        Space.s4,
      ),
      child: Row(
        children: [
          Expanded(
            child: PanelButton(
              Words.cancel,
              onTap: () => Navigator.of(context).pop(),
            ),
          ),
          const SizedBox(width: Space.s2),
          Expanded(
            flex: 2,
            child: PanelButton(
              PastWords.addTicked(count),
              color: _ticked.isEmpty ? null : AppColors.accent,
              onTap: _ticked.isEmpty ? null : _add,
            ),
          ),
        ],
      ),
    );
  }
}

/// A trade of a statement: whether it is to be added, its stock, its day,
/// shares and price, its fee and tax, and what it came to with them.
class StatementTradeRow extends StatelessWidget {
  const StatementTradeRow({
    super.key,
    required this.scope,
    required this.row,
    required this.name,
    required this.ticked,
    required this.onTap,
  });

  final PastScope scope;
  final StatementRow row;
  final String name;
  final bool ticked;
  final VoidCallback onTap;

  static const _tick = 26.0;

  /// What is for the person to look at.
  static TextStyle get _askStyle =>
      mutedSmall.copyWith(color: AppColors.goldText);

  /// How many decimals a statement writes a price with: an average of
  /// several fills has up to four.
  static const _priceDecimals = 4;

  /// The price of [trade] as its statement writes it; worked back from the
  /// sum where it writes none.
  static String _priceOf(StatementTrade trade) => switch (trade.price) {
    final price? => trimmedDecimals(price, _priceDecimals),
    null => stockPrice(trade.amount / trade.shares),
  };

  Widget _tickMark() => Container(
    width: _tick,
    height: _tick,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: ticked ? solidFill(AppColors.accent) : PressColors.raised,
      shape: BoxShape.circle,
    ),
    child: ticked
        ? GlyphIcon(Glyph.check, size: 16, color: solidInk(AppColors.accent))
        : null,
  );

  /// Its stock, then its day, shares and price, then its fee and tax.
  Widget _words() {
    final StatementRow(:trade, :code) = row;
    final book = scope.book;
    final detail = code == null
        ? PastWords.unknownStock
        : PastWords.traded(
            formatDay(trade.day, today: book.view.today),
            trade.sell ? InvestWords.sell : InvestWords.buy,
            book.shares(trade.shares),
            book.orDots(_priceOf(trade)),
          );
    final charged = trade.fee > 0 || trade.tax > 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text.rich(
          TextSpan(
            text: name.isEmpty ? code : name,
            style: const TextStyle(
              fontSize: TextSize.title,
              fontWeight: FontWeight.w700,
            ),
            children: [
              if (code != null && name.isNotEmpty)
                TextSpan(text: ' $code', style: mutedSmall),
            ],
          ),
        ),
        const SizedBox(height: Space.half),
        KeepFigures(
          child: Text(detail, style: code == null ? _askStyle : mutedSmall),
        ),
        if (charged)
          KeepFigures(
            child: Text(
              PastWords.charged(
                sell: trade.sell,
                fee: trade.fee > 0 ? book.money(trade.fee) : null,
                tax: trade.tax > 0 ? book.money(trade.tax) : null,
              ),
              style: mutedSmall,
            ),
          ),
        if (!trade.agrees) Text(PastWords.disagrees, style: _askStyle),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final trade = row.trade;
    final paid = trade.sell
        ? trade.amount - trade.fee - trade.tax
        : trade.amount + trade.fee;
    return Semantics(
      button: true,
      selected: ticked,
      child: GroupBox(
        padding: const EdgeInsets.fromLTRB(
          Space.s3,
          Space.s3,
          Space.s4,
          Space.s3,
        ),
        onTap: onTap,
        child: Row(
          children: [
            _tickMark(),
            const SizedBox(width: Space.s3),
            Expanded(child: _words()),
            const SizedBox(width: Space.s2),
            KeepFigures(
              child: Text(
                scope.book.money(paid),
                style: const TextStyle(
                  fontSize: TextSize.large,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
