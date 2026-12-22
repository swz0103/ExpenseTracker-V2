@Tags(['timing'])
library;

import 'dart:io';

import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/features/tags/model/tag_summary.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/held.dart';
import '../support/timing_gate.dart';
import '../support/whole_book_reads.dart';

/// Review 86, R86-3: 標籤與商家 read the tag of the latest entry, that
/// tag as a project and every tag by year with a pass over the whole book
/// each, on every build (13.5 ms at 100,000 entries on the host). They
/// are now kept per change of the entries, read from the month counts.
///
/// On the demo book with 100,000 entries more (a tag on one in seven, 40
/// tags), the page's three reads are gated as shares of the old three
/// passes, the least of [gateTries] runs: a build with nothing changed,
/// and the first build after a save. With `BENCH=1` the times are
/// printed.
void main() {
  final bench = Platform.environment['BENCH'] != null;

  test('標籤與商家 reads the book once per change, not per build', () async {
    final ledger = demoLedger();
    final today = ledger.today;
    final accounts = [
      for (final a in ledger.accounts.all)
        if (!a.kind.isDebt) a.id,
    ];
    final spending = [
      for (final c in ledger.categories.forEntries(income: false)) c.name,
    ];
    ledger.entryCommands.addAll([
      for (var i = 0; i < 100000; i++)
        Entry(
          id: 'b$i',
          date: today.subtract(Duration(days: i * 1095 ~/ 100000)),
          type: EntryType.expense,
          amount: 40 + i * 37 % 900,
          account: accounts[i % accounts.length],
          category: spending[i % spending.length],
          merchant: '店${i % 300}',
          tags: i % 7 == 0 ? ['旅行${i % 40}'] : const [],
        ),
    ]);
    var saved = 0;
    void save() => ledger.entryCommands.add(
      Entry(
        id: 'n${saved++}',
        date: today,
        type: EntryType.expense,
        amount: 50,
        account: accounts.first,
        category: spending.first,
        merchant: '店1',
      ),
    );
    // What the cover and the years of tags_page.dart read on a build; the
    // squares sum each tag shown the same way as the cover (tagSummaryOf).
    void build() {
      final latest = ledger.nameService.latestTag;
      if (latest != null) tagSummaryOf(ledger.nameService, latest, today);
      ledger.nameService.tagsByYear;
    }

    Future<int> timed(void Function() run, {bool saving = false}) =>
        leastOf(gateTries, () async {
          if (saving) save();
          final watch = Stopwatch()..start();
          run();
          return watch.elapsedMicroseconds;
        });

    final before = WholeBookReads(ledger);
    for (var i = 0; i < _warmUps; i++) {
      save();
      build();
    }
    await timingGate('tag_reads', () async {
      final old = await timed(() {
        final latest = before.latestTag();
        if (latest != null) before.tagSummary(latest);
        before.tagsByYear();
      });
      final saved1 = await timed(build, saving: true);
      final kept = await timed(build);
      // A build with nothing changed gives the very lists the last one
      // did.
      expect(
        identical(ledger.nameService.tagsByYear, ledger.nameService.tagsByYear),
        isTrue,
      );
      expect(ledger.nameService.latestTag, before.latestTag());
      if (bench) {
        // ignore: avoid_print
        print(
          '標籤與商家 old $old µs a build; after a save $saved1 µs, '
          'nothing changed $kept µs',
        );
      }
      return Bounded({
        'the tag reads after a save ($saved1 µs) of a pass over every '
            'entry ($old µs)': Bound.atMost(
          saved1 / old,
          _savedMost,
        ),
        'a build with nothing changed ($kept µs) of the old': Bound.atMost(
          kept / old,
          _keptMost,
        ),
        'the tag reads after a save, µs': Bound.atMost(saved1, _savedCeilingUs),
      });
    });
  }, timeout: const Timeout(Duration(minutes: 3)));
}

/// The saves read after before any is timed.
const _warmUps = 5;

/// The largest share of the old passes the reads may take after a save,
/// about twice the worst measured (thresholds.md).
const _savedMost = 0.25;

/// The largest share a build with nothing changed may take: no pass,
/// about twice the worst measured.
const _keptMost = 0.001;

/// A ceiling in µs, whatever the old way takes: about ten times the
/// largest measured (thresholds.md, "Loose ceilings beside the shares").
/// A share cannot see a slowdown of the code both ways share; this sees
/// a large one.
const _savedCeilingUs = 7000;
