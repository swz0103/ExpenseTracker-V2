import 'dart:async';

import 'package:flutter/material.dart';

import 'package:design/design_system.dart';
import 'package:design/display/amount.dart';
import 'package:design/glyphs.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/words/words.dart';
import 'package:ledger_recurring/ledger_recurring.dart' show RecurringBook;

import '../../../core/ledger/ledger.dart' show Recurring;
import '../../../core/messages/search_messages.dart';
import '../../../core/navigation/nav.dart';
import '../../../core/widgets/search_box.dart';
import '../model/search_finder.dart';
import 'found_rows.dart';

/// 搜尋 over the whole book and the settings at once, from the magnifier
/// on 首頁 (G1, decisions.md 「全域搜尋」): what is typed is looked for as
/// it is typed, pills choose a kind with how many there are of each, and
/// under them the records, the merchants, then the recurring items and
/// the settings.
class SearchPage extends StatefulWidget {
  const SearchPage({
    super.key,
    required this.finder,
    required this.changes,
    required this.today,
    required this.recurring,
    required this.record,
    required this.onBack,
    required this.onOpen,
    required this.onRecurring,
    required this.onShowAmounts,
    this.start = AppRoutes.search,
  });

  final SearchFinder finder;

  /// Changes of what is searched and of 隱藏金額: found again after.
  final Listenable changes;
  final DateTime Function() today;

  /// What a recurring item's row says of it.
  final RecurringBook recurring;

  /// A record's row on its line, as 紀錄 draws it, with its details a tap
  /// away: drawn by the app, as it reads the whole book.
  final Widget Function(FoundRecord found, MarkLine line) record;

  /// The words and the kind to open on, when come back to.
  final SearchRoute start;

  final VoidCallback onBack;

  /// Opens the page of something found, which comes back to this search.
  final ValueChanged<AppRoute> onOpen;

  /// Opens a recurring item to change.
  final ValueChanged<Recurring> onRecurring;

  /// Turns 隱藏金額 off, from an amount looked for while it is on.
  final VoidCallback onShowAmounts;

