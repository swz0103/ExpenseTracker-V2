import 'package:flutter/material.dart';

import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:design/settings_colors.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';

import '../../../../core/ledger/ledger.dart';
import '../../../../core/messages/start_messages.dart';
import '../../model/overview_settings.dart';
import '../../model/start_items.dart';

/// 開始使用 · N/4 (N2, 2026-12-20), the last thing on 首頁: what a new book
/// is set up with, each ticked once done and else with a button that goes
/// to it. It goes by itself once all are done, once the book is no longer
/// new, and for good with the cross.
class StartSection extends StatelessWidget {
  const StartSection({
    super.key,
    required this.changes,
    required this.settings,
    required this.entries,
    required this.accounts,
    required this.budgets,
    required this.today,
    required this.backupOn,
    required this.onStart,
  });

  /// The changes of the book and of the backups, to follow.
  final Listenable changes;

  /// Where the card being closed is kept.
  final OverviewSettings settings;

  final EntryReader entries;
  final AccountReader accounts;
  final BudgetReader budgets;
  final DateTime Function() today;

  /// Whether a backup is on; null while it cannot be told ([startItems]).
  final bool? Function() backupOn;

  /// Goes to where an item is done.
  final ValueChanged<StartItem> onStart;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      changes,
      settings.watch(const {OverviewTopic.startCard}),
    ]),
    builder: (context, _) {
      if (settings.startCardClosed || !isNewBook(entries, today())) {
        return const SizedBox.shrink();
      }
      final items = startItems(
        entries: entries,
        accounts: accounts,
        budgets: budgets,
        backupOn: backupOn(),
      );
      final done = items.values.where((done) => done).length;
      if (done == items.length) return const SizedBox.shrink();
      return Padding(
        padding: const EdgeInsets.only(top: Space.s6),
        child: GroupBox(
          padding: const EdgeInsets.fromLTRB(
            Space.s4,
            Space.s2,
            Space.s4,
            Space.s3,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _heading(done, items.length),
              for (final MapEntry(key: item, value: done) in items.entries)
                _StartRow(
                  item,
                  key: ValueKey(item),
                  done: done,
                  onStart: () => onStart(item),
                ),
            ],
          ),
        ),
      );
    },
  );

  Widget _heading(int done, int total) => Row(
    children: [
      Expanded(
        child: Semantics(
          header: true,
          child: OneLine(
            StartWords.heading(done, total),
            semanticsLabel: StartWords.headingSpoken(done, total),
            style: const TextStyle(
              fontSize: TextSize.title,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
      IconButton(
        tooltip: StartWords.close,
        icon: const GlyphIcon(Glyph.close, size: 18),
        onPressed: () => settings.update(startCardClosed: true),
      ),
    ],
  );
}

/// One thing to set up: done, a tick and its name in grey; else its mark,
/// its name and the button that goes to it, which goes under the name when
/// the text is large.
class _StartRow extends StatelessWidget {
  const _StartRow(
    this.item, {
    super.key,
    required this.done,
    required this.onStart,
  });

  final StartItem item;
  final bool done;
  final VoidCallback onStart;

  (Glyph, Color) get _look => switch (item) {
    StartItem.entry => (Glyph.edit, AppColors.accent),
    StartItem.accounts => (Glyph.wallet, SettingsColors.folder),
    StartItem.backup => (Glyph.safe, SettingsColors.backup),
    StartItem.budget => (Glyph.budget, SettingsColors.budget),
  };

  @override
  Widget build(BuildContext context) {
    final (glyph, color) = _look;
    final name = OneLine(
      item.label,
      semanticsLabel: done ? StartWords.doneSpoken(item.label) : null,
      style: TextStyle(
        fontSize: TextSize.body,
        fontWeight: FontWeight.w700,
        color: done ? AppColors.muted : AppColors.ink,
      ),
    );
    // One under the other when the text is large, with room above the
    // name, as the button has it within its 48 dp.
    final under = !done && largeText(context);
    // Each row read apart from the others, its name then its button.
    return Semantics(
      container: true,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: Controls.row),
        child: Row(
          children: [
            done
                ? const RoundIcon(
                    Glyph.check,
                    AppColors.accent,
                    size: IconTile.small,
                    filled: true,
                  )
                : RoundIcon(glyph, color, size: IconTile.small),
            const SizedBox(width: Space.s3),
            Expanded(
              child: under
                  ? Padding(
                      padding: const EdgeInsets.only(top: Space.s2),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [name, _button()],
                      ),
                    )
                  : name,
            ),
            if (!done && !under) ...[
              const SizedBox(width: Space.s2),
              _button(),
            ],
          ],
        ),
      ),
    );
  }

  Widget _button() => TextButton(
    onPressed: onStart,
    style: wordButton(
      AppColors.accent,
      fill: AppColors.selected,
      minimumSize: const Size(Controls.wordWidth, Controls.button),
      padding: const EdgeInsets.symmetric(horizontal: Space.s3),
    ),
    child: Text(
      item.action,
      style: const TextStyle(
        fontSize: TextSize.small,
        fontWeight: FontWeight.w800,
      ),
    ),
  );
}
