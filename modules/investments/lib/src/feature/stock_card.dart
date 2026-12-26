import 'package:design/design_system.dart';
import 'package:design/display/amount.dart';
import 'package:design/haptics.dart';
import 'package:design/invest_colors.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/words/status_words.dart';
import 'package:domain/investments.dart'
    show Holding, HoldingStatus, holdingStatus;
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';

import '../calc/short_names.dart' show longestGivenName;
import '../model/words.dart';
import 'investments_page_book.dart';

/// Stocks of one kind on 投資 under their [name] and how many, the most
/// money first, two to a row; one to a row with large text, or when a
/// close or a sum would be shrunk to fit half a page.
class StockGroup extends StatelessWidget {
  const StockGroup({
    super.key,
    required this.book,
    required this.name,
    required this.stocks,
    required this.names,
    required this.onOpen,
    required this.onRename,
  });

  final InvestmentsPageBook book;

  /// ETF, 個股 or 已賣光.
  final String name;
  final List<Holding> stocks;

  /// What each stock is called, by code.
  final Map<String, String> names;
  final ValueChanged<Holding> onOpen;

  /// Calls a stock by another name.
  final ValueChanged<Holding> onRename;

  @override
  Widget build(BuildContext context) {
    final ordered = [...stocks]..sort((a, b) => b.value.compareTo(a.value));
    final count = countOf(ordered.length, CountUnit.stocks);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: Space.s4, bottom: Space.s2),
          child: Semantics(
            header: true,
            label: InvestWords.group(name, count),
            excludeSemantics: true,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.baseline,
              textBaseline: TextBaseline.alphabetic,
              children: [
                Text(
                  name,
                  style: const TextStyle(
                    fontSize: TextSize.title,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(width: Space.s1),
                Text(count, style: mutedSmall),
              ],
            ),
          ),
        ),
        CardGrid(
          [
            for (final h in ordered)
              StockCard(
                key: ValueKey(h.code),
                book: book,
                held: h,
                name: names[h.code] ?? h.code,
                onTap: () => onOpen(h),
                onRename: () => onRename(h),
              ),
          ],
          columns: largeText(context) ? 1 : 2,
          gap: Space.s2,
          fit: FigureFit(
            [for (final h in ordered) StockCard.figureOf(book, h)],
            StockCard.figureStyle,
            across: StockCard.padding * 2,
          ),
        ),
      ],
    );
  }
}

/// A stock on 投資, everything in the middle: its name with its code on a
/// small white label, the last close in red or green, and today's move of
/// a share with the shares held. One sold out shows what it made in all,
/// as its own page does. A tap opens it; a long press renames it, which
/// 改簡稱 under the list does too.
class StockCard extends StatelessWidget {
  const StockCard({
    super.key,
    required this.book,
    required this.held,
    required this.name,
    required this.onTap,
    required this.onRename,
  });

  final InvestmentsPageBook book;
  final Holding held;
  final String name;
  final VoidCallback onTap;
  final VoidCallback onRename;

  static const padding = Space.s3;

  static const figureStyle = TextStyle(
    fontSize: TextSize.large,
    fontWeight: FontWeight.w800,
    height: 1.2,
  );

  static bool _soldOut(Holding held) =>
      holdingStatus(held.shares) == HoldingStatus.soldOut;

  /// The card's large figure: the last close, or what a stock sold out
  /// made.
  static String figureOf(InvestmentsPageBook book, Holding held) =>
      _soldOut(held) ? book.orDots(signed(held.made)) : stockPrice(held.price);

  /// Red or green for the close's way, or what a stock sold out made; ink
  /// for neither, and before a close came.
  Color get _tone {
    final way = _soldOut(held)
        ? held.made
        : book.reads.hasQuote(held.code)
        ? held.move
        : 0;
    return way == 0 ? AppColors.ink : book.tone(way);
  }

  /// The card in one breath.
  String get _said => [
    name,
    if (name != held.code) held.code,
    if (_soldOut(held)) ...[
      StatusWords.soldOut,
      ListWords.allMade,
      book.spoken(held.made, sense: AmountSense.gain),
    ] else ...[
      ListWords.spokenPrice(stockPrice(held.price)),
      book.spokenMove(held),
      ListWords.spokenShares(book.spokenShares(held.shares)),
    ],
  ].join('，');

  @override
  Widget build(BuildContext context) {
    final shape = BorderRadius.circular(Radii.largeIncreased);
    return Semantics(
      container: true,
      button: true,
      label: _said,
      onTap: onTap,
      customSemanticsActions: {
        const CustomSemanticsAction(label: ListWords.rename): onRename,
      },
      excludeSemantics: true,
      child: Pressable(
        depth: 0.98,
        child: Material(
          color: InvestColors.card,
          borderRadius: shape,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () {
              Haptics.selection();
              onTap();
            },
            onLongPress: onRename,
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: padding,
                vertical: Space.s2,
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _nameAndCode(),
                  _middle(
                    figureOf(book, held),
                    figureStyle.copyWith(color: _tone),
                  ),
                  if (_soldOut(held))
                    _middle(ListWords.allMade, mutedSmall)
                  else
                    _moveAndShares(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Today's move of a share in its colour and bold, the shares held
  /// quiet beside it (2026-12-25); an earlier close's day, or none come,
  /// is quiet too.
  Widget _moveAndShares() => Wrap(
    alignment: WrapAlignment.center,
    spacing: Space.s1,
    children: [
      OneLine(
        book.move(held),
        style: book.moveKnown(held.code)
            ? mutedSmall.copyWith(color: _tone, fontWeight: FontWeight.w800)
            : mutedSmall,
      ),
      OneLine(
        ListWords.sharesHeld(book.shares(held.shares)),
        style: mutedSmall,
      ),
    ],
  );

  static Widget _middle(String words, TextStyle style) => OneLine(
    words,
    alignment: Alignment.center,
    textAlign: TextAlign.center,
    style: style,
  );

  /// The name, and its code beside it or, when both do not fit, under it.
  /// A name of up to twelve characters keeps to one line, a little
  /// smaller; a longer one takes two rather than be cut.
  Widget _nameAndCode() {
    const style = TextStyle(
      fontSize: TextSize.body,
      fontWeight: FontWeight.w700,
    );
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: Space.s1,
      runSpacing: Space.half,
      children: [
        if (name.characters.length <= longestGivenName)
          OneLine(name, least: 0.7, style: style)
        else
          WholeText(name, lines: 2, textAlign: TextAlign.center, style: style),
        if (name != held.code) _code(),
      ],
    );
  }

  /// The code in 投資's own colour, bold, so it is told from the name
  /// (2026-12-20).
  static const _codeStyle = TextStyle(
    fontSize: TextSize.tiny,
    fontWeight: FontWeight.w800,
    color: AppColors.investment,
  );

  Widget _code() => Container(
    padding: const EdgeInsets.symmetric(horizontal: Space.s1),
    decoration: BoxDecoration(
      color: AppColors.white,
      borderRadius: BorderRadius.circular(Radii.extraSmall),
    ),
    child: Text(held.code, style: _codeStyle),
  );
}