  @override
  State<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends State<SearchPage> {
  /// How many records and merchants 全部 shows before 看全部.
  static const _first = 3;

  late final _text = TextEditingController(text: widget.start.words);
  final _focus = FocusNode();

  /// Waits for a pause in typing before searching, as 紀錄 does.
  Timer? _typing;

  /// The words searched for, once typing has paused.
  late String _words = widget.start.words;
  late SearchKind _kind = widget.start.kind;

  /// What [_words] find, kept until they or the book change: another
  /// kind chosen shows what is already found.
  SearchFound? _kept;
  SearchFound get _found => _kept ??= widget.finder.find(_words);

  bool get _hidden => widget.finder.amountsHidden();

  @override
  void initState() {
    super.initState();
    widget.changes.addListener(_changed);
  }

  @override
  void dispose() {
    widget.changes.removeListener(_changed);
    _typing?.cancel();
    _text.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _changed() => setState(() => _kept = null);

  void _typed(String text) {
    _typing?.cancel();
    _typing = Timer(searchPause, () {
      if (mounted) _search(text);
    });
    // The clear button comes and goes with the first letter.
    setState(() {});
  }

  void _search(String words) {
    _typing?.cancel();
    if (words == _words) return;
    setState(() {
      _words = words;
      _kept = null;
      // Nothing to choose a kind of any more: the next words are looked
      // for everywhere again.
      if (words.trim().isEmpty) _kind = SearchKind.all;
    });
  }

  /// Empties the box, ready for other words.
  void _clear() {
    _text.clear();
    _search('');
    _focus.requestFocus();
  }

  /// Looks for the [example] offered while nothing is typed.
  void _try(String example) {
    _text.text = example;
    _focus.unfocus();
    _search(example);
  }

  void _choose(SearchKind kind) => setState(() => _kind = kind);

  /// Opens [page] so that back returns to these words and this kind.
  void _open(AppRoute page) => widget.onOpen(
    FoundRoute(
      page,
      from: SearchRoute(words: _found.words, kind: _kind),
    ),
  );

  /// 紀錄 on the same words, with its filters and sums.
  void _openRecords() => _open(RecordsRoute(search: _found.words));

  @override
  Widget build(BuildContext context) {
    final found = _found;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            Space.s2,
            Space.s2,
            Space.s5,
            Space.s1,
          ),
          child: _box(),
        ),
        if (found.words.isNotEmpty) _pills(found),
        Expanded(
          // A drag down the results puts the keyboard away.
          child: NotificationListener<ScrollStartNotification>(
            onNotification: (start) {
              if (start.dragDetails != null) _focus.unfocus();
              return false;
            },
            child: HeadedList.lazy(
              // Other words, or another kind, start from the top.
              key: ValueKey((found.words, _kind)),
              header: const SizedBox.shrink(),
              padding: const EdgeInsets.fromLTRB(
                Space.s5,
                0,
                Space.s5,
                Space.s8,
              ),
              runs: _lines(found),
            ),
          ),
        ),
      ],
    );
  }

  /// Back, and the box to type in, ready at once unless come back to.
  Widget _box() => Row(
    children: [
      IconButton(
        tooltip: Words.back,
        onPressed: widget.onBack,
        icon: const GlyphIcon(Glyph.back, size: 24),
      ),
      const SizedBox(width: Space.s1),
      Expanded(
        child: TextField(
          controller: _text,
          focusNode: _focus,
          autofocus: widget.start.words.isEmpty,
          textInputAction: TextInputAction.search,
          onChanged: _typed,
          onSubmitted: _search,
          decoration:
              searchBoxLook(
                context,
                hint: SearchWords.hint,
                onClear: _text.text.isEmpty ? null : _clear,
              ).copyWith(
                // With large text the hint takes lines what is typed does
                // not need, over the results.
                maintainHintSize: false,
              ),
        ),
      ),
    ],
  );

  /// The kinds with how many of each were found, on one row that slides:
  /// a screen reader is told the whole once a search is done.
  Widget _pills(SearchFound found) => Semantics(
    container: true,
    liveRegion: true,
    label: SearchWords.found(
      countOf(found.count(SearchKind.all), CountUnit.items),
    ),
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: Space.s5),
      child: Row(
        children: [
          for (final kind in SearchKind.values) ...[
            if (kind != SearchKind.all) const SizedBox(width: Space.s1),
            ChoicePill(
              label: SearchWords.pill(_nameOf(kind), found.count(kind)),
              selected: kind == _kind,
              onTap: () => _choose(kind),
            ),
          ],
        ],
      ),
    ),
  );

  static String _nameOf(SearchKind kind) => switch (kind) {
    SearchKind.all => SearchWords.all,
    SearchKind.records => SearchWords.records,
    SearchKind.merchants => SearchWords.merchants,
    SearchKind.recurring => SearchWords.recurring,
    SearchKind.settings => SearchWords.settings,
  };

  /// The lines under the pills: what was found of the kind chosen, or why
  /// there is nothing.
  List<LineRun> _lines(SearchFound found) {
    if (_nothing(found) case final why?) return [LineRun.one(why)];
    final others = [
      if (_kind != SearchKind.settings)
        for (final item in found.recurring) _recurring(item),
      if (_kind != SearchKind.recurring)
        for (final setting in found.settings) _setting(setting),
    ];
    return switch (_kind) {
      SearchKind.all => _everything(found, others),
      SearchKind.records => [
        LineRun.one(
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: _link(
              SearchWords.inRecords,
              SearchWords.seeAllRecords,
              _openRecords,
            ),
          ),
        ),
        ..._leftOut(found),
        _records(found.records),
      ],
      SearchKind.merchants => [_merchants(found.merchants)],
      SearchKind.recurring || SearchKind.settings => [_ofLine(others)],
    };
  }

  /// Every kind: the first few records and merchants, each with the way
  /// to the rest, then the recurring items and the settings.
  List<LineRun> _everything(
    SearchFound found,
    List<Widget Function(MarkLine line)> others,
  ) {
    final SearchFound(:records, :merchants) = found;
    return [
      ..._leftOut(found),
      if (records.isNotEmpty) ...[
        _head(
          SearchWords.records,
          _link(SearchWords.seeAll, SearchWords.seeAllRecords, _openRecords),
        ),
        _records([...records.take(_first)]),
      ],
      if (merchants.isNotEmpty) ...[
        _head(
          SearchWords.merchants,
          merchants.length <= _first
              ? null
              : _link(
                  SearchWords.seeAll,
                  SearchWords.seeAllMerchants,
                  () => _choose(SearchKind.merchants),
                ),
        ),
        _merchants([...merchants.take(_first)]),
      ],
      if (others.isNotEmpty) ...[
        _head(SearchWords.others, null),
        _ofLine(others),
      ],
    ];
  }

  LineRun _head(String title, Widget? link) => LineRun.one(
    Padding(
      padding: const EdgeInsets.only(top: Space.s3),
      child: TitleRow(title, trailing: link),
    ),
  );

  Widget _link(String words, String spoken, VoidCallback onTap) => TapArea(
    label: spoken,
    onTap: onTap,
    child: Text(words, style: accentSmall),
  );

  /// Says the records were not looked through by the amount typed, while
  /// amounts are hidden.
  List<LineRun> _leftOut(SearchFound found) => [
    if (found.amountsLeftOut)
      LineRun.one(
        const Padding(
          padding: EdgeInsets.only(top: Space.s2, left: Space.s1),
          child: Text(SearchWords.amountsLeftOut, style: mutedSmall),
        ),
      ),
  ];

  /// [records] by day, newest first, the day over each day's.
  LineRun _records(List<FoundRecord> records) => LineRun(records.length, (i) {
    final day = records[i].entry.date;
    final first = i == 0 || records[i - 1].entry.date != day;
    final last = i == records.length - 1 || records[i + 1].entry.date != day;
    final row = widget.record(records[i], (above: !first, below: !last));
    if (!first) return row;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FoundDay(day, today: widget.today()),
        row,
      ],
    );
  });

  LineRun _merchants(List<FoundMerchant> merchants) => _ofLine([
    for (final merchant in merchants)
      (line) => FoundMerchantRow(
        merchant,
        hidden: _hidden,
        line: line,
        onTap: () => _open(AppRoutes.merchant(merchant.name)),
      ),
  ]);

  Widget Function(MarkLine line) _recurring(Recurring item) =>
      (line) => FoundRecurringRow(
        item,
        book: widget.recurring,
        today: widget.today(),
        hidden: _hidden,
        line: line,
        onTap: () => widget.onRecurring(item),
      );

  Widget Function(MarkLine line) _setting(FoundSetting setting) =>
      (line) => FoundSettingRow(
        setting,
        line: line,
        onTap: () => _open(setting.route),
      );

  /// [rows] on one line of marks.
  LineRun _ofLine(List<Widget Function(MarkLine line)> rows) => LineRun(
    rows.length,
    (i) => rows[i]((above: i > 0, below: i < rows.length - 1)),
  );

  /// Why there is nothing to list, with one thing to do about it; null
  /// when there is.
  Widget? _nothing(SearchFound found) {
    final words = found.words;
    if (words.isEmpty) {
      // A book with no merchant yet: a setting every phone has.
      final example = widget.finder.example ?? SettingsDestination.trash.label;
      return _empty(
        SearchWords.nothingTyped,
        SearchWords.tryOne(example),
        () => _try(example),
      );
    }
    if (found.count(_kind) > 0) return null;
    final elsewhere = found.count(SearchKind.all);
    if (elsewhere > 0) {
      return _empty(
        SearchWords.nothingHere(
          _nameOf(_kind),
          words,
          countOf(elsewhere, CountUnit.items),
        ),
        SearchWords.seeEverything,
        () => _choose(SearchKind.all),
      );
    }
    if (found.amountsLeftOut) {
      return _empty(
        SearchWords.amountsLeftOut,
        SearchWords.showAmounts,
        widget.onShowAmounts,
      );
    }
    return _empty(SearchWords.nothing(words), SearchWords.startAgain, _clear);
  }

  Widget _empty(String message, String action, VoidCallback onAction) =>
      EmptyState(
        glyph: Glyph.search,
        color: AppColors.accent,
        message: message,
        action: action,
        actionKey: Keys.emptyAction('search'),
        onAction: onAction,
      );
}
