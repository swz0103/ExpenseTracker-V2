import 'package:design/design_system.dart';
import 'package:design/display/date.dart';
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

/// The [invoices] one to a line on a sheet, those that did not win or all
/// there are before the draw, built as they come on screen; a tap closes
/// the sheet and opens the entry.
class InvoicesList extends StatelessWidget {
  const InvoicesList({super.key, required this.scope, required this.invoices});

  final LotteryScope scope;
  final List<LotteryInvoice> invoices;

  @override
  Widget build(BuildContext context) => ListView.builder(
    shrinkWrap: true,
    padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s4),
    itemCount: invoices.length,
    itemBuilder: (context, i) => _line(context, invoices[i]),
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
