import 'package:design/design_system.dart';
import 'package:design/display/amount.dart' show AmountSense;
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
import 'trade_group_card.dart';

/// 處理過的: what was booked or left out, the latest spent first, each with
/// where it was heard of. A tap opens the record it was booked as; one
/// with none can be put back to wait.
class CapturesDonePage extends StatelessWidget {
  const CapturesDonePage({super.key, required this.scope});

  final CapturesScope scope;

  Widget _row(BuildContext context, Capture capture) => switch (capture.trade) {
    final trade? => _tradeRow(context, capture, trade),
    null => _purchaseRow(context, capture),
  };

  Widget _purchaseRow(BuildContext context, Capture capture) {
    final entry = scope.book.entryOf(capture);
    final shop = shopOf(capture, known: entry?.merchant);
    final when = whenOf(capture, scope.book.today);
    final from = _fromOf(capture);
    final amount = entry?.amount ?? capture.amount;
    final message = capture.text;
    return CaptureRow(
      key: ValueKey('capture:${capture.id}'),
      mark: _markOf(capture),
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
        _stateOf(capture),
        message == null ? from : scope.spokenMessage(message),
      ]),
      amount: amount > 0 ? scope.spent(amount) : null,
      onTap: entry == null ? null : () => scope.nav.showEntry(entry),
      end: _putBack(context, capture, shop),
    );
  }

  /// A trade in shares, told by its figures as its statement has them.
  Widget _tradeRow(BuildContext context, Capture capture, CaptureTrade trade) {
    final entry = scope.book.entryOf(capture);
    final stock = entry?.holding;
    final title = tradeTitle(trade, code: stock);
    final [first, ...rest] = tradeLines(scope, capture, trade, stock);
    return CaptureRow(
      key: ValueKey('capture:${capture.id}'),
      mark: _markOf(capture),
      title: title,
      line: TextSpan(text: first),
      more: [for (final line in rest) TextSpan(text: line)],
      below: [TextSpan(text: _fromOf(capture))],
      spoken: CaptureWords.spokenLine([
        title,
        scope.shown.spoken(trade.paid, sense: AmountSense.plain),
        ...spokenTrade(scope, capture, trade, stock),
        _stateOf(capture),
        _fromOf(capture),
      ]),
      // Exception to amounts with their currency: read in NT$ only.
      amount: scope.money(trade.paid),
      tone: AppColors.ink,
      onTap: entry == null ? null : () => scope.nav.showEntry(entry),
      end: _putBack(context, capture, title),
    );
  }

  static String _fromOf(Capture capture) =>
      CaptureWords.line({for (final s in capture.sources) sourceLabel(s.from)});

  static String _stateOf(Capture capture) =>
      capture.state == CaptureState.booked
      ? StatusWords.booked
      : StatusWords.skipped;

  static (Glyph, Color) _markOf(Capture capture) =>
      capture.state == CaptureState.booked
      ? (Glyph.check, AppColors.accent)
      : (Glyph.close, AppColors.muted);

  /// What has [capture], called [title], wait again; null where it cannot.
  Widget? _putBack(BuildContext context, Capture capture, String title) =>
      !scope.book.canPutBack(capture.id)
      ? null
      : Padding(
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
              semanticsLabel: '${CaptureWords.putBack} $title',
            ),
          ),
        );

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
