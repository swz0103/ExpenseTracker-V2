import 'package:flutter/material.dart';

import '../keys.dart';

import '../sizes.dart';
import '../words/progress_words.dart';
import '../display/amount.dart';
import '../glyphs.dart';
import '../theme.dart';
import '../components.dart';
import '../shape.dart';
import '../spacing.dart';

// The grey board of rows, the ⋯ menu and what a page shows when empty.

/// The grey board of rows, as on a quote board: each row an icon, a name
/// with one line under it, and a figure on the right, thin rules between.
class QuoteBoard extends StatelessWidget {
  const QuoteBoard(this.rows, {super.key});

  final List<Widget> rows;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: AppColors.group,
        borderRadius: BorderRadius.circular(Radii.largeIncreased),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          children: [
            for (final (i, row) in rows.indexed) ...[
              if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16),
              row,
            ],
          ],
        ),
      ),
    );
  }
}

/// One row of a [QuoteBoard] drawn on its own slice of the board: the
/// [first] with the board's top corners, the [last] with its bottom ones,
/// a thin rule above each but the first. For a board as long as the book
/// is, built a row at a time as it comes on screen (a lazy `HeadedList`).
class QuoteSlice extends StatelessWidget {
  const QuoteSlice({
    super.key,
    required this.first,
    required this.last,
    required this.child,
  });

  final bool first;
  final bool last;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    const round = Radius.circular(Radii.largeIncreased);
    return Container(
      decoration: BoxDecoration(
        color: AppColors.group,
        borderRadius: BorderRadius.vertical(
          top: first ? round : Radius.zero,
          bottom: last ? round : Radius.zero,
        ),
      ),
      clipBehavior: first || last ? Clip.antiAlias : Clip.hardEdge,
      child: Material(
        type: MaterialType.transparency,
        child: first
            ? child
            : Column(
                children: [
                  const Divider(height: 1, indent: 16, endIndent: 16),
                  child,
                ],
              ),
      ),
    );
  }
}

/// One row of a [QuoteBoard].
class QuoteRow extends StatelessWidget {
  const QuoteRow({
    super.key,
    required this.title,
    this.lead,
    this.detail,
    this.spokenDetail,
    this.trailing,
    this.figureUnder = false,
    this.onTap,
  });

  final Widget? lead;
  final String title;
  final String? detail;

  /// What a screen reader says for [detail], when that is not as it is
  /// written: an amount in it with its direction in words rather than
  /// the sign, 金額已隱藏 rather than dots ([readOut], [spokenAmount]).
  final String? spokenDetail;
  final Widget? trailing;

