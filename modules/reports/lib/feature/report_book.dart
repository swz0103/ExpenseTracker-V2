import 'package:design/display/amount.dart' show AmountSense;
import 'package:design/display/shown.dart';
import 'package:design/glyphs.dart';
import 'package:flutter/widgets.dart';
import 'package:ledger_entries/model.dart';
import 'package:shell/book.dart';

import '../calc/period_tally.dart';
import '../model/report_reads.dart';

/// What the app draws for the report's page: a category's glyph, an
/// entry's row (with its badge, detail and 編輯/刪除), and what a
/// failure says and where it is kept. Given once, at the composition
/// root.
final class ReportsLooks {
  const ReportsLooks({
    required this.glyphOf,
    required this.entryRow,
    required this.problemNote,
    required this.record,
  });

  /// The glyph of a category's icon key.
  final Glyph Function(String icon) glyphOf;

  /// An entry's row in a list, over the book the page was given.
  final Widget Function(
    BookView book,
    Entry entry, {
    required ValueChanged<Entry> onOpen,
    required bool divider,
  })
  entryRow;

  /// What the person is told when a step failed, with the error.
  final String Function(String what, Object error) problemNote;

  /// Keeps the error of a step in the error log.
  final void Function(String what, Object error) record;
}

/// The book as the report's page reads and draws it: its [reads], the
/// shell's [view] of it (to watch it and to draw an entry's row) and the
/// app's [looks].
final class ReportBook implements ReportReads {
  const ReportBook(this.reads, this.view, this.looks);

  final ReportReads reads;
  final BookView view;
  final ReportsLooks looks;

  /// Tells when the parts of the book a report sums change: entries,
  /// accounts, categories and market prices (holdings valued at them).
  Listenable watch() => view.watch(const {
    BookTopic.entries,
    BookTopic.accounts,
    BookTopic.categories,
    BookTopic.market,
  });

  Shown get _shown => Shown(amountsHidden);

  /// [Shown.orDots] on this book.
  String orDots(String text) => _shown.orDots(text);

  /// [Shown.money] on this book.
  String money(int value) => _shown.money(value);

  /// [Shown.moneySigned] on this book.
  String moneySigned(int value) => _shown.moneySigned(value);

  /// [Shown.spoken] on this book.
  String spoken(int value, {AmountSense sense = AmountSense.signed}) =>
      _shown.spoken(value, sense: sense);

  /// The glyph of [category].
  Glyph glyphOf(ReportCategory category) => looks.glyphOf(category.icon);

  @override
  PeriodTally tallyBetween(DateTime from, DateTime to) =>
      reads.tallyBetween(from, to);

  @override
  (int, int) totalsBetween(DateTime from, DateTime to) =>
      reads.totalsBetween(from, to);

  @override
  Map<String, int> spendingBetween(DateTime from, DateTime to) =>
      reads.spendingBetween(from, to);

  @override
  int netWorthAt(DateTime day) => reads.netWorthAt(day);

  @override
  List<Entry> inMonth(int year, int month) => reads.inMonth(year, month);

  @override
  String? parentOf(String name) => reads.parentOf(name);

  @override
  DateTime get today => reads.today;

  @override
  int get revision => reads.revision;

  @override
  bool get amountsHidden => reads.amountsHidden;

  @override
  DateTime get firstDay => reads.firstDay;

  @override
  List<(String, int, int)> get tagStats => reads.tagStats;

  @override
  bool get hasHoldings => reads.hasHoldings;

  @override
  (int, int) monthTotals(int year, int month) => reads.monthTotals(year, month);

  @override
  ReportCategory category(String name) => reads.category(name);

  /// The same book as another of equal [reads] and [view] and the same
  /// [looks]: a page's report is kept for it across rebuilds, each of
  /// which makes the book anew (review 71, 1).
  @override
  bool operator ==(Object other) =>
      other is ReportBook &&
      other.reads == reads &&
      other.view == view &&
      identical(other.looks, looks);

  @override
  int get hashCode => Object.hash(reads, view, identityHashCode(looks));
}
