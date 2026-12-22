import 'package:design/design_system.dart';
import 'package:design/display/amount.dart' show AmountSense;
import 'package:design/display/shown.dart';
import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:flutter/widgets.dart';
import 'package:shell/book.dart';

import '../calc/draw_period.dart';
import '../calc/period_check.dart';
import '../model/lottery_book.dart';
import '../model/words.dart';
import 'lottery_scope.dart';

/// 發票對獎 on 更多: what the last draw brought while it can be claimed,
/// otherwise when the next one is.
class LotteryButton extends StatelessWidget {
  const LotteryButton(this.more, this.book, this.changes, {super.key});

  final MoreContext more;
  final LotteryBook book;

  /// Tells when the numbers change.
  final Listenable changes;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: changes,
    builder: (context, _) {
      final today = more.book.today;
      final last = DrawPeriod.latestDrawn(today);
      final numbers = book.numbersOf(last);
      final won = numbers == null
          ? 0
          : PeriodCheck(last, book.invoicesIn(last), numbers).won;
      final shown = Shown(more.book.amountsHidden);
      return ToolButton(
        glyph: Glyph.ticket,
        color: ToolColors.lottery,
        label: LotteryWords.title,
        detail: won > 0
            ? LotteryWords.wonSum(shown.money(won))
            : LotteryWords.drawsOn(last.next.drawnOn),
        spokenDetail: won > 0
            ? LotteryWords.wonSum(shown.spoken(won, sense: AmountSense.plain))
            : null,
        onTap: () => more.open(LotteryPages.lottery),
      );
    },
  );
}
