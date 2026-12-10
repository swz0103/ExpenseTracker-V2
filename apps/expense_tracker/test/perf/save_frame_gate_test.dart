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
/// again, the render objects laid out again and painted again, and the
/// words measured again. A change that makes this frame do more, such
/// as a row's words that measure themselves or read the text size in a
/// way that lays them out again (A11Y-01's `WholeText` and `OneLine`
/// must cost a plain Text's at 100%), fails here, on the host, before a
/// phone's noisy figure does; one that makes it do less lowers the
/// number.
void main() {
  /// The most of each, as measured. One [Semantics] more since A11Y-02:
  /// the balance card at the top of 紀錄 is a block of its own (so 20
  /// laid out, not 19, and 783 built either way).
  const most = {'built': 783, 'laid out': 20, 'painted': 115, 'words': 0};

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
    var painted = 0;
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
      painted = FlutterTimeline.debugCollect().timedBlocks.length;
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
      'painted': painted,
      'words': words,
    };
    for (final MapEntry(key: what, value: count) in found.entries) {
      final limit = most[what]!;
      expect(
        count,
        lessThanOrEqualTo(limit),
        reason: 'a save on 紀錄: $count $what again; it was $limit',
      );
      expect(
        count,
        limit,
        reason: 'a save on 紀錄: fewer $what now: lower its number to $count',
      );
    }
    // The undo note's timer.
    await tester.pumpAndSettle(const Duration(seconds: 10));
  });
}
