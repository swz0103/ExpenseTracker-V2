import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:design/haptics.dart';
import 'package:design/motion.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/words/words.dart';
import 'package:flutter/material.dart';

import '../core/messages/shell_messages.dart';

/// The four pages the bar at the bottom goes to.
enum HomeTab { overview, ledger, accounts, more }

/// The bar at the bottom: the four [HomeTab]s, with 記一筆 in the middle.
class BottomBar extends StatelessWidget {
  const BottomBar({
    super.key,
    required this.tab,
    required this.onTab,
    required this.onRecord,
    this.recordKey,
    this.moreKey,
  });

  final HomeTab tab;
  final ValueChanged<HomeTab> onTab;
  final VoidCallback onRecord;

  /// The 記一筆 button and the 更多 tab, for the tour to find.
  final GlobalKey? recordKey;
  final GlobalKey? moreKey;

  static const _items = [
    (HomeTab.overview, Glyph.overview, ShellWords.overview),
    (HomeTab.ledger, Glyph.records, Words.records),
    (HomeTab.accounts, Glyph.wallet, Words.account),
    (HomeTab.more, Glyph.other, ShellWords.more),
  ];

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        color: AppColors.panel,
        border: Border(top: rowRule),
      ),
      child: SafeArea(
        top: false,
        child: SizedBox(
          // Taller as its icons grow with the phone's text.
          height: 56 * (1 + (iconGrowth(context) - 1) / 2),
          child: Row(
            children: [
              for (final (i, (item, icon, label)) in _items.indexed) ...[
                if (i == 2) Expanded(child: Center(child: _record())),
                Expanded(child: _tabButton(context, item, icon, label)),
              ],
            ],
          ),
        ),
      ),
    );
  }

  /// 記一筆: the round accent button in the middle of the bar.
  Widget _record() => Tooltip(
    message: Words.record,
    child: Pressable(
      depth: 0.9,
      child: DecoratedBox(
        decoration: const BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: AppColors.accentGlow,
              blurRadius: 12,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Material(
          color: solidFill(AppColors.accent),
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: () {
              Haptics.light();
              onRecord();
            },
            child: SizedBox(
              key: recordKey,
              width: Space.target,
              height: Space.target,
              child: Center(
                child: GlyphIcon(
                  Glyph.add,
                  color: solidInk(AppColors.accent),
                  weight: 2,
                ),
              ),
            ),
          ),
        ),
      ),
    ),
  );

  /// The tab for [item], a tap going to it.
  Widget _tabButton(
    BuildContext context,
    HomeTab item,
    Glyph icon,
    String label,
  ) => InkResponse(
    key: Keys.tab(label),
    onTap: () => onTab(item),
    highlightColor: Colors.transparent,
    hoverColor: Colors.transparent,
    child: Center(
      child: KeyedSubtree(
        key: item == HomeTab.more ? moreKey : null,
        child: _tabMark(context, icon, label, chosen: item == tab),
      ),
    ),
  );

  /// A tab's icon over its name, the chosen one larger and in the accent.
  Widget _tabMark(
    BuildContext context,
    Glyph icon,
    String label, {
    required bool chosen,
  }) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      AnimatedScale(
        scale: chosen ? 1.12 : 1,
        duration: Motion.of(context, Motion.short4),
        curve: Curves.easeOutBack,
        child: GlyphIcon(
          icon,
          color: chosen ? AppColors.accent : AppColors.muted,
          tinted: chosen,
        ),
      ),
      const SizedBox(height: Space.half),
      Text(
        label,
        style: TextStyle(
          fontSize: TextSize.caption,
          color: chosen ? AppColors.accent : AppColors.muted,
          fontWeight: chosen ? FontWeight.w700 : FontWeight.w400,
        ),
      ),
    ],
  );
}
