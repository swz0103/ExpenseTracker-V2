import 'package:core/foundation_values.dart' show YearMonth;
import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:design/motion.dart';
import 'package:design/picture.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:shell/book.dart';

import '../calc/recap.dart';
import '../model/recap_reads.dart';
import '../model/words.dart';
import 'goals_card.dart';
import 'most_card.dart';
import 'recap_looks.dart';
import 'saved_card.dart';
import 'versus_card.dart';
import 'visits_card.dart';

/// 月結回顧: what [month] has to tell, a card at a time, turned with a
/// swipe or the arrows under them. Each can be kept as a picture, its
/// amounts hidden first if wanted.
class RecapPage extends StatelessWidget {
  const RecapPage({
    super.key,
    required this.page,
    required this.reads,
    required this.looks,
    required this.month,
  });

  final PageContext page;
  final RecapReads reads;
  final RecapLooks looks;
  final YearMonth month;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: page.book.watch(const {
      BookTopic.entries,
      BookTopic.categories,
      BookTopic.goals,
    }),
    builder: (context, _) => _Stories(
      page: page,
      reads: reads,
      looks: looks,
      month: month,
      stories: recapOf(reads, month, page.book.today),
    ),
  );
}

class _Stories extends StatefulWidget {
  const _Stories({
    required this.page,
    required this.reads,
    required this.looks,
    required this.month,
    required this.stories,
  });

  final PageContext page;
  final RecapReads reads;
  final RecapLooks looks;
  final YearMonth month;
  final List<RecapStory> stories;

  @override
  State<_Stories> createState() => _StoriesState();
}

class _StoriesState extends State<_Stories> {
  final _cards = PageController();
  var _at = 0;

  /// Amounts hidden on these cards alone, for a picture to share; the
  /// app's own 隱藏金額 hides them whatever this says.
  var _hidden = false;

  /// The card shown, as it is kept as a picture.
  final _picture = GlobalKey();

  bool get _allHidden => widget.page.book.amountsHidden;

  @override
  void didUpdateWidget(_Stories old) {
    super.didUpdateWidget(old);
    // A card may go with a change of the book, such as the last goal.
    final last = widget.stories.length - 1;
    if (_at > last && last >= 0) _at = last;
  }

  @override
  void dispose() {
    _cards.dispose();
    super.dispose();
  }

  void _turn(int to) {
    // None when the person asks to reduce motion, which animateToPage
    // does not take.
    if (Motion.of(context, Motion.medium1) == Duration.zero) {
      return _cards.jumpToPage(to);
    }
    _cards
        .animateToPage(
          to,
          duration: Motion.of(context, Motion.medium1),
          curve: Curves.easeOut,
        )
        .ignore();
  }

  /// Keeps the card shown as a picture.
  Future<void> _savePicture(
    Future<bool> Function(String name, List<int> bytes) save,
  ) async {
    final name = RecapWords.pictureName(
      '${widget.month}',
      _titleOf(widget.stories[_at]),
    );
    try {
      final picture = await pictureOf(_picture);
      if (picture == null) return;
      final saved = await save(name, picture);
      if (saved && mounted) showNote(context, RecapWords.pictureSaved);
    } on Object catch (error, stack) {
      // Kept in the app's error log through looks.record, and said.
      widget.looks.record(RecapWords.savePicture, error, stack);
      if (mounted) {
        showNote(
          context,
          widget.looks.problemNote(RecapWords.pictureNotSaved, error),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final stories = widget.stories;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.s5),
          child: _header(),
        ),
        if (stories.isEmpty)
          const EmptyState(
            glyph: Glyph.cycleCalendar,
            color: AppColors.faint,
            message: RecapWords.nothing,
          )
        else ...[
          Expanded(
            child: PageView.builder(
              controller: _cards,
              onPageChanged: (at) => setState(() => _at = at),
              itemCount: stories.length,
              itemBuilder: (context, i) => _page(i, stories[i]),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: Space.s5),
            child: _Turner(at: _at, of: stories.length, onTurn: _turn),
          ),
        ],
      ],
    );
  }

  Widget _header() => CenterHeader(
    RecapWords.title(widget.month.month),
    onBack: widget.page.nav.back,
    actions: [
      if (widget.stories.isNotEmpty) ...[
        if (!_allHidden)
          HeaderButton(
            glyph: _hidden ? Glyph.eyeOff : Glyph.eye,
            label: _hidden ? RecapWords.showAmounts : RecapWords.hideAmounts,
            onTap: () => setState(() => _hidden = !_hidden),
          ),
        if (widget.page.nav.saveFile case final save?)
          HeaderButton(
            glyph: Glyph.download,
            label: RecapWords.savePicture,
            onTap: () => _savePicture(save),
          ),
      ],
    ],
  );

  /// A card as tall as its room, or taller and scrolled when it has more
  /// to tell than fits.
  Widget _page(int i, RecapStory story) => LayoutBuilder(
    builder: (context, box) => SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        Space.s5,
        Space.s2,
        Space.s5,
        Space.s2,
      ),
      child: RepaintBoundary(
        key: i == _at ? _picture : null,
        child: ColoredBox(
          color: AppColors.paper,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: box.maxHeight - Space.s2 * 2,
            ),
            child: _card(story),
          ),
        ),
      ),
    ),
  );

  Widget _card(RecapStory story) {
    final scope = RecapScope(
      widget.reads,
      widget.looks,
      hidden: _allHidden || _hidden,
    );
    final month = widget.month;
    return switch (story) {
      SavedStory() => SavedCard(scope: scope, month: month, story: story),
      MostStory() => MostCard(scope: scope, month: month, story: story),
      VisitsStory() => VisitsCard(scope: scope, month: month, story: story),
      VersusStory() => VersusCard(scope: scope, month: month, story: story),
      GoalsStory() => GoalsCard(scope: scope, month: month, story: story),
    };
  }

  static String _titleOf(RecapStory story) => switch (story) {
    SavedStory() => RecapWords.saved,
    MostStory() => RecapWords.most,
    VisitsStory() => RecapWords.often,
    VersusStory() => RecapWords.versus,
    GoalsStory() => RecapWords.goals,
  };
}

/// Which card is shown, as a row of short lines, between the arrows that
/// turn to the one before and the next: every swipe has a button too.
class _Turner extends StatelessWidget {
  const _Turner({required this.at, required this.of, required this.onTurn});

  final int at;
  final int of;
  final ValueChanged<int> onTurn;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      IconButton(
        tooltip: RecapWords.previousCard,
        onPressed: at > 0 ? () => onTurn(at - 1) : null,
        icon: const GlyphIcon(Glyph.back),
      ),
      Expanded(
        child: Semantics(
          container: true,
          liveRegion: true,
          label: RecapWords.place(at + 1, of),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 0; i < of; i++)
                Container(
                  width: Space.s6,
                  height: Space.s1,
                  margin: const EdgeInsets.symmetric(horizontal: Space.half),
                  decoration: BoxDecoration(
                    color: i == at
                        ? solidFill(AppColors.accent)
                        : pastMarkOf(AppColors.accent),
                    borderRadius: BorderRadius.circular(Radii.extraSmall),
                  ),
                ),
            ],
          ),
        ),
      ),
      IconButton(
        tooltip: RecapWords.nextCard,
        onPressed: at < of - 1 ? () => onTurn(at + 1) : null,
        icon: const GlyphIcon(Glyph.next),
      ),
    ],
  );
}
