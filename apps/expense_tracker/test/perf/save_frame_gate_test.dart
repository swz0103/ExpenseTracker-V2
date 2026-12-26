import 'package:expense_tracker/src/app/demo/seed.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/places.dart';

/// The frame a save draws on 紀錄 at the standard text size, as the
/// emulator bench's `save` times it (integration_test/bench_test.dart):
/// an entry from long ago added while the records show. Counted, not
/// timed, so the same on every machine and every run: the widgets built
/// again, the render objects laid out again and painted again, the words
/// measured again, and the frame's timeline blocks. A change that makes
/// this frame do more, such as a row's words that measure themselves or
/// read the text size in a way that lays them out again (A11Y-01's
/// `WholeText` and `OneLine` must cost a plain Text's at 100%), fails
/// here, on the host, before a phone's noisy figure does; one that makes
/// it do less lowers the number. Every count is checked before the test
/// fails, so a change that moves two says both at once.
///
/// The book is the demo's (`demoLedger`), not the bench's 3,600 entries:
/// test/perf/thresholds.md's 775 widgets built is the bench's book, and
/// 783 here is the demo's, whose 紀錄 shows other rows (review 132).
void main() {
  /// The most of each, as measured. One [Semantics] more since A11Y-02:
  /// the balance card at the top of 紀錄 is a block of its own (so 20
  /// laid out, not 19, and 783 built either way). 687 since 紀錄 folds
  /// the weeks before this one (2026-12-20): fewer rows on screen; one
  /// more of each (688, 90, 114) since the month has a row of its own
  /// under the title (2026-12-21). 690, 95 and 120 since the lower rows
  /// of 2026-12-22: one more week folded is on screen, and the filter
  /// button is a `ButtonFace`, its face drawn apart from what is pressed.
  /// 688, 97 and 122 since 收入 and 支出 stand beside their figures
  /// (2026-12-23): two columns fewer to build, two gaps more to paint.
  /// 582 and nothing laid out or painted since 紀錄 has no card of figures
  /// at its top (2026-12-25): its pills are kept as built, and an entry of
  /// another month changes nothing on screen. 581 since a day's heading
  /// says its month by itself (2026-12-26).
  const most = {
    'built': 581,
    'laid out': 0,
    // Render objects painted: the timeline's blocks named for a render
    // object (debugProfilePaintsEnabled), as RenderParagraph.
    'painted': 0,
    // Every block of the frame's timeline: the render objects painted,
    // and the frame's phases (BUILD, LAYOUT, PAINT, COMPOSITING,
    // SEMANTICS and the rest) and the layout's dry baselines.
    'timeline blocks': 18,
    'words': 0,
  };

  testWidgets('a save on 紀錄 does no more than it did', (tester) async {
    final ledger = demoLedger();
    await show(tester, 412, 1, height: 915, book: ledger);
    await tester.pumpAndSettle();
    await go(tester, ['^紀錄']);
    await tester.pumpAndSettle();
    final oldest = ledger.entries.all.reduce(
      (a, b) => a.date.isBefore(b.date) ? a : b,
    );

    var built = 0;
    var laidOut = 0;
    var words = 0;
    var blocks = <TimedBlock>[];
    debugOnRebuildDirtyWidget = (_, _) => built++;
    final print = debugPrint;
    debugPrint = (String? message, {int? wrapWidth}) {
      if (message == null || !message.contains('Laying out')) return;
      laidOut++;
      if (message.contains('RenderParagraph')) words++;
    };
    debugPrintLayouts = true;
    debugProfilePaintsEnabled = true;
    FlutterTimeline.debugCollectionEnabled = true;
    FlutterTimeline.debugReset();
    try {
      ledger.entryCommands.add(oldest.withId('gate'));
      await tester.pump();
      blocks = FlutterTimeline.debugCollect().timedBlocks;
    } finally {
      FlutterTimeline.debugCollectionEnabled = false;
      debugProfilePaintsEnabled = false;
      debugPrintLayouts = false;
      debugPrint = print;
      debugOnRebuildDirtyWidget = null;
    }

    final found = {
      'built': built,
      'laid out': laidOut,
      'painted': blocks.where((b) => _paints.hasMatch(b.name)).length,
      'timeline blocks': blocks.length,
      'words': words,
    };
    final faults = [
      for (final MapEntry(key: what, value: count) in found.entries)
        if (count > most[what]!)
          '$count $what again; it was ${most[what]}'
        else if (count < most[what]!)
          'fewer $what now: lower its number to $count',
    ];
    expect(faults, isEmpty, reason: 'a save on 紀錄: ${faults.join('; ')}');
    // The undo note's timer.
    await tester.pumpAndSettle(const Duration(seconds: 10));
  });
}

/// A timeline block of a render object's paint, such as RenderParagraph
/// or _RenderFit; not a phase of the frame, nor a layout's
/// `RenderRepaintBoundary.getDryBaseline`.
final _paints = RegExp(r'^_?Render[A-Za-z]*$');
