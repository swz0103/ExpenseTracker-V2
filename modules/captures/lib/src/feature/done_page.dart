import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/words/status_words.dart';
import 'package:flutter/material.dart';
import 'package:ledger_entries/model/capture.dart';

import '../calc/notice.dart';
import '../model/words.dart';
import 'capture_row.dart';
import 'captures_looks.dart';

/// 處理過的: what was booked or left out, the latest spent first, each with
/// where it was heard of. A tap opens the record it was booked as; one
/// with none can be put back to wait.
class CapturesDonePage extends StatelessWidget {
  const CapturesDonePage({super.key, required this.scope});

  final CapturesScope scope;

  Widget _row(BuildContext context, Capture capture) {
    final entry = scope.book.entryOf(capture);
    final booked = capture.state == CaptureState.booked;
    final shop = shopOf(capture, known: entry?.merchant);
    final when = whenOf(capture, scope.book.today);
    final from = CaptureWords.line({
      for (final s in capture.sources) sourceLabel(s.from),
    });
    final amount = entry?.amount ?? capture.amount;
    final message = capture.text;
    return CaptureRow(
      key: ValueKey('capture:${capture.id}'),
      mark: booked
          ? (Glyph.check, AppColors.accent)
          : (Glyph.close, AppColors.muted),
      title: shop,
      line: TextSpan(
        text: message == null
            ? CaptureWords.line([when, from])
            : scope.message(message),
      ),
      message: message != null,
      spoken: CaptureWords.spokenLine([
        shop,
        if (amount > 0) scope.spoken(amount),
        when,
        booked ? StatusWords.booked : StatusWords.skipped,
        message == null ? from : scope.spokenMessage(message),
      ]),
      amount: amount > 0 ? scope.spent(amount) : null,
      onTap: entry == null ? null : () => scope.nav.showEntry(entry),
      end: scope.book.canPutBack(capture.id)
          ? Padding(
              padding: const EdgeInsets.only(left: Space.s3),
              child: TextButton(
                onPressed: () => scope.tell(
                  context,
                  CaptureWords.didPutBack,
                  // Exception to undo rule: told as one, just above.
                  () => scope.book.putBack(capture.id),
                ),
                style: wordButton(
                  PressColors.accent,
                  fill: PressColors.button,
                  minimumSize: const Size(0, Controls.chip),
                ),
                child: Text(
                  CaptureWords.putBack,
                  semanticsLabel: '${CaptureWords.putBack} $shop',
                ),
              ),
            )
          : null,
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: scope.changes,
    builder: (context, _) {
      final done = scope.book.done;
      return HeadedList.lazy(
        padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s8),
        header: CenterHeader(CaptureWords.done, onBack: scope.nav.back),
        runs: [
          if (done.isEmpty)
            LineRun.one(
              const EmptyState(
                glyph: Glyph.inbox,
                color: AppColors.accent,
                message: CaptureWords.noneDone,
              ),
            ),
          LineRun(done.length, (i) => _row(context, done[i])),
        ],
      );
    },
  );
}
