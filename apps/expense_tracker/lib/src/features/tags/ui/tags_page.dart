import 'dart:async';

import 'package:flutter/material.dart';

import 'package:design/design_system.dart';
import 'package:design/display/amount.dart';
import 'package:design/display/shown.dart';
import 'package:design/glyphs.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/words/words.dart';

import '../../../core/ledger/ledger.dart';
import '../../../core/messages/tags_messages.dart';
import '../../../core/navigation/nav.dart';
import '../model/merchant_ranks.dart';
import '../model/name_search.dart';
import '../model/tag_summary.dart';
import '../model/tag_years.dart';
import 'merchant_bars.dart';
import 'tag_summary_blocks.dart';
import 'tag_tiles.dart';

/// 標籤與商家 on one page: a cover for the tag of the latest entry (its
/// days, total, a day's spending and its categories), this year's tags as
/// squares two to a row with 「2025 ›」 to the years before, then 常去的商家
/// as bars by visits or by spending. The magnifier finds tags and
/// merchants together. A tap opens that tag's or merchant's page.
class TagsPage extends StatefulWidget {
  const TagsPage({
    super.key,
    required this.ledger,
    required this.nav,
    this.merchants = false,
  });

  final Ledger ledger;
  final Nav nav;

  /// Coming back from a merchant's page: with nothing kept of how this
  /// page was left (the merchant was opened from elsewhere), every
  /// merchant is listed, the one just seen among them.
  final bool merchants;

  static const title = TagsWords.title;

  /// How many merchants are listed before 看全部.
  static const firstMerchants = 5;

  @override
  State<TagsPage> createState() => _TagsPageState();
}

/// How the page was left as a tag or a merchant was opened from it: back
/// from there, it is as it was, not at its top with the search gone.
typedef _Left = ({
  double offset,
  int? year,
  RankBy by,
  bool all,
  String? sought,
});

class _TagsPageState extends State<TagsPage> {
  /// Where [_Left] is kept: with the route the pages are swapped in.
  static const _leftKey = ValueKey('tags-page:left');

  late final _Left? _left = _takeLeft();

  /// The older year whose tags are shown; null for the first, this one.
  late var _year = _left?.year;
  late var _by = _left?.by ?? RankBy.visits;
  late var _all = _left?.all ?? widget.merchants;

  /// Whether the search field is open.
  late var _searching = _left?.sought != null;
  late final _sought = TextEditingController(text: _left?.sought);
  late final _scroll = ScrollController(
    initialScrollOffset: _left?.offset ?? 0,
  );

  Ledger get ledger => widget.ledger;
  Shown get _shown => Shown(ledger.amounts.hidden);

  _Left? _takeLeft() {
    final bucket = PageStorage.maybeOf(context);
    final left = bucket?.readState(context, identifier: _leftKey);
    // Once: opened from 更多 again, the page starts at its top.
    bucket?.writeState(context, null, identifier: _leftKey);
    return left is _Left ? left : null;
  }

  @override
  void dispose() {
    _sought.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _open(AppRoute page) {
    final _Left left = (
      offset: _scroll.hasClients ? _scroll.offset : 0,
      year: _year,
      by: _by,
      all: _all,
      sought: _searching ? _sought.text : null,
    );
    PageStorage.maybeOf(context)
        ?.writeState(context, left, identifier: _leftKey);
    widget.nav.open(page);
  }

  void _openTag(String tag) => _open(AppRoutes.tag(tag));

  void _toggleSearch() => setState(() {
    _searching = !_searching;
    _sought.clear();
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      // Tags and merchants of the entries, categories' colours.
      listenable: ledger.watch(const {Topic.entries, Topic.categories}),
      builder: (context, _) => PrimaryScrollController(
        controller: _scroll,
        child: HeadedList.lazy(
          padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s8),
          header: _header(),
          runs: _searching && _sought.text.trim().isNotEmpty
              ? _found()
              : _page(),
        ),
      ),
    );
  }

  Widget _header() {
    final bar = CenterHeader(
      TagsPage.title,
      onBack: widget.nav.back,
      actions: [
        HeaderButton(
          glyph: _searching ? Glyph.close : Glyph.search,
          label: _searching ? TagsWords.closeSearch : TagsWords.search,
          onTap: _toggleSearch,
        ),
      ],
    );
    if (!_searching) return bar;
    return Column(
      children: [
        bar,
        Padding(
          padding: const EdgeInsets.only(bottom: Space.s3),
          child: _field(),
        ),
      ],
    );
  }

