import 'package:flutter/material.dart';

import 'package:design/picture.dart';

import 'period_charts.dart';

import 'package:core/time/utc_days.dart';
import 'package:design/display/amount.dart';
import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:design/design_system.dart';

import 'category_bubbles.dart';
import 'category_trends.dart';
import 'report_book.dart';
import 'compare_section.dart';

import '../calc/report.dart';
import '../calc/report_period.dart';

import 'report_blocks.dart';
import 'report_habits.dart';

import 'package:design/spacing.dart';
import 'package:design/words/words.dart';

import '../model/words.dart';
import 'reports.dart';

class ReportsPageState extends State<ReportsPage> {
  late var _period = ReportPeriod.of(ReportSpan.year, widget.book.view.today);

  /// The stretch picked on the chart: heard by the chart and its reading
  /// alone, so a pick builds nothing else of the page (review 155 R155-4).
  final _stretch = ValueNotifier<int?>(null);

  @override
  void dispose() {
    _stretch.dispose();
    super.dispose();
  }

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

  /// Saves the period's sums and chart as a picture.
  Future<void> _savePicture(
    Future<bool> Function(String name, List<int> bytes) save,
    ReportPeriod period,
  ) async {
    try {
      final picture = await pictureOf(_picture, title: period.title);
      if (picture == null) return;
      final saved = await save(
        ReportWords.pictureName(period.title.replaceAll(RegExp(r'[ /]'), '')),
        picture,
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
      _stretch.value = null;
      _period = period;
    });
  }

  void _choose(int index) =>
      _show(ReportPeriod.of(ReportSpan.values[index], _today));

  /// What going to the period before or after does: none before the
  /// book's first day, none that has not started.
  VoidCallback? _step(int by) {
    final there = by < 0
        ? _period.from.isAfter(widget.book.reads.firstDay)
        : !_period.next.isAfter(_today);
    return there ? () => _show(_period.step(by)) : null;
  }

  /// Back to the month, quarter or year today is in, from another one.
  (String, VoidCallback)? get _back {
    final now = ReportPeriod.of(_period.span, _today);
    final words = ReportWords.backTo(_period.span);
    return words == null || _period.start == now.start
        ? null
        : (words, () => _show(now));
  }

