import 'dart:async';

import 'package:design/design_system.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:shell/book.dart' show BookTopic;

import '../calc/draw_period.dart';
import '../calc/period_check.dart';
import '../model/words.dart';
import 'claim_card.dart';
import 'invoice_rows.dart';
import 'lottery_scope.dart';
import 'more_row.dart';
import 'next_draw.dart';
import 'numbers_card.dart';
import 'numbers_editor.dart';
import 'result_card.dart';

/// 發票對獎: one period at a time, from the last one drawn: what its
/// invoices won and each that did, over it the draw to come, and under it
/// a row each for the rest, how to claim and the numbers drawn. The numbers are looked for as the page opens,
/// when those of the last draw are not here.
class LotteryPage extends StatefulWidget {
  const LotteryPage({super.key, required this.scope});

  final LotteryScope scope;

  @override
  State<LotteryPage> createState() => _LotteryPageState();
}

class _LotteryPageState extends State<LotteryPage> {
  LotteryScope get scope => widget.scope;

  late var _period = DrawPeriod.latestDrawn(scope.today);

  /// How many periods back can be looked at with no numbers kept: what
  /// the ministry lists.
  static const _listed = 6;

  @override
  void initState() {
    super.initState();
    if (scope.book.numbersOf(_period)?.typed ?? true) {
      // After this frame: its start is told to this page too.
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => unawaited(scope.book.fetch()),
      );
    }
  }

  /// The earliest period to go back to.
  DrawPeriod get _start {
    var start = DrawPeriod.latestDrawn(scope.today);
    for (var i = 1; i < _listed; i++) {
      start = start.previous;
    }
    final kept = scope.book.earliest;
    return kept != null && kept.compareTo(start) < 0 ? kept : start;
  }

  void _show(DrawPeriod period) => setState(() => _period = period);

  Future<void> _type() async {
    final typed = await typeNumbers(
      context,
      _period,
      scope.book.numbersOf(_period),
    );
    if (typed != null) scope.book.type(_period, typed);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      scope.page.book.watch(const {BookTopic.entries}),
      scope.changes,
    ]),
    builder: (context, _) {
      final check = scope.checkOf(_period);
      final coming = DrawPeriod.latestDrawn(scope.today).next;
      return HeadedList(
        padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s8),
        header: CenterHeader(LotteryWords.title, onBack: scope.nav.back),
        children: [
          StepSwitch(
            expand: true,
            label: LotteryWords.periodName(_period),
            spoken: LotteryWords.spokenPeriod(_period),
            previousLabel: LotteryWords.previous,
            nextLabel: LotteryWords.next,
            onPrevious: _period.compareTo(_start) > 0
                ? () => _show(_period.previous)
                : null,
            onNext: _period.compareTo(DrawPeriod.of(scope.today)) < 0
                ? () => _show(_period.next)
                : null,
          ),
          if (_period.isDrawnBy(scope.today)) ...[
            NextDraw(
              scope: scope,
              check: scope.checkOf(coming),
              onTap: () => _show(coming),
            ),
            const SizedBox(height: Space.s3),
          ],
          ResultCard(scope: scope, check: check, onType: _type),
          ..._invoices(check),
        ],
      );
    },
  );

  /// Those that won, then a row each for the rest of them, how to claim
  /// and the numbers.
  List<Widget> _invoices(PeriodCheck check) => [
    for (final win in check.wins)
      Padding(
        padding: const EdgeInsets.only(top: Space.s2),
        child: WinRow(scope: scope, win: win),
      ),
    const SizedBox(height: Space.s3),
    for (final row in [
      if (check.isChecked && check.lost.isNotEmpty)
        _list(
          check.wins.isEmpty
              ? LotteryWords.collectedHead(check.lost.length)
              : LotteryWords.others(check.lost.length),
          check.lost,
        ),
      if (!check.isChecked && check.invoices.isNotEmpty)
        _list(
          LotteryWords.collectedHead(check.invoices.length),
          check.invoices,
        ),
      if (check.wins.isNotEmpty &&
          check.period.claimDaysLeft(scope.today) != null)
        MoreRow(
          label: LotteryWords.howTo,
          builder: (_) => _scrolled([ClaimCard(check)]),
        ),
      if (check.numbers case final numbers?)
        MoreRow(
          label: LotteryWords.numbers,
          builder: (_) => _scrolled([
            NumbersCard(numbers),
            const SizedBox(height: Space.s3),
            const Text(
              LotteryWords.cloudApart,
              textAlign: TextAlign.center,
              style: mutedCaption,
            ),
          ]),
        ),
      // Numbers typed by hand can be typed again.
      if (check.numbers?.typed ?? false)
        Align(child: SmallLink(LotteryWords.typeIn, _type)),
    ])
      Padding(
        padding: const EdgeInsets.only(bottom: Space.s2),
        child: row,
      ),
  ];

  Widget _list(String label, List<LotteryInvoice> invoices) => MoreRow(
    label: label,
    builder: (_) => InvoicesList(scope: scope, invoices: invoices),
  );

  static Widget _scrolled(List<Widget> children) => SingleChildScrollView(
    padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );
}