  Widget _field() => TextField(
    controller: _sought,
    // Not as the page comes back from a result: the keyboard would cover
    // the others.
    autofocus: _left?.sought == null || _sought.text.isEmpty,
    textInputAction: TextInputAction.search,
    onChanged: (_) {
      // What is found starts at its top, however far down the page was.
      if (_scroll.hasClients) _scroll.jumpTo(0);
      setState(() {});
    },
    decoration: InputDecoration(
      hintText: TagsWords.search,
      hintMaxLines: hintLines(context),
      isDense: true,
      filled: true,
      fillColor: AppColors.white,
      contentPadding: const EdgeInsets.symmetric(vertical: Space.s4),
      prefixIcon: const Padding(
        padding: EdgeInsets.all(Space.s3),
        child: GlyphIcon(Glyph.search, size: 18, color: AppColors.muted),
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Radii.large),
        borderSide: BorderSide.none,
      ),
    ),
  );

  /// The merchants in the order [_by] puts them, those only on 預定
  /// entries last, with no visit yet (review 94, R94-5).
  List<MerchantRank> _merchants() => merchantRanks(
    ledger.nameService.merchantStats,
    ledger.nameService.merchants,
    _by,
  );

  /// Each of [names] as a project; every one listed has an entry.
  List<TagSummary> _summaries(Iterable<String> names) => [
    for (final name in names)
      ?tagSummaryOf(ledger.nameService, name, ledger.today),
  ];

  /// The page while nothing is sought.
  List<LineRun> _page() {
    // Every tag, those only on 預定 entries too: each can be opened from
    // here (review 88, R88-5). Each read is kept per change of the
    // entries (review 86, R86-3).
    final years = tagYears(
      ledger.nameService.tagsByYear,
      thisYear: ledger.today.year,
    );
    final merchants = _merchants();
    if (years.isEmpty && merchants.isEmpty) return [LineRun.one(_nothing())];
    // No cover while every tag is only on 預定 entries.
    final latest = ledger.nameService.latestTag;
    final cover = latest == null
        ? null
        : tagSummaryOf(ledger.nameService, latest, ledger.today);
    return [
      if (cover != null)
        LineRun.one(
          TagSummaryCard(
            project: cover,
            shown: _shown,
            today: ledger.today,
            colorOf: (name) => shownColor(Color(ledger.category(name).color)),
            recent: true,
            onTap: () => _openTag(cover.tag),
          ),
        ),
      ..._tagRuns(years),
      ..._merchantRuns(merchants),
    ];
  }

  /// A new book: why the page is empty, and the way on.
  Widget _nothing() => EmptyState(
    glyph: Glyph.ticket,
    color: tagColor,
    message: TagsWords.nothing,
    action: Words.record,
    actionKey: Keys.emptyAction('tags'),
    onAction: () => unawaited(widget.nav.compose()),
  );

  /// The tags of one year, this one unless an older was asked for, with
  /// the ways to the year before and back to the one after.
  List<LineRun> _tagRuns(List<(int, List<String>)> years) {
    if (years.isEmpty) {
      return [
        LineRun.each(const [
          _Heading(Words.tag),
          EmptyState.inline(TagsWords.noTags),
        ]),
      ];
    }
    // The year asked for may have lost its last tag since.
    final asked = years.indexWhere((y) => y.$1 == _year);
    final at = asked < 0 ? 0 : asked;
    final (year, names) = years[at];
    final before = at + 1 < years.length ? years[at + 1].$1 : null;
    final after = at > 0 ? years[at - 1].$1 : null;
    return [
      LineRun.one(
        _Heading(
          TagsWords.tagsOf(year == ledger.today.year ? null : year),
          count: names.length,
          trailing: before == null && after == null
              ? null
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (after != null) _yearLink(after, older: false),
                    if (before != null) _yearLink(before, older: true),
                  ],
                ),
        ),
      ),
      LineRun.one(
        TagTiles(
          _summaries(names),
          shown: _shown,
          year: year,
          onOpen: _openTag,
        ),
      ),
    ];
  }

  /// 「2025 ›」 to an [older] year, 「‹ 2026」 back to a newer one.
  Widget _yearLink(int year, {required bool older}) {
    Widget arrow(Glyph glyph) =>
        GlyphIcon(glyph, size: 14, color: accentSmall.color);
    return TapArea(
      label: TagsWords.showYear(year),
      onTap: () => setState(() => _year = year),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.s2),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (!older) arrow(Glyph.back),
            Text('$year', style: accentSmall),
            if (older) arrow(Glyph.next),
          ],
        ),
      ),
    );
  }

  /// The first few of [merchants], or [_all], each a line of the list, so
  /// a book of hundreds builds those on screen only.
  List<LineRun> _merchantRuns(List<MerchantRank> merchants) {
    if (merchants.isEmpty) {
      return [
        LineRun.each(const [
          _Heading(TagsWords.merchants),
          EmptyState.inline(TagsWords.noMerchants),
        ]),
      ];
    }
    const few = TagsPage.firstMerchants;
    final shown = _all || merchants.length <= few ? merchants.length : few;
    return [
      LineRun.one(
        _Heading(
          TagsWords.merchants,
          trailing: SizedBox(
            width: largeText(context) ? double.infinity : 148,
            child: Segments(
              labels: const [TagsWords.byVisits, TagsWords.bySpending],
              selected: RankBy.values.indexOf(_by),
              onChanged: (i) => setState(() => _by = RankBy.values[i]),
            ),
          ),
        ),
      ),
      LineRun(shown, (i) => _bar(merchants[i], merchants.first)),
      if (merchants.length > few)
        LineRun.one(
          Center(
            child: SmallLink(
              _all
                  ? TagsWords.showFewer(few)
                  : TagsWords.showAll(merchants.length),
              () => setState(() => _all = !_all),
            ),
          ),
        ),
    ];
  }

  Widget _bar(MerchantRank merchant, MerchantRank most) => MerchantBar(
    merchant,
    most: most,
    by: _by,
    shown: _shown,
    onTap: () => _open(AppRoutes.merchant(merchant.name)),
  );

  /// The tags and the merchants whose names hold what is sought, each
  /// kind under its heading; the bars are as long as on the page itself.
  List<LineRun> _found() {
    final words = _sought.text.trim();
    final names = ledger.nameService;
    final tags = _summaries(namesHolding(words, names.tags, tags: true));
    final merchants = _merchants();
    final holding = namesHolding(words, names.merchants).toSet();
    final found = [
      for (final m in merchants)
        if (holding.contains(m.name)) m,
    ];
    if (tags.isEmpty && found.isEmpty) {
      return [
        LineRun.one(
          Semantics(
            liveRegion: true,
            child: EmptyState.inline(TagsWords.nothingFound(words)),
          ),
        ),
      ];
    }
    return [
      if (tags.isNotEmpty) ...[
        LineRun.one(_Heading(Words.tag, count: tags.length)),
        LineRun.one(
          TagTiles(
            tags,
            shown: _shown,
            year: ledger.today.year,
            onOpen: _openTag,
          ),
        ),
      ],
      if (found.isNotEmpty) ...[
        LineRun.one(_Heading(Words.merchant, count: found.length)),
        LineRun(found.length, (i) => _bar(found[i], merchants.first)),
      ],
    ];
  }
}

/// The heading of a part of the page: its name and how many it holds,
/// with a way on or a switch on the right, under it where it would not
/// fit beside.
class _Heading extends StatelessWidget {
  const _Heading(this.title, {this.count, this.trailing});

  final String title;
  final int? count;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final count = this.count;
    return Padding(
      padding: const EdgeInsets.only(top: Space.s5, bottom: Space.s2),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: Space.s2,
        children: [
          Semantics(
            header: true,
            label: count == null
                ? title
                : TagsWords.counted(title, countOf(count, CountUnit.pieces)),
            excludeSemantics: true,
            child: Text.rich(
              TextSpan(
                text: title,
                style: const TextStyle(
                  fontSize: TextSize.title,
                  fontWeight: FontWeight.w800,
                ),
                children: [
                  if (count != null)
                    TextSpan(text: '  $count', style: mutedSmall),
                ],
              ),
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }
}
