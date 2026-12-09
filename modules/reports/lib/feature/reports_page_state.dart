import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'package:flutter/rendering.dart' show RenderRepaintBoundary;

import 'period_charts.dart';

import 'package:design/display/amount.dart';
import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:design/design_system.dart';

import 'report_book.dart';
import 'compare_section.dart';

import '../calc/report.dart';
import '../calc/report_period.dart';

import 'report_blocks.dart';
import 'report_habits.dart';

import 'package:design/display/date.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/words/words.dart';

import '../model/words.dart';
import 'reports.dart';

class ReportsPageState extends State<ReportsPage> {
  late var _period = ReportPeriod.of(ReportSpan.year, widget.book.view.today);
  int? _stretch;

  /// The tab shown: 收支, 分類, 比較 or 習慣.
  var _tab = 0;

  static const _tabs = [
    (Glyph.reports, ReportWords.flowTab, Palette.blue),
    (Glyph.grid, Words.category, Palette.rose),
    (Glyph.swap, ReportWords.compareTab, Palette.indigo),
    (Glyph.calendar, ReportWords.habitsTab, Palette.orange),
  ];

  /// The sums for a period, kept until the book's data changes (its
  /// `ReportReads.revision` moves on) or the day turns: picking a stretch or a
  /// category, or hiding the amounts, does not add everything up anew.
  Report? _report;
  (ReportBook, ReportPeriod, int, DateTime)? _reportFor;

  DateTime get _today => widget.book.view.today;

  /// The part of the page 存成圖片 saves.
  final _picture = GlobalKey();

  /// Saves the period's sums and chart as a PNG, at three times the
  /// screen's size so it stays sharp when shared.
  Future<void> _savePicture(
    Future<bool> Function(String name, List<int> bytes) save,
    ReportPeriod period,
  ) async {
    final boundary =
        _picture.currentContext?.findRenderObject() as RenderRepaintBoundary?;
    if (boundary == null) return;
    try {
      final image = await boundary.toImage(pixelRatio: 3);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      image.dispose();
      if (data == null) return;
      final saved = await save(
        ReportWords.pictureName(period.title.replaceAll(RegExp(r'[ /]'), '')),
        data.buffer.asUint8List(),
      );
      if (saved && mounted) showNote(context, ReportWords.pictureSaved);
    } on Object catch (error, stack) {
      // Kept in the app's error log through looks.record, and said.
      widget.book.looks.record(ReportWords.savePicture, error, stack);
      if (mounted) {
        showNote(
          context,
          widget.book.looks.problemNote(ReportWords.pictureNotSaved, error),
        );
      }
    }
  }

  Report get _current {
    final book = widget.book;
    final key = (book, _period, book.reads.revision, book.view.today);
    final kept = _report;
    if (kept != null && _reportFor == key) return kept;
    _reportFor = key;
    return _report = reportOf(book.reads, _period, book.view.today);
  }

  /// Moves to [period]; the stretch and category picked in the last one
  /// mean nothing in it.
  void _show(ReportPeriod period) {
    setState(() {
      _stretch = null;
      _period = period;
    });
  }

  void _choose(int index) =>
      _show(ReportPeriod.of(ReportSpan.values[index], _today));

  void _step(int by) => _show(_period.step(by));

  Future<void> _pickRange() async {
    final first = widget.book.reads.firstDay;
    final from = _period.from;
    final to = _period.to;
    final start = from.isBefore(first) ? first : from;
    final end = to.isAfter(_today) ? _today : to;
    final picked = await pickDateRange(
      context,
      first: first.isAfter(_today) ? _today : first,
      last: _today,
      initial: start.isAfter(end)
          ? null
          : DateTimeRange(start: start, end: end),
      title: ReportWords.periodPicker,
    );
    if (picked == null || !mounted) return;
    _show(ReportPeriod.range(picked.start, picked.end));
  }

