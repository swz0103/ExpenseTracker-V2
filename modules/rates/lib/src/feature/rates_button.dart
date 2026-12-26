import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:flutter/widgets.dart';
import 'package:shell/book.dart';

import '../model/rates_book.dart';
import '../model/words.dart';
import 'rates_scope.dart';

/// 匯率 on 更多: what the currency last looked at is worth.
class RatesButton extends StatelessWidget {
  const RatesButton(this.more, this.book, this.changes, {super.key});

  final MoreContext more;
  final RatesBook book;

  /// Tells when the rates, or the currency looked at, change.
  final Listenable changes;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: changes,
    builder: (context, _) {
      final code = book.asked.code;
      final worth = book.days.worthOf(code);
      return ToolButton(
        glyph: Glyph.worldDollar,
        color: ToolColors.rates,
        label: RateWords.title,
        detail: worth == null
            ? RateWords.invites
            : RateWords.brief(code, worth),
        onTap: () => more.open(RatesPages.rates),
      );
    },
  );
}
