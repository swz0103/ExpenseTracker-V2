import 'dart:async';

import 'package:flutter/material.dart';

import 'package:design/display/date.dart' show formatDayRange;
import 'package:design/display/shown.dart';
import 'package:design/display/amount.dart';

import 'package:design/glyphs.dart';
import 'package:design/haptics.dart';
import 'package:design/theme.dart';
import 'package:design/design_system.dart';

import '../../../core/ledger/ledger.dart';
import '../../../core/widgets/entry_tile.dart';
import '../model/listed_days.dart';
import '../model/record_rows.dart';
import 'day_heading_words.dart';
import 'entries_filter_sheet.dart';
import 'entries_picking.dart';
import 'entries_search.dart';
import 'entry_filter.dart';
import 'record_lines.dart';
import 'week_fold.dart';
import '../../../core/navigation/back_first.dart';
import '../../../core/navigation/nav.dart';

import 'package:design/search_box.dart';

import '../../../core/widgets/shown_amounts.dart';

import 'package:design/spacing.dart';
import 'package:design/words/words.dart';

import '../../../core/messages/flow_messages.dart';

/// 紀錄: every entry of the month by day, with search and filters; what
/// the month came to is on 首頁 (2026-12-25). 設定 exports it.
class EntriesPage extends StatefulWidget {
  const EntriesPage({
    super.key,
    required this.ledger,
    required this.nav,
    this.search = '',
  });

  final Ledger ledger;
  final Nav nav;

  /// The words the page opens searching for, from 看全部 on 搜尋; none
  /// when opened from its tab.
  final String search;

  @override
  State<EntriesPage> createState() => _EntriesPageState();
}

