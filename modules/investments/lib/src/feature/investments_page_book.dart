import 'package:core/percent/percent.dart' show ratioTenths;
import 'package:design/display/amount.dart'
    show
        AmountSense,
        percentOf,
        percentSize,
        priceMove,
        ratioPercent,
        tenthsPercent;
import 'package:design/display/date.dart' show formatMd;
import 'package:design/display/shown.dart';
import 'package:design/theme.dart' show AppColors, Shade;
import 'package:design/words/words.dart' show Words;
import 'package:domain/investments.dart'
    show Holding, HoldingStatus, holdingStatus;
import 'package:shell/book.dart' show BookView;

import '../calc/short_names.dart' as names show shortNames;
import '../model/investments_book.dart';
import '../model/words.dart';

/// The book as 投資, a holding's page and the button on 更多 draw
/// it: [reads], what they read of the book, and [view], the page's book
/// (what it follows, its day and whether amounts are hidden). Each is
/// read from the one that answers it: nothing is forwarded (review 101,
/// R101-7).
final class InvestmentsPageBook {
  const InvestmentsPageBook(this.reads, this.view);

  final InvestmentsBook reads;
  final BookView view;

  /// The stocks with shares still held.
  List<Holding> get held => [
    for (final h in reads.holdings)
      if (holdingStatus(h.shares) == HoldingStatus.held) h,
  ];

  /// The stocks sold to the last share, kept for their history.
  List<Holding> get soldOut => [
    for (final h in reads.holdings)
      if (holdingStatus(h.shares) == HoldingStatus.soldOut) h,
  ];

  /// What each stock is called on 投資, by code: the name the person gave
  /// it, else its short one; without those [given], every one's own.
  Map<String, String> shortNames({bool given = true}) => names.shortNames(
    reads.holdings,
    isEtf: reads.isEtf,
    kept: (code) => given ? reads.shortNames?.of(code) : null,
  );

  /// The dividends that came this year so far.
  int get dividendsThisYear => [
    for (var month = 1; month <= DateTime.monthsPerYear; month++)
      reads.dividendsIn(view.today.year, month),
  ].fold(0, (sum, paid) => sum + paid);

  /// The dividends that came this month so far.
  int get dividendsThisMonth =>
      reads.dividendsIn(view.today.year, view.today.month);

  Shown get _shown => Shown(view.amountsHidden);

  /// [Shown.orDots] on this book.
  String orDots(String text) => _shown.orDots(text);

  /// [Shown.money] on this book.
  String money(int value) => _shown.money(value);

  /// [Shown.shares] on this book.
  String shares(int count) => _shown.shares(count);

  /// [Shown.spokenShares] on this book.
  String spokenShares(int count) => _shown.spokenShares(count);

  /// [Shown.spoken] on this book: 正／負 by default, 賺／賠 for a gain
  /// ([AmountSense.gain]), 漲／跌 for a move ([AmountSense.market]).
  String spoken(int value, {AmountSense sense = AmountSense.signed}) =>
      _shown.spoken(value, sense: sense);

  /// The colour of the book's own gain or move [value]: red up, green
  /// down (D165); ink while amounts are hidden, for the book's own
  /// direction is hidden with them (docs/product.md, review 143 MED-1).
  Shade tone(num value) =>
      view.amountsHidden ? AppColors.ink : AppColors.ofMarket(value);

  /// ▲ or ▼ for a holding's move today [change]; none while amounts are
  /// hidden: each holding's way is the book's own then, with one holding or
  /// all moving alike (docs/product.md, review 146 LOW-1).
  String arrow(int change) => view.amountsHidden
      ? ''
      : change >= 0
      ? '▲'
      : '▼';

  /// Whether what [code] moved on the latest day is known: not before a
  /// close of it came, nor when its close is of an earlier day or was
  /// typed by hand.
  bool moveKnown(String code) =>
      reads.hasQuote(code) &&
      reads.olderClose(code) == null &&
      reads.typedOn(code) == null;

  /// How far a share of [held] moved today, with its arrow ([arrow]), none
  /// when it did not move; the day of its close when that is an earlier
  /// one, and 「—」 while none came.
  String move(Holding held) => switch (held.change) {
    _ when reads.olderClose(held.code) != null => _closeDay(held.code),
    _ when !moveKnown(held.code) => '—',
    0 => priceMove(0),
    final change => '${arrow(change)}${priceMove(_perShare(held))}',
  };

  /// [move] as a screen reader says it, the way in words: 漲 8.00; only how
  /// far while amounts are hidden.
  String spokenMove(Holding held) {
    if (reads.olderClose(held.code) != null) return _closeDay(held.code);
    if (reads.typedOn(held.code) case final day?) {
      return InvestWords.typedOn(formatMd(day));
    }
    if (!moveKnown(held.code)) return InvestWords.noClose;
    final size = priceMove(_perShare(held));
    if (view.amountsHidden) return ListWords.moved(size);
    return switch (held.change) {
      0 => ListWords.flat,
      > 0 => '${Words.rise} $size',
      _ => '${Words.fall} $size',
    };
  }

  /// 9/26 收盤: the day of [code]'s older close.
  String _closeDay(String code) =>
      InvestWords.closeOn(formatMd(reads.olderClose(code)!));

  static double _perShare(Holding held) =>
      held.shares == 0 ? 0 : held.change / held.shares;

  /// [part] of [whole], the book's own gain or move, as a signed percent
  /// ([percentOf]); its size alone ([percentSize]) while amounts are
  /// hidden.
  String percent(int part, int whole) =>
      view.amountsHidden ? percentSize(part, whole) : percentOf(part, whole);

  /// The book's own yearly return [rate] as a signed percent; its size
  /// alone while amounts are hidden.
  String yearly(double rate) => view.amountsHidden
      ? tenthsPercent(ratioTenths(rate).abs())
      : ratioPercent(rate);
}
