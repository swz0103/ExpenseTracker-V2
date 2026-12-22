import 'package:design/design_system.dart';
import 'package:design/display/date.dart';
import 'package:design/glyphs.dart';
import 'package:design/shape.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

import '../calc/period_check.dart';
import '../model/words.dart';
import 'lottery_scope.dart';

/// An invoice that won: its number with the digits that are the same in
/// red, its prize, and what it pays; a tap opens its entry.
class WinRow extends StatelessWidget {
  const WinRow({super.key, required this.scope, required this.win});

  final LotteryScope scope;
  final Win win;

  @override
  Widget build(BuildContext context) {
    final (:invoice, :prize) = win;
    final number = invoice.number;
    final same = number.length - prize.digits;
    return MergeSemantics(
      child: ColorCard(
        color: ToolColors.lottery,
        amount: 0.16,
        radius: Radii.large,
        padding: const EdgeInsets.symmetric(
          horizontal: Space.s4,
          vertical: Space.s3,
        ),
        onTap: () => scope.nav.showEntry(invoice.entry),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text.rich(
                      TextSpan(
                        text: number.substring(0, same),
                        children: [
                          TextSpan(
                            text: number.substring(same),
                            style: const TextStyle(color: AppColors.negative),
                          ),
                        ],
                      ),
                      maxLines: 1,
                      softWrap: false,
                      semanticsLabel: LotteryWords.spokenWin(number, prize),
                      style: const TextStyle(
                        fontSize: TextSize.title,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Text(
                    LotteryWords.line([
                      LotteryWords.prizeName(prize),
                      if (invoice.shop.isNotEmpty) invoice.shop,
                      formatMd(invoice.day),
                    ]),
                    style: mutedSmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: Space.s2),
            Text(
              scope.money(prize.pays),
              semanticsLabel: scope.spoken(prize.pays),
              style: const TextStyle(
                fontSize: TextSize.heading,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A row that opens the list of [invoices] on a sheet: those that did not
/// win, or all there are before the draw.
class InvoicesRow extends StatelessWidget {
  const InvoicesRow({
    super.key,
    required this.scope,
    required this.label,
    required this.invoices,
  });

  final LotteryScope scope;
  final String label;
  final List<LotteryInvoice> invoices;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      button: true,
      child: GroupBox(
        padding: const EdgeInsets.symmetric(horizontal: Space.s4),
        onTap: () => showSheet<void>(
          context,
          capHeight: true,
          (_) => _InvoicesSheet(scope: scope, label: label, invoices: invoices),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Space.target),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    fontSize: TextSize.body,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const GlyphIcon(Glyph.next, size: 16, color: AppColors.muted),
            ],
          ),
        ),
      ),
    ),
  );
}

/// The [invoices] one to a line, built as they come on screen; a tap
/// closes the sheet and opens the entry.
class _InvoicesSheet extends StatelessWidget {
  const _InvoicesSheet({
    required this.scope,
    required this.label,
    required this.invoices,
  });

  final LotteryScope scope;
  final String label;
  final List<LotteryInvoice> invoices;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s2),
        child: Semantics(
          header: true,
          child: Text(
            label,
            style: const TextStyle(
              fontSize: TextSize.heading,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
      Flexible(
        child: ListView.builder(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s4),
          itemCount: invoices.length,
          itemBuilder: (context, i) => _line(context, invoices[i]),
        ),
      ),
    ],
  );

  Widget _line(BuildContext context, LotteryInvoice invoice) => MergeSemantics(
    child: Semantics(
      button: true,
      child: InkWell(
        onTap: () {
          Navigator.of(context).pop();
          scope.nav.showEntry(invoice.entry);
        },
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Controls.tall),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    OneLine(
                      invoice.number,
                      style: const TextStyle(
                        fontSize: TextSize.body,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    OneLine(
                      LotteryWords.line([
                        formatMd(invoice.day),
                        if (invoice.shop.isNotEmpty) invoice.shop,
                      ]),
                      style: mutedSmall,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: Space.s2),
              Text(
                scope.money(invoice.spent),
                semanticsLabel: scope.spoken(invoice.spent),
                style: const TextStyle(
                  fontSize: TextSize.body,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