class _EntriesPageState extends State<EntriesPage>
    with EntriesPicking<EntriesPage> {
  @override
  Ledger get book => widget.ledger;

  @override
  Nav get nav => widget.nav;

  late var _month = (widget.ledger.today.year, widget.ledger.today.month);
  var _filter = const EntryFilter();

  /// Whether the search's box stands in the place of the kinds.
  late var _searching = widget.search.isNotEmpty;

  /// The words searched for, once typing has paused.
  late String? _search = widget.search;

  /// Waits for a pause in typing before searching, so each letter does
  /// not go through every entry.
  Timer? _typing;

  /// What is typed in the search field, kept here rather than in the
  /// field: the field is a line of the list, and lines scrolled far away
  /// are let go and built again.
  late final _searchText = TextEditingController(text: widget.search);

  /// The search field's focus: asked for once when the search opens, not
  /// each time the field is built again.
  final _searchFocus = FocusNode();

  /// Where the list stands ([_relist]).
  final _scroll = ScrollController();

  /// The weeks before this one opened by a tap on their line, by their
  /// Sunday; a new month starts with them folded again.
  final _opened = <DateTime>{};

  String get _words => (_search ?? '').trim();

  /// The title, named as its tab is: kept, as nothing in it
  /// follows the entries.
  static const _title = PageHeader(Words.records);

  @override
  void dispose() {
    _typing?.cancel();
    _searchText.dispose();
    _searchFocus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  /// A [change] of what is searched for or filtered on: another list, seen
  /// from its top, where what it lists is said.
  void _relist(VoidCallback change) {
    setState(change);
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _typed(String text) {
    _typing?.cancel();
    _typing = Timer(searchPause, () {
      if (mounted) _relist(() => _search = text);
    });
  }

  /// Opens the search's box, ready to type in.
  void _openSearch() {
    setState(() => _searching = true);
    _searchFocus.requestFocus();
  }

  /// Takes the search away, and its box.
  void _closeSearch() {
    _typing?.cancel();
    _searchText.clear();
    _searchFocus.unfocus();
    _relist(() {
      _search = null;
      _searching = false;
    });
  }

  /// What the list shows, kept until the month, the filter, the search,
  /// the day or what it rests on changes: a frame after 隱藏金額 or a
  /// change elsewhere in the book builds only the lines on screen.
  _Shown? _kept;

  /// What the page rests on: the entries, and the accounts and categories
  /// their lines name.
  static const _topics = {Topic.entries, Topic.accounts, Topic.categories};

  late final _changes = widget.ledger.watch(_topics);

  _Shown _shownNow() {
    final ledger = widget.ledger;
    final key = (
      _month,
      _filter,
      _words,
      ledger.today,
      ledger.revisionOf(Topic.entries),
      ledger.revisionOf(Topic.accounts),
      ledger.revisionOf(Topic.categories),
    );
    final kept = _kept;
    if (kept != null && kept.key == key) return kept;
    final shown = _shown();
    final reports = ledger.reportService;
    final account = _filter.account;
    return _kept = _Shown(
      key,
      shown.rows,
      shown.sums(reports, account),
      // Narrowed, a day is headed with what its listed entries sum to,
      // as the line above them is.
      daySums: _words.isEmpty && _filter.count == 0
          ? null
          : shown.daySums(reports, account),
    );
  }

  /// The month's entries, the chosen days', or every month's that match
  /// the search, that the filters let through; newest first. Entries are
  /// read from the ledger's months, only those the month or the chosen
  /// days cover. A group shows as one row by its spending, or its members
  /// that match one by one when the spending does not ([recordRows]).
  RecordRows _shown() {
    final ledger = widget.ledger;
    final filter = _filter;
    final range = filter.range;
    return recordRows(
      recordSource(
        ledger.entries,
        ledger.searchService,
        month: _month,
        words: _words,
        from: range?.start,
        to: range?.end,
      ),
      (e) => filter.shows(ledger.accounts, ledger.categories, e),
      ledger.entryQueryService,
    );
  }

  Future<void> _openFilter() async {
    final applied = await showLedgerFilter(context, widget.ledger, _filter);
    if (applied != null && mounted) _relist(() => _filter = applied);
  }

  /// Back ends the picking, then the search opened here, before it leaves
  /// the page; a search the page was opened with goes back to where it
  /// was asked for.
  VoidCallback? get _closeFirst =>
      endPicking ?? (_searching && widget.search.isEmpty ? _closeSearch : null);

  @override
  Widget build(BuildContext context) => BackFirst(
    steps: nav.backSteps,
    onBack: _closeFirst,
    child: _page(context),
  );

  Widget _page(BuildContext context) {
    return ListenableBuilder(
      listenable: _changes,
      builder: (context, _) {
        final shown = _shownNow();
        // A search or a filter lists every match, by day; the month
        // alone goes by week, the weeks before this one folded.
        final narrowed = _words.isNotEmpty || _filter.count > 0;
        final lines = recordLines(
          shown.rows,
          daySums: shown.daySums,
          today: narrowed ? null : widget.ledger.today,
          opened: _opened,
        );
        // The title and month stay on top; the rest scrolls under them.
        final [title, ...head] = _head(shown);
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.s5),
              child: title,
            ),
            Expanded(
              // A swipe across the page goes to the month before or after;
              // a row's own slide, to 編輯 and 刪除, still wins on the row.
              child: SidewaysSteps(
                onPrevious: _step(-1),
                onNext: _step(1),
                // One line per heading and per entry: only the lines on
                // screen are built, however many a day holds.
                child: ListView.builder(
                  controller: _scroll,
                  padding: const EdgeInsets.fromLTRB(
                    Space.s5,
                    0,
                    Space.s5,
                    Space.s4,
                  ),
                  itemCount: head.length + lines.length,
                  itemBuilder: (context, i) =>
                      i < head.length ? head[i] : _line(lines[i - head.length]),
                ),
              ),
            ),
            // Under the list, not a line of it: in reach however far down
            // the records picked are, and none moves as it comes.
            ?pickBar(),
          ],
        );
      },
    );
  }

  /// The last month the list goes to: this one, or a later one with an
  /// entry written ahead in it.
  (int, int) get _latest {
    final last = lastListedDay(widget.ledger.entries, widget.ledger.today);
    return (last.year, last.month);
  }

  void _showMonth((int, int) month) => setState(() {
    _month = month;
    _opened.clear();
  });

  /// What the page lists while it is not one month's: 全部月份 for a
  /// search, which looks through every month, or the days filtered on.
  /// Null while it is [_month]'s.
  String? get _beyondMonth => switch (_filter.range) {
    _ when _words.isNotEmpty => FlowWords.everyMonth,
    final range? => formatDayRange(
      range.start,
      range.end,
      today: widget.ledger.today,
    ),
    null => null,
  };

  /// What a swipe across the page does: [by] months on, never past
  /// [_latest]; nothing while the page is not one month's.
  VoidCallback? _step(int by) => _beyondMonth != null
      ? null
      : MonthSwitch.step(_month, by, _showMonth, latest: _latest);

  /// The search box's look, with the ✕ that closes it.
  InputDecoration _searchDecoration() => searchBoxLook(
    context,
    hint: FlowWords.searchRecords,
    onClear: _closeSearch,
  );

  /// What sits above the entries: the title and month, the kinds, search
  /// and the filters on.
  List<Widget> _head(_Shown shown) {
    final filter = _filter;
    final account = filter.account;
    return [
      _title,
      // On a row of its own, in words (2026-12-20); what is listed instead
      // while it is not the month's.
      switch (_beyondMonth) {
        final shown? => PeriodName(shown),
        null => MonthSwitch(
          month: _month,
          now: (widget.ledger.today.year, widget.ledger.today.month),
          latest: _latest,
          firstYear: widget.ledger.reportService.firstDay.year,
          onChanged: _showMonth,
        ),
      },
      EntriesTools(
        kind: filter.kind,
        onKind: (kind) {
          Haptics.selection();
          _relist(() => _filter = _filter.withKind(kind));
        },
        searching: _searching,
        onSearch: _openSearch,
        text: _searchText,
        focus: _searchFocus,
        decoration: _searchDecoration,
        onChanged: _typed,
        filterCount: _searching ? filter.count : filter.countBesideKind,
        onFilter: _openFilter,
      ),
      if ((_searching ? filter.count : filter.countBesideKind) > 0)
        EntriesFilterPills(
          filter: filter,
          withKind: _searching,
          today: widget.ledger.today,
          accountName: account == null
              ? null
              : widget.ledger.account(account).name,
          onChange: (change) => _relist(() => _filter = change(_filter)),
        ),
      if (shown.rows.isEmpty)
        _empty(_words.isNotEmpty || filter.count > 0)
      else if (_words.isNotEmpty ||
          filter.countBesideKind > 0 ||
          filter.kind == KindFilter.card)
        _sum(shown),
    ];
  }

  /// What the listed entries come to, while they are narrowed to what no
  /// other page sums: a kind alone is on 首頁. One account's is the money
  /// into and out of it, in its currency.
  Widget _sum(_Shown shown) {
    final ledger = widget.ledger;
    final account = _filter.account;
    String money(int value) => account == null
        ? ledger.money(value)
        : ledger.moneyIn(value, ledger.account(account).currency);
    return EntriesSum(
      count: countOf(shown.rows.length, CountUnit.entries),
      sums: [
        if (shown.income != 0)
          (
            account == null ? Words.income : FlowWords.inflow,
            money(shown.income),
            AppColors.positive,
          ),
        if (shown.expense != 0)
          (
            account == null ? Words.expense : FlowWords.outflow,
            money(shown.expense),
            AppColors.negative,
          ),
      ],
    );
  }

  /// Nothing to list: none written yet, or none this month in a book
  /// that has others, with 記一筆; or none the search and filters
  /// let through, with 清除篩選.
  Widget _empty(bool narrowed) => narrowed
      ? EmptyState(
          glyph: Glyph.search,
          color: AppColors.accent,
          message: FlowWords.noMatches,
          action: FlowWords.clearFilters,
          actionKey: Keys.emptyAction('entries'),
          onAction: _clearAll,
        )
      : EmptyState(
          glyph: Glyph.records,
          color: AppColors.accent,
          message: widget.ledger.entries.firstDate == null
              ? FlowWords.noEntriesYet
              : FlowWords.noEntriesThisMonth,
          action: Words.record,
          actionKey: Keys.emptyAction('entries'),
          onAction: () => unawaited(widget.nav.compose()),
        );

  /// Takes the search and every filter away.
  void _clearAll() {
    _closeSearch();
    _relist(() => _filter = const EntryFilter());
  }

  /// A line of the list: a day's heading with what was spent, or one of
  /// the day's entries, a slice of the day's card.
  Widget _line(RecordLine line) => switch (line) {
    WeekLine() => WeekFold(
      line,
      today: widget.ledger.today,
      onTap: () => setState(() {
        if (!_opened.remove(line.start)) _opened.add(line.start);
      }),
    ),
    DayLine(:final day, :final sums) => _heading(day, sums),
    EntryLine(:final entry, :final merge, :final first, :final last) =>
      entryLine(entry, merge: merge, first: first, last: last),
  };

  Widget _heading(DateTime day, ({int income, int expense})? sums) {
    final l = widget.ledger;
    final book = (l.reportService, l.accounts, Shown(l.amounts.hidden));
    final words = dayHeadingWords(book, day, sums, account: _filter.account);
    return DayHeading(
      day,
      total: words,
      among: _beyondMonth == null ? null : l.today,
    );
  }
}

/// What the record list shows for one month, filter, search and day,
/// with the [key] they make: the rows and their sums.
final class _Shown {
  _Shown(
    this.key,
    this.rows,
    ({int income, int expense}) totals, {
    this.daySums,
  }) : income = totals.income,
       expense = totals.expense;

  final Record key;
  final List<RecordRow> rows;
  final Map<DateTime, ({int income, int expense})>? daySums;
  final int income;
  final int expense;
}
