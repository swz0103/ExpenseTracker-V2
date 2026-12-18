import 'package:design/glyphs.dart';
import 'package:flutter/material.dart';
import 'package:ledger_entries/model.dart';
import 'package:ledger_reports/src/feature/report_book.dart';
import 'package:ledger_reports/src/model/report_reads.dart';
import 'package:shell/book.dart';

import 'fake_source.dart';

/// A book as the report's page reads it, from a list of entries
/// ([FakeSource]), with its tags, holdings and categories as given.
class FakeReads extends FakeSource implements ReportReads {
  FakeReads(
    super.entries, {
    required super.today,
    super.parents,
    this.hidden = false,
    this.hasHoldings = false,
  });

  bool hidden;
  var changes = 0;

  @override
  final bool hasHoldings;

  @override
  int get revision => changes;

  @override
  DateTime get firstDay => entries.isEmpty
      ? today
      : entries.map((e) => e.date).reduce((a, b) => a.isBefore(b) ? a : b);

  @override
  List<(String, int, int)> get tagStats => [
    for (final (tag, amount) in tallyBetween(firstDay, today).tags)
      (tag, entries.where((e) => e.tags.contains(tag)).length, amount),
  ];

  @override
  (int, int) monthTotals(int year, int month) {
    final t = tallyBetween(
      DateTime.utc(year, month),
      DateTime.utc(year, month + 1, 0),
    );
    return (t.income, t.expense);
  }

  @override
  ReportCategory category(String name) =>
      ReportCategory(name, 'food', 0xFF5C9A83);
}

/// The shell's view of a book that never changes: [reads]' day, and its
/// amounts hidden as [FakeReads.hidden] says.
class FakeView implements BookView {
  FakeView(this.reads);

  final FakeReads reads;

  @override
  DateTime get today => reads.today;

  @override
  bool get amountsHidden => reads.hidden;

  @override
  Listenable watch(Set<BookTopic> topics) => _never;

  static final _never = ValueNotifier(0);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The frame: what the page asked of it.
class FakeNav implements ShellNav {
  final asked = <String>[];
  Future<bool> Function(String name, List<int> bytes)? save;

  @override
  void back() => asked.add('back');

  @override
  void showEntry(Entry entry) => asked.add('show ${entry.id}');

  @override
  Future<bool> Function(String name, List<int> bytes)? get saveFile => save;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The changes a page may make: none here.
class FakeEdits implements BookEdits {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// What the app draws, as plain stand-ins; failures are kept in [errors].
final errors = <String>[];
final looks = ReportsLooks(
  glyphOf: (icon) => Glyph.grid,
  entryRow: (book, entry, {required onOpen, required divider}) =>
      ListTile(title: Text('row ${entry.id}'), onTap: () => onOpen(entry)),
  problemNote: (what, error) => '$what: $error',
  record: (what, error, [stack]) => errors.add(what),
);

/// [reads] as the page draws it.
ReportBook bookOf(FakeReads reads) => ReportBook(reads, FakeView(reads), looks);
