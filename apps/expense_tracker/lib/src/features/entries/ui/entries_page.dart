import 'dart:async';

import 'package:flutter/material.dart';

import 'package:design/display/date.dart' show formatDayRange;
import 'package:design/display/shown.dart';
import 'package:design/display/amount.dart';

import '../../../core/widgets/pickers.dart';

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
import 'entries_search.dart';
import 'record_lines.dart';
import 'entry_menu.dart';
import 'pick_bar.dart';
import 'week_fold.dart';
import '../../../core/navigation/nav.dart';

import 'package:design/search_box.dart';

import '../../../core/widgets/shown_amounts.dart';

import 'package:design/spacing.dart';
import 'package:design/words/words.dart';

import '../../../core/messages/flow_messages.dart';
import '../../../core/messages/record_menu_messages.dart';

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

class _EntriesPageState extends State<EntriesPage> {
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

  /// The entries picked for a change at once; a long press starts it.
  final _picked = <String>{};

  /// The weeks before this one opened by a tap on their line, by their
  /// Sunday; a new month starts with them folded again.
  final _opened = <DateTime>{};

  String get _words => (_search ?? '').trim();

  /// The title, named as its tab is (UX-08): kept, as nothing in it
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

  void _toggle(Entry e) {
    Haptics.selection();
    setState(() {
      if (!_picked.remove(e.id)) _picked.add(e.id);
    });
  }

  /// The picked entries still in the ledger, each looked up by its id.
  List<Entry> get _pickedEntries => [
    for (final id in _picked) ?widget.ledger.entries.byId(id),
  ];

  /// Says how many of [total] entries a change reached, and ends the
  /// picking.
  void _done(String what, int changed, int total) {
    setState(_picked.clear);
    showNote(
      context,
      changed == total
          ? '已$what ${countOf(changed, CountUnit.entries)}'
          : '已$what ${countOf(changed, CountUnit.entries)}，其餘 ${countOf(total - changed, CountUnit.entries)}不適用',
    );
  }

  /// Puts [picked] under a category chosen: those picked, or the one a
  /// long press opened the menu of.
  Future<void> _pickCategory(List<Entry> picked) async {
    final ledger = widget.ledger;
    final income = picked.every((e) => e.type == EntryType.income);
    final name = await pickOption<String>(
      context,
      title: '改成哪個分類',
      selected: null,
      options: categoryOptions(ledger, income: income),
    );
    if (name == null || !mounted) return;
    _done(
      RecordMenuWords.changeCategory,
      ledger.entryCommands.recategorize(picked, name),
      picked.length,
    );
  }

  /// Moves [picked] to an account chosen, as [_pickCategory].
  Future<void> _pickAccount(List<Entry> picked) async {
    final ledger = widget.ledger;
    final options = accountOptions(
      ledger,
      where: (a) => ledger.entryCommands.movesToAccount(picked, a.id),
    );
    if (options.isEmpty) {
      return showNote(context, RecordMenuWords.noAccountFits);
    }
    final id = await pickOption<String>(
      context,
      title: '改到哪個帳戶',
      selected: null,
      columns: 3,
      options: options,
    );
    if (id == null || !mounted) return;
    _done(
      RecordMenuWords.changeAccount,
      ledger.entryCommands.moveToAccount(picked, id),
      picked.length,
    );
  }

  /// Deletes every picked entry as one change, with one way back for all
  /// of them. When the ledger refuses (a later sale would be short of
  /// shares) nothing is taken, the ledger says why, and the picks stay.
  void _removePicked() {
    final picked = _pickedEntries;
    if (picked.isEmpty) {
      setState(_picked.clear);
      return;
    }
    if (deleteEntries(context, widget.ledger, picked).isEmpty) return;
    setState(_picked.clear);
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
      (e) => filter.shows(ledger, e),
      ledger.entryQueryService,
    );
  }

  Future<void> _openFilter() async {
    final applied = await showLedgerFilter(context, widget.ledger, _filter);
    if (applied != null && mounted) _relist(() => _filter = applied);
  }

  @override
  Widget build(BuildContext context) {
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

  /// What sits above the entries: the title and month, what to do with
  /// the picked entries, the kinds, search and the filters on.
  List<Widget> _head(_Shown shown) {
    final filter = _filter;
    final account = filter.account;
    return [
      _title,
      // On a row of its own, in words (2026-12-20); what is listed instead
      // while it is not the month's (A56, F12).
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
      if (_picked.isNotEmpty)
        PickBar(
          count: _picked.length,
          onCategory: () => _pickCategory(_pickedEntries),
          onAccount: () => _pickAccount(_pickedEntries),
          onRemove: _removePicked,
          onCancel: () => setState(_picked.clear),
        ),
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
  /// into and out of it, in its currency (R159-1).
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
  /// that has others (D117), with 記一筆; or none the search and filters
  /// let through, with 清除篩選 (D85).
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
          message: widget.ledger.entries.isEmpty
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
    EntryLine(:final entry, :final merge, :final first, :final last) => _tile(
      entry,
      merge: merge,
      first: first,
      last: last,
    ),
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

  Widget _tile(
    Entry e, {
    required bool merge,
    required bool first,
    required bool last,
  }) {
    final ledger = widget.ledger;
    final line = (above: !first, below: !last);
    if (_picked.isNotEmpty) {
      return Container(
        color: _picked.contains(e.id)
            ? AppColors.accent.withValues(alpha: 0.12)
            : null,
        child: EntryTile(
          ledger: ledger,
          entry: e,
          divider: !last,
          merge: merge,
          line: line,
          onTap: () => _toggle(e),
        ),
      );
    }
    return EntryRow(
      ledger: ledger,
      entry: e,
      divider: !last,
      merge: merge,
      line: line,
      onOpen: widget.nav.showEntry,
      onLongPress: (at) => _menu(e, at),
    );
  }

  /// The quick menu of [e] where it was long pressed, [at] (H2).
  void _menu(Entry e, Offset at) {
    Haptics.medium();
    final ledger = widget.ledger;
    final change = widget.nav.changeEntry;
    final plain = e.type == EntryType.expense || e.type == EntryType.income;
    unawaited(
      showDotsMenu(
        context,
        at,
        entryMenu(
          onCategory: plain ? () => _pickCategory([e]) : null,
          onAccount: plain ? () => _pickAccount([e]) : null,
          onDate: change == null ? null : () => change(e, ComposeStart.date),
          onLend: change == null || !canLend(ledger.accounts, e)
              ? null
              : () => change(e, ComposeStart.lend),
          onPick: () => _toggle(e),
          onDelete: () => deleteEntries(context, ledger, [e]),
        ),
      ),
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