  /// Picks another period of the same length, or both ends of 自訂.
  Future<void> _pickPeriod() async {
    final from = _period.start;
    final (firstYear, lastYear) = (
      widget.book.reads.firstDay.year,
      _today.year,
    );
    final DateTime? start;
    switch (_period.span) {
      case ReportSpan.custom:
        return _pickRange();
      case ReportSpan.month:
        final picked = await pickMonth(
          context,
          chosen: (from.year, from.month),
          now: (_today.year, _today.month),
          latest: (_today.year, _today.month),
          firstYear: firstYear,
        );
        start = picked == null ? null : DateTime.utc(picked.$1, picked.$2);
      case ReportSpan.quarter:
        start = await pickPart(
          context,
          chosen: from,
          year: from.year,
          firstYear: firstYear,
          lastYear: lastYear,
          columns: 4,
          parts: (year) => [
            for (var q = 1; q <= 4; q++)
              if (monthStart(DateTime.utc(year), q * 3 - 3) case final first)
                (ReportWords.quarterName(q), first, !first.isAfter(_today)),
          ],
        );
      case ReportSpan.year:
        final year = await pickYear(
          context,
          chosen: from.year,
          first: firstYear,
          last: lastYear,
        );
        start = year == null ? null : DateTime.utc(year);
    }
    if (start == null || !mounted) return;
    _show(ReportPeriod.of(_period.span, start));
  }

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
        final to = period.to;
        return SidewaysSteps(
          onPrevious: _step(-1),
          onNext: _step(1),
          child: HeadedList(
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
              PeriodSwitch(
                label: period.name,
                beside: period.beside,
                spoken: period.title,
                previousLabel: ReportWords.previous,
                nextLabel: ReportWords.next,
                onPrevious: _step(-1),
                onNext: _step(1),
                onPick: _pickPeriod,
                pickHint: ReportWords.choosePeriod,
                back: _back,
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
          ),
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
    return switch (_tab) {
      0 => Sections([
        ?reportPlannedRow(book, report),
        for (final w in _flow(report, buckets, report.peak, byMonth))
          if (w is! SizedBox) w,
        // Not only a page of zeros (UX-04).
        if (report.count == 0) _nothing,
      ]),
      1 => Sections([
        section(null, _mix(report, byMonth)),
        if (report.names.isEmpty && report.refunded.isEmpty)
          const EmptyState(
            glyph: Glyph.grid,
            color: AppColors.faint,
            message: ReportWords.nothingInPeriod,
          ),
      ], gap: 0),
      2 => CompareSection(book: book, period: period),
      _ => Sections([
        if (period.span == ReportSpan.year)
          section(null, yearSummarySection(widget.book, report)),
        section(null, highlightsSection(widget.book, report)),
        section(null, weekdaysSection(report)),
        section(null, merchantsSection(widget.book, report)),
        section(null, tagsSection(widget.book, report)),
        if (report.count == 0) _nothing,
      ]),
    };
  }

  /// What 收支 and 習慣 say of a period with no records.
  static const _nothing = EmptyState(
    glyph: Glyph.calendar,
    color: AppColors.faint,
    message: ReportWords.nothingInPeriod,
  );

  /// 收支: the average a week or month against last year, the dearest
  /// stretch, and the chart of spending, income and net worth with what
  /// the period's net worth did.
  List<Widget> _flow(
    Report report,
    List<PeriodBucket> buckets,
    int? peak,
    bool byMonth,
  ) {
    final book = widget.book;
    final average = book.money(report.perStretch);
    final highest = peak == null ? '—' : _stretchName(buckets[peak]);
    return [
      CardGrid(gap: 10, fit: ReportBlock.fitOf([average, highest]), [
        ReportBlock(
          glyph: Glyph.calendar,
          color: _tabs[0].$3,
          label: !byMonth
              ? ReportWords.weeklyAverage
              : ReportWords.monthlyAverage,
          value: average,
          sub: _versus(report.expense, report.lastExpense),
        ),
        ReportBlock(
          glyph: Glyph.payout,
          color: _tabs[3].$3,
          label: ReportWords.highest,
          value: highest,
          sub: peak == null ? '' : book.money(buckets[peak].expense),
        ),
      ]),
      const SizedBox(height: Space.s3),
      _flowChart(report, buckets),
    ];
  }

  /// 收支與淨資產: spending, income and net worth stretch by stretch, the
  /// figures of the stretch picked, and what the period's net worth did.
  Widget _flowChart(Report report, List<PeriodBucket> buckets) {
    final book = widget.book;
    // On the page's own ground: no block behind the chart.
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _flowKeys,
        const SizedBox(height: Space.s2),
        ValueListenableBuilder(
          valueListenable: _stretch,
          builder: (context, selected, _) {
            final readout = selected == null || selected >= buckets.length
                ? null
                : buckets[selected];
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                PeriodBars(
                  buckets: buckets,
                  worth: report.worth,
                  selected: selected,
                  onSelect: (i) => _stretch.value = i,
                  spoken: (b) => ReportWords.stretchSpoken(
                    _stretchName(b),
                    book.money(b.income),
                    book.money(b.expense),
                  ),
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
              ],
            );
          },
        ),
        const SizedBox(height: Space.s2),
        ..._worthChange(report),
      ],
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
    final fromTo = KeepFigures(
      child: Text(
        ReportWords.worthFromTo(
          book.money(report.worthBefore),
          book.money(report.worthNow),
        ),
        style: mutedSmall,
      ),
    );
    final changed = Text(
      book.orDots(signed(change)),
      semanticsLabel: book.spoken(change),
      style: TextStyle(
        fontWeight: FontWeight.w800,
        color: AppColors.ofChange(change),
      ),
    );
    return [
      // With large text the change goes under the sentence, so the
      // sentence's figures have the card's width and are not shrunk
      // below six tenths beside it (review 132).
      if (largeText(context))
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            fromTo,
            Align(alignment: Alignment.centerRight, child: changed),
          ],
        )
      else
        Row(
          children: [
            Expanded(child: fromTo),
            changed,
          ],
        ),
      if (book.reads.hasHoldings)
        const Padding(
          padding: EdgeInsets.only(top: Space.s1),
          child: Text(ReportWords.pastPrices, style: mutedSmall),
        ),
    ];
  }

  /// The report's stretches as the chart takes them, kept with the
  /// report, so its painter tells the same bars from others.
  List<PeriodBucket> _bars(Report report) {
    if (identical(report, _barsOf)) return _buckets;
    _barsOf = report;
    return _buckets = [
      for (final b in report.buckets)
        PeriodBucket(b.label, b.income, b.expense, ahead: b.ahead),
    ];
  }

  Report? _barsOf;
  var _buckets = const <PeriodBucket>[];

  String _stretchName(PeriodBucket b) =>
      _period.span == ReportSpan.year ? ReportWords.monthOf(b.label) : b.label;

  /// 「較去年同期 +12.0%」, or nothing to compare with.
  String _versus(int now, int then) {
    if (then == 0) return ReportWords.nothingLastYear;
    return ReportWords.onLastYear(percentOf(now - then, then));
  }

  /// 分類: every category ranked by what was spent, against the same time
  /// a year before; each opens its entries.
  List<Widget> _mix(Report report, bool byMonth) {
    final book = widget.book;
    return [
      if (report.names.isNotEmpty) ...[
        CategoryBubbles(book: book, report: report, onCategory: _showCategory),
        CategoryTrends(
          book: book,
          report: report,
          byMonth: byMonth,
          onCategory: _showCategory,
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