  /// Whether [trailing], a figure, goes under the words with large text:
  /// for a [detail] as wide as a day with its year, which a long figure
  /// beside it leaves no room to stand on one line.
  final bool figureUnder;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final under = figureUnder && largeText(context);
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        // On a narrow phone a second line, not a sentence cut short.
        OneLine(
          title,
          whole: true,
          style: const TextStyle(
            fontSize: TextSize.title,
            fontWeight: FontWeight.w700,
          ),
        ),
        if (detail != null)
          Padding(
            padding: const EdgeInsets.only(top: Space.half),
            child: OneLine(
              detail!,
              whole: true,
              style: mutedSmall,
              semanticsLabel: spokenDetail,
            ),
          ),
        if (under) ?trailing,
      ],
    );
    return InkWell(
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: Controls.field),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: Space.s4,
            vertical: Space.s3,
          ),
          child: Row(
            children: [
              if (lead != null) ...[lead!, const SizedBox(width: Space.s4)],
              Expanded(child: words),
              if (trailing != null && !under) ...[
                const SizedBox(width: Space.s2),
                trailing!,
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// A big figure on the right of a [QuoteRow].
class RowFigure extends StatelessWidget {
  const RowFigure(
    this.text, {
    super.key,
    this.color = AppColors.ink,
    this.spoken,
  });

  final String text;
  final Color color;

  /// What a screen reader says for an amount: its direction in words
  /// (`spokenAmount`), never the sign alone.
  final String? spoken;

  @override
  Widget build(BuildContext context) => Text(
    text,
    semanticsLabel: spoken,
    style: TextStyle(
      fontSize: TextSize.title,
      fontWeight: FontWeight.w800,
      color: color,
      fontFeatures: const [FontFeature.tabularFigures()],
    ),
  );
}

/// Opens the menu of a [DotsMenu] where [at] is, a point on the screen,
/// such as where a row was long pressed; runs the item picked.
Future<void> showDotsMenu(
  BuildContext context,
  Offset at,
  List<DotsItem> items,
) async {
  final overlay = Overlay.of(context).context.findRenderObject()! as RenderBox;
  final where = overlay.globalToLocal(at);
  final picked = await showMenu<int>(
    context: context,
    color: AppColors.white,
    elevation: 8,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(Radii.large),
    ),
    position: RelativeRect.fromRect(
      Rect.fromLTWH(where.dx, where.dy, 0, 0),
      Offset.zero & overlay.size,
    ),
    items: _menuItems(items),
  );
  if (picked != null) items[picked].onTap();
}

/// The choices of a [DotsMenu], one under another with a line between,
/// each its mark and its name.
List<PopupMenuEntry<int>> _menuItems(List<DotsItem> items) => [
  for (final (i, item) in items.indexed) ...[
    if (i > 0) const PopupMenuDivider(height: 1),
    PopupMenuItem<int>(
      key: Keys.menu(item.label),
      value: i,
      height: 52,
      child: Row(
        children: [
          GlyphIcon(
            item.glyph,
            size: 20,
            tinted: false,
            color: item.danger ? AppColors.danger : AppColors.ink,
          ),
          const SizedBox(width: Space.s4),
          Text(
            item.label,
            style: TextStyle(
              fontSize: TextSize.title,
              fontWeight: FontWeight.w700,
              color: item.danger ? AppColors.danger : AppColors.ink,
            ),
          ),
        ],
      ),
    ),
  ],
];

/// One choice of a [DotsMenu].
class DotsItem {
  const DotsItem(this.glyph, this.label, this.onTap, {this.danger = false});

  final Glyph glyph;
  final String label;
  final VoidCallback onTap;
  final bool danger;
}

/// The ⋯ in a card's corner, opening a small menu of what can be done to
/// it, the one that cannot be taken back in red at the end.
class DotsMenu extends StatelessWidget {
  const DotsMenu(
    this.items, {
    super.key,
    this.label = '更多選項',
    this.bare = false,
  });

  final List<DotsItem> items;
  final String label;

  /// Without the pale block, which is for a coloured card: in a page's
  /// header, beside buttons that have none.
  final bool bare;

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<int>(
      tooltip: label,
      color: AppColors.white,
      elevation: 8,
      position: PopupMenuPosition.under,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.large),
      ),
      onSelected: (i) => items[i].onTap(),
      itemBuilder: (context) => _menuItems(items),
      // Pressed anywhere in a 48 dp square; the pale block it shows is 40.
      child: SizedBox.square(
        dimension: Space.target,
        child: Center(
          child: Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              color: bare ? null : PressColors.mist,
              borderRadius: BorderRadius.circular(Radii.medium),
            ),
            alignment: Alignment.center,
            // Named itself: the menu's tooltip alone is not read as its name.
            child: Semantics(
              label: label,
              child: const GlyphIcon(
                Glyph.more,
                size: 22,
                color: AppColors.ink,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// What a page shows with nothing on it yet: a big pale icon in the
/// page's colour, one sentence, and a button when something can be added
/// from here.
class EmptyState extends StatelessWidget {
  const EmptyState({
    super.key,
    required Glyph this.glyph,
    required Color this.color,
    required this.message,
    this.action,
    this.onAction,
    this.actionKey,
  });

  /// One muted line where a section of a page has nothing yet, with no
  /// glyph and no button: 還沒有新的刷卡 under a card's 本期未出帳, a person
  /// with no records.
  const EmptyState.inline(this.message, {super.key})
    : glyph = null,
      color = null,
      action = null,
      onAction = null,
      actionKey = null;

  /// The button's key, for the page's tests.
  final Key? actionKey;

  final Glyph? glyph;
  final Color? color;
  final String message;
  final String? action;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final glyph = this.glyph;
    final color = this.color;
    if (glyph == null || color == null) {
      return Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Space.s1,
          vertical: Space.s2,
        ),
        child: Text(message, style: mutedSmall),
      );
    }
    final act = onAction;
    return Padding(
      padding: const EdgeInsets.symmetric(
        vertical: Space.s8,
        horizontal: Space.s3,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 96,
            height: 96,
            decoration: BoxDecoration(
              color: tintOf(color, 0.22),
              borderRadius: BorderRadius.circular(Radii.extraLarge),
            ),
            alignment: Alignment.center,
            child: GlyphIcon(
              glyph,
              size: 48,
              color: Color.lerp(tintOf(color, 0.22), color, 0.7),
            ),
          ),
          const SizedBox(height: Space.s4),
          Sentence(message, style: mutedBody),
          if (action != null && act != null) ...[
            const SizedBox(height: Space.s4),
            FilledButton(
              key: actionKey,
              onPressed: act,
              style: FilledButton.styleFrom(
                backgroundColor: solidFill(color),
                foregroundColor: solidInk(color),
                minimumSize: const Size(0, Controls.button),
                padding: const EdgeInsets.symmetric(horizontal: Space.s6),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(Radii.large),
                ),
                textStyle: appFont.copyWith(
                  fontSize: TextSize.title,
                  fontWeight: FontWeight.w800,
                ),
              ),
              child: Text(action!),
            ),
          ],
        ],
      ),
    );
  }
}

/// Something is on its way: the accent's spinner, read out as [label]
/// (載入中 unless told). The one way a page or the app's first frame
/// waits.
class LoadingState extends StatelessWidget {
  const LoadingState({super.key, this.label = ProgressWords.loading});

  final String label;

  @override
  Widget build(BuildContext context) => Center(
    child: SizedBox.square(
      dimension: IconTile.small,
      child: CircularProgressIndicator(
        strokeWidth: 3,
        color: AppColors.accent,
        backgroundColor: AppColors.accentTrack,
        semanticsLabel: label,
      ),
    ),
  );
}
