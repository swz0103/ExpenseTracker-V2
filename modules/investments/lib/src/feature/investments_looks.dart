import 'package:design/feedback.dart';
import 'package:flutter/material.dart';
import 'package:ledger_entries/model.dart' show Entry;

import '../calc/past_splits.dart' show isKeptSplit;
import '../calc/stock_names.dart' show StockNames;
import '../model/past_trades.dart';
import '../model/words.dart' show PastWords;
import 'investments_page_book.dart';
import 'past_trade_sheet.dart';

/// What the app draws and asks for 投資: a day picked, and a change the
/// book may refuse.
final class InvestmentsLooks {
  const InvestmentsLooks({required this.pickDate, required this.refusalShown});

  /// A day picked up to `latest`; null when closed.
  final Future<DateTime?> Function(
    BuildContext context, {
    required String title,
    required DateTime selected,
    required DateTime latest,
  })
  pickDate;

  /// Runs `command`; when the book refuses it, says why and returns
  /// false.
  final bool Function(BuildContext context, void Function() command)
  refusalShown;
}

/// 過往投資 as its page and sheets are given it: the book as 投資 draws it
/// ([book]) and what the app draws for it ([looks]).
final class PastScope {
  const PastScope(this.book, this.looks);

  final InvestmentsPageBook book;
  final InvestmentsLooks looks;

  PastTrades get past => book.reads.past;

  /// The stocks' names; none when they cannot be had, which is noted: the
  /// codes are then typed.
  Future<StockNames> names() async {
    try {
      return await past.stocks();
    } on Object catch (error, stack) {
      // Kept in the app's log through the book; the codes are typed then.
      book.reads.record(PastWords.namesStep, error, stack);
      return StockNames.none;
    }
  }

  /// Keeps [trades] in place of those of the ids [replacing]; what takes
  /// it back, or null when the book refuses, which is said.
  VoidCallback? keep(
    BuildContext context,
    List<Entry> trades, {
    Iterable<String> replacing = const [],
  }) {
    VoidCallback? undo;
    looks.refusalShown(
      context,
      () => undo = past.keep(trades, replacing: replacing),
    );
    return undo;
  }

  /// Tells [done] with 復原, which runs [undo].
  void tell(BuildContext context, String done, VoidCallback undo) {
    // The page may be gone by then; the note is still there.
    final messenger = ScaffoldMessenger.of(context);
    showUndo(
      context,
      done,
      () => looks.refusalShown(
        context.mounted ? context : messenger.context,
        undo,
      ),
    );
  }

  /// Opens the past trade [e] to change; a split kept beside the trades is
  /// worked out, not written, so nothing opens.
  void open(BuildContext context, Entry e) {
    if (!isKeptSplit(e)) editPastTrade(context, this, trade: e).ignore();
  }
}
