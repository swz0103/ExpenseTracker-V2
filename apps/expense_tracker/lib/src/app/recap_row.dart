import 'package:core/foundation_values.dart' show YearMonth;
import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart' show ToolColors;
import 'package:flutter/material.dart';
import 'package:ledger_recap/ledger_recap.dart';

import '../core/ledger/ledger.dart';
import '../core/navigation/nav.dart';
import '../features/overview/model/overview_settings.dart';
import 'ledger_recap.dart';

/// 首頁's way to 月結回顧, under the month (M3): on the first three days of a
/// month, the month just over, when it has anything to look back on. A tap
/// opens it; the cross puts it away until the next month's.
class RecapRow extends StatelessWidget {
  const RecapRow({
    super.key,
    required this.ledger,
    required this.overview,
    required this.onOpen,
  });

  final Ledger ledger;

  /// Where the month put away is kept.
  final OverviewSettings overview;
  final ValueChanged<YearMonth> onOpen;

  /// How many days of a month it stands there.
  static const days = 3;

  /// The row over [ledger], opening the page through [nav]; null where the
  /// app keeps no choices (the preview), as it could not be put away.
  static Widget? of(OverviewSettings? overview, Ledger ledger, Nav nav) =>
      overview == null
      ? null
      : RecapRow(
          ledger: ledger,
          overview: overview,
          onOpen: (month) => nav.open(AppRoutes.recap(month)),
        );

  /// The month to look back on as of today; null when there is none.
  YearMonth? get _month {
    final today = ledger.today;
    if (today.day > days) return null;
    final month = YearMonth.of(today).previous;
    return overview.recapClosed != '$month' &&
            hasRecap(LedgerRecap(ledger), month, today)
        ? month
        : null;
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      overview.watch(const {OverviewTopic.recap}),
      // The day too, told with every change of the book.
      ledger.watch(const {Topic.entries}),
    ]),
    builder: (context, _) {
      final month = _month;
      if (month == null) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(bottom: Space.s3),
        child: QuoteBoard([
          QuoteRow(
            key: const ValueKey('recap'),
            lead: const SquareIcon(
              Glyph.jar,
              ToolColors.recap,
              size: IconTile.row,
            ),
            title: RecapWords.title(month.month),
            detail: RecapWords.entry,
            onTap: () => onOpen(month),
            trailing: IconButton(
              tooltip: RecapWords.close,
              icon: const GlyphIcon(Glyph.close, size: 18),
              onPressed: () => overview.update(recapClosed: '$month'),
            ),
          ),
        ]),
      );
    },
  );
}
