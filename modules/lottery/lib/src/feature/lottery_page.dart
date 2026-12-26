import 'dart:async';

import 'package:core/foundation_values.dart' show YearMonth;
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

  /// The latest period drawn, which the page opens on.
  DrawPeriod get _drawn => DrawPeriod.latestDrawn(scope.today);

  /// Whether [period] is from [_start] to the one today is in.
  bool _covers(DrawPeriod period) =>
      period.compareTo(_start) >= 0 &&
      period.compareTo(DrawPeriod.of(scope.today)) <= 0;

  /// What going to the period before or after does; null at either end.
  VoidCallback? _step(int by) {
    final next = by < 0 ? _period.previous : _period.next;
    return _covers(next) ? () => _show(next) : null;
  }

  Future<void> _pick() async {
    final picked = await pickPart(
      context,
      chosen: _period,
      year: _period.first.year,
      firstYear: _start.first.year,
      lastYear: scope.today.year,
      columns: 3,
      parts: (year) => [
        for (var m = 1; m <= DateTime.monthsPerYear; m += 2)
          if (DrawPeriod(YearMonth(year, m)) case final period)
            (LotteryWords.monthsOf(period), period, _covers(period)),
      ],
    );
    if (picked != null && mounted) _show(picked);
  }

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
      return SidewaysSteps(
        onPrevious: _step(-1),
        onNext: _step(1),
        child: HeadedList(
          padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s8),
          header: CenterHeader(LotteryWords.title, onBack: scope.nav.back),
          children: [
            PeriodSwitch(
              label: LotteryWords.monthsOf(_period),
              beside: '${_period.first.year}',
              spoken: LotteryWords.spokenPeriod(_period),
              previousLabel: LotteryWords.previous,
              nextLabel: LotteryWords.next,
              onPrevious: _step(-1),
              onNext: _step(1),
              onPick: _pick,
              pickHint: LotteryWords.pickPeriod,
              back: _period == _drawn
                  ? null
                  : (LotteryWords.backToDrawn, () => _show(_drawn)),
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
        ),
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
            const Sentence(LotteryWords.cloudApart, style: mutedCaption),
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
