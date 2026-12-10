import 'package:design/display/amount.dart' show AmountSense;
import 'package:design/display/shown.dart';
import 'package:domain/investments.dart'
    show Holding, HoldingStatus, holdingStatus;
import 'package:shell/book.dart' show BookView;

import '../model/investments_book.dart';

/// The book as 投資與股息, a holding's page and the button on 更多 draw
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
}