  @override
  Widget build(BuildContext context) {
    final book = widget.book;
    return ListenableBuilder(
      // Sums of the entries, by account and category, with holdings valued at
      // market prices.
      listenable: book.watch(),
      builder: (context, _) {
        final report = _current;
        final period = _period;
        final today = report.today;
        final from = period.from;
        final to = period.to;
        return HeadedList(
          padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s4),
          header: _header(period),
          children: [
            Segments(
              labels: ReportWords.spans,
              selected: period.span.index,
              onChanged: (i) {
                if (i == ReportSpan.custom.index) {
                  _pickRange();
                } else {
                  _choose(i);
                }
              },
            ),
            StepSwitch(
              label: period.title,
              previousLabel: ReportWords.previous,
              nextLabel: ReportWords.next,
              style: const TextStyle(
                fontSize: TextSize.title,
                fontWeight: FontWeight.w700,
              ),
              onPrevious: from.isAfter(book.reads.firstDay)
                  ? () => _step(-1)
                  : null,
              onNext: period.next.isAfter(today) ? null : () => _step(1),
              onLabelTap: _pickRange,
              labelHint: ReportWords.choosePeriod,
            ),
            // What 存成圖片 saves: the period's sums, on the page's own
            // background.
            RepaintBoundary(
              key: _picture,
              child: ColoredBox(
                color: AppColors.paper,
                child: ReportHero(
                  book: book,
                  income: report.income,
                  expense: report.expense,
                  dividends: report.dividends,
                  lastExpense: report.lastExpense,
                  until: to.isAfter(today) ? today : null,
                ),
              ),
            ),
            const SizedBox(height: Space.s3),
            BigSegments(
              items: _tabs,
              selected: _tab,
              onChanged: (i) => setState(() => _tab = i),
            ),
            const SizedBox(height: Space.s3),
            _tabBody(report, period),
          ],
        );
      },
    );
  }

  /// 財務報表's header, with 存成圖片 where the phone can save files.
  Widget _header(ReportPeriod period) => CenterHeader(
    ReportWords.title,
    onBack: widget.nav.back,
    actions: [
      ?switch (widget.nav.saveFile) {
        final save? => IconButton(
          tooltip: ReportWords.savePicture,
          onPressed: () => _savePicture(save, period),
          icon: const GlyphIcon(Glyph.download, size: 20),
        ),
        null => null,
      },
    ],
  );

  /// The tab chosen under the hero: 收支, 分類, 比較 or 習慣.
  Widget _tabBody(Report report, ReportPeriod period) {
    final book = widget.book;
    final buckets = _bars(report);
    final byMonth = period.span != ReportSpan.month;
    final biggest = report.names.isEmpty ? null : report.names.first;
    final selected = _stretch;
    final readout = selected == null || selected >= buckets.length
        ? null
        : buckets[selected];
    return switch (_tab) {
      0 => Sections([
        ?reportPlannedRow(book, report),
        for (final w in _flow(
          report,
          buckets,
          report.peak,
          byMonth,
          readout,
          selected,
        ))
          if (w is! SizedBox) w,
      ]),
      1 => Sections([
        if (biggest != null)
          TitleRow(
            ReportWords.biggest(
              biggest,
              wholePercent(report.spending[biggest]!, report.spentOnBlocks),
            ),
            trailing: const Text(ReportWords.tapCategory, style: mutedSmall),
          ),
        section(null, _mix(report)),
        if (biggest == null && report.refunded.isEmpty)
          const EmptyState(
            glyph: Glyph.grid,
            color: AppColors.faint,
            message: ReportWords.nothingInPeriod,
          ),
      ], gap: 0),
      2 => CompareSection(book: book, period: period),
      _ => Sections([
        if (period.span == ReportSpan.year) section(null, _summary(report)),
        section(null, highlightsSection(widget.book, report)),
        section(null, weekdaysSection(report)),
        section(null, merchantsSection(widget.book, report)),
        section(null, tagsSection(widget.book, report)),
        if (report.count == 0)
          const EmptyState(
            glyph: Glyph.calendar,
            color: AppColors.faint,
            message: ReportWords.nothingInPeriod,
          ),
      ]),
    };
  }

  /// 收支: the average a week or month against last year, the dearest
  /// stretch, and the chart of spending, income and net worth with what
  /// the period's net worth did.
  List<Widget> _flow(
    Report report,
    List<PeriodBucket> buckets,
    int? peak,
    bool byMonth,
    PeriodBucket? readout,
    int? selected,
  ) {
    final book = widget.book;
    return [
      CardGrid(gap: 10, [
        ReportBlock(
          glyph: Glyph.calendar,
          color: _tabs[0].$3,
          label: byMonth
              ? ReportWords.monthlyAverage
              : ReportWords.weeklyAverage,
          value: book.money(report.perStretch),
          sub: _versus(report.expense, report.lastExpense),
        ),
        ReportBlock(
          glyph: Glyph.payout,
          color: _tabs[3].$3,
          label: ReportWords.highest,
          value: peak == null ? '—' : _stretchName(buckets[peak]),
          sub: peak == null ? '' : book.money(buckets[peak].expense),
        ),
      ]),
      const SizedBox(height: Space.s3),
      _flowChart(report, buckets, readout, selected),
    ];
  }

  /// 收支與淨資產: spending, income and net worth stretch by stretch, the
  /// figures of the stretch picked, and what the period's net worth did.
  Widget _flowChart(
    Report report,
    List<PeriodBucket> buckets,
    PeriodBucket? readout,
    int? selected,
  ) {
    final book = widget.book;
    return Container(
      padding: const EdgeInsets.fromLTRB(
        Space.s4,
        Space.s4,
        Space.s4,
        Space.s3,
      ),
      decoration: BoxDecoration(
        color: AppColors.group,
        borderRadius: BorderRadius.circular(Radii.largeIncreased),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _flowKeys,
          const SizedBox(height: Space.s2),
          PeriodBars(
            buckets: buckets,
            worth: report.worth,
            selected: selected,
            onSelect: (i) => setState(() => _stretch = i),
          ),
          const SizedBox(height: Space.s2),
          ReportReadout(
            book: book,
            label: readout == null
                ? ReportWords.wholePeriod
                : _stretchName(readout),
            income: readout?.income ?? report.income,
            expense: readout?.expense ?? report.expense,
            worth: readout == null || selected == null
                ? report.worthNow
                : report.worth.elementAtOrNull(selected),
          ),
          const SizedBox(height: Space.s2),
          ..._worthChange(report),
        ],
      ),
    );
  }

  /// The title of 收支與淨資產 and the keys of its chart.
  static const _flowKeys = Row(
    children: [
      Expanded(
        child: OneLine(
          ReportWords.flowAndWorth,
          style: TextStyle(
            fontSize: TextSize.title,
            fontWeight: FontWeight.w800,
          ),
        ),
      ),
      LegendKey(AppColors.negative, Words.expense),
      SizedBox(width: Space.s2),
      LegendKey(AppColors.positive, Words.income),
      SizedBox(width: Space.s2),
      LegendKey(AppColors.investment, Words.netWorth, line: true),
    ],
  );

  /// The period's net worth at its start and end and the change, and
  /// what past stock values are priced at (D58).
  List<Widget> _worthChange(Report report) {
    final book = widget.book;
    final change = report.worthNow - report.worthBefore;
    return [
      Row(
        children: [
          Expanded(
            child: KeepFigures(
              child: Text(
                ReportWords.worthFromTo(
                  book.money(report.worthBefore),
                  book.money(report.worthNow),
                ),
                style: mutedSmall,
              ),
            ),
          ),
          Text(
            book.orDots(signed(change)),
            semanticsLabel: book.spoken(change),
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: AppColors.ofChange(change),
            ),
          ),
        ],
      ),
      if (book.reads.hasHoldings)
        const Padding(
          padding: EdgeInsets.only(top: Space.s1),
          child: Text(ReportWords.pastPrices, style: mutedSmall),
        ),
    ];
  }

  /// The report's stretches as the chart takes them.
  static List<PeriodBucket> _bars(Report report) => [
    for (final b in report.buckets)
      PeriodBucket(b.label, b.income, b.expense, ahead: b.ahead),
  ];

  String _stretchName(PeriodBucket b) =>
      _period.span == ReportSpan.year ? ReportWords.monthOf(b.label) : b.label;

  /// 「較去年同期 +12.0%」, or nothing to compare with.
  String _versus(int now, int then) {
    if (then == 0) return ReportWords.nothingLastYear;
    return ReportWords.onLastYear(percentOf(now - then, then));
  }

  /// 年度總結: the year in a few lines.
  List<Widget> _summary(Report report) {
    final book = widget.book;
    final income = report.income;
    final kept = income - report.expense;
    final biggest = report.biggestSpend;
    final busiest = report.peak == null ? null : report.buckets[report.peak!];
    final merchant = report.merchants.isEmpty ? null : report.merchants.first;
    final lines = <(String, String)>[
      (
        ReportWords.kept,
        income <= 0
            ? book.moneySigned(kept)
            : ReportWords.keptOfIncome(
                book.moneySigned(kept),
                wholePercent(kept, income),
              ),
      ),
      (
        ReportWords.recorded,
        ReportWords.daysAndEntries(
          countOf(report.days, CountUnit.days),
          countOf(report.count, CountUnit.entries),
        ),
      ),
      if (busiest != null)
        (
          ReportWords.busiestMonth,
          ReportWords.monthSpent(busiest.label, book.money(busiest.expense)),
        ),
      if (biggest != null)
        (
          ReportWords.biggestSpend,
          '${formatMd(biggest.date)} ${biggest.title} '
              '${book.money(biggest.spending)}',
        ),
      if (merchant != null)
        (
          ReportWords.mostVisited,
          ReportWords.merchantVisits(
            merchant.$1,
            countOf(merchant.$2, CountUnit.times),
          ),
        ),
    ];
    return [
      const TitleRow(ReportWords.yearSummary),
      GroupBox(
        padding: const EdgeInsets.symmetric(
          horizontal: Space.s4,
          vertical: Space.s1,
        ),
        child: Column(
          children: [
            for (final (i, (label, value)) in lines.indexed)
              Container(
                padding: const EdgeInsets.symmetric(vertical: Space.s2),
                decoration: i == 0 ? null : ruleAbove,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 96,
                      child: OneLine(label, style: mutedSmall),
                    ),
                    Expanded(
                      child: OneLine(
                        value,
                        alignment: AlignmentDirectional.centerEnd,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    ];
  }

  /// 分類: every category ranked by what was spent, against the same time
  /// a year before; each opens its entries.
  List<Widget> _mix(Report report) {
    final book = widget.book;
    return [
      if (report.names.isNotEmpty) ...[
        LayoutBuilder(
          builder: (context, box) => reportTreemap(
            context,
            box,
            book,
            report,
            onCategory: _showCategory,
          ),
        ),
        const Padding(
          padding: EdgeInsets.only(top: Space.s2, left: Space.s1),
          child: Text(ReportWords.arrowsMean, style: mutedSmall),
        ),
      ],
      // Refunds of earlier purchases that took a category below nothing:
      // no block, so the blocks add up to what they say (review 48 #1).
      for (final name in report.refunded)
        Padding(
          padding: const EdgeInsets.only(top: Space.s2, left: Space.s1),
          child: InkWell(
            key: Keys.reportRefunded(name),
            onTap: () => _showCategory(name),
            child: Text(
              ReportWords.refunded(
                name,
                book.orDots(signed(report.spending[name]!)),
              ),
              style: mutedSmall,
            ),
          ),
        ),
    ];
  }

  /// The period's entries spent under [name], in a sheet; each opens.
  Future<void> _showCategory(String name) {
    final book = widget.book;
    final (entries, total) = reportSpentUnder(book, name, _period);
    return showSheet<void>(
      context,
      (context) => ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * 0.75,
        ),
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(Space.s4, 0, Space.s4, Space.s4),
          children: [
            Text(
              name,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: TextSize.heading,
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              '${_period.title} · ${countOf(entries.length, CountUnit.entries)} · ${book.money(total)}',
              textAlign: TextAlign.center,
              style: mutedSmall,
            ),
            const SizedBox(height: Space.s3),
            GroupBox(
              // None: a row's 編輯 and 刪除 reach the card's edges.
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (final e in entries)
                    book.looks.entryRow(
                      book.view,
                      e,
                      onOpen: (entry) {
                        Navigator.of(context).pop();
                        widget.nav.showEntry(entry);
                      },
                      divider: !identical(e, entries.last),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
