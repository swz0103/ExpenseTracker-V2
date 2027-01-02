import 'dart:async';

import 'package:design/sizes.dart';
import 'package:flutter/material.dart';

import 'package:design/findable.dart';

import 'package:core/constants/retention.dart';

import '../../../core/ledger/ledger.dart';

import 'package:design/display/amount.dart';
import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:design/design_system.dart';
import 'package:design/dialogs.dart' show confirm;

import '../../../core/messages/problem_messages.dart';
import '../../../core/messages/trash_messages.dart';
import '../../../core/widgets/entry_tile.dart';

import 'package:design/settings_colors.dart';

import '../../../core/diagnostics/error_log.dart';
import '../../../core/diagnostics/error_steps.dart';

import 'package:design/display/date.dart';
import 'package:design/spacing.dart';
import 'package:design/shape.dart';

/// 最近刪除: how many there are and how long they are kept, then each
/// deleted entry under the day it was for, with how many days it has
/// left and 放回.
class TrashSection extends StatelessWidget {
  const TrashSection({super.key, required this.ledger});

  final Ledger ledger;

  /// What search finds here: the page itself.
  static const topics = [TrashTopics.trash];

  /// Puts [trashed] back, first asking what stands in its way: an
  /// account closed since, or a refund's purchase deleted too; a refund
  /// whose purchase is gone for good is not put back.
  Future<void> _restore(BuildContext context, Trashed trashed) async {
    // Every question is worked out first and asked in turn; nothing is
    // changed until all are agreed.
    final holds = ledger.entryCommands.holdsOf(trashed);
    var reopen = false;
    var withOriginal = false;
    if (holds.any((h) => h is OriginalGone)) {
      showNote(context, originalGoneNote);
      return;
    }
    for (final hold in holds) {
      final question = restoreQuestion(hold);
      if (question == null) continue;
      final (title, action, body) = question;
      final ok = await confirm(context, title, action, body: body);
      if (!ok || !context.mounted) return;
      reopen = reopen || hold is ClosedAccounts;
      withOriginal = withOriginal || hold is OriginalInTrash;
    }
    try {
      if (ledger.entryCommands.restoreTrashed(
        trashed,
        reopen: reopen,
        withOriginal: withOriginal,
      )) {
        showNote(context, '已放回「${trashed.entry.title}」');
      }
    } on Object catch (error, stack) {
      ErrorLog.instance.record(ErrorSteps.trashRestore, error, stack);
      showNote(
        context,
        describeProblem(error, figures: !ledger.amounts.hidden),
      );
    }
  }

  @override
  Widget build(BuildContext context) =>
      Findable(topic: TrashTopics.trash, child: _page(context));

  Widget _page(BuildContext context) {
    final trash = ledger.trash;
    if (trash.all.isEmpty) {
      return const EmptyState(
        glyph: Glyph.trash,
        color: SettingsColors.trash,
        message: '沒有刪除的紀錄',
      );
    }
    // Grouped by the day each entry was for, latest day first.
    final days = groupByDay(
      [...trash.all]..sort((a, b) {
        final byDay = b.entry.date.compareTo(a.entry.date);
        // Within a day, the later written first.
        return byDay != 0 ? byDay : (b.order ?? 0).compareTo(a.order ?? 0);
      }),
      (t) => t.entry.date,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ColorCard(
          color: SettingsColors.trash,
          ground: AppColors.surface,
          child: Row(
            children: [
              const TintedIcon(
                Glyph.reset,
                SettingsColors.trash,
                size: IconTile.hero,
              ),
              const SizedBox(width: Space.s4),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    countOf(trash.all.length, CountUnit.entries),
                    style: const TextStyle(
                      fontSize: TextSize.figure,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                  Text(
                    '保留 ${countOf(trashRetentionDays, CountUnit.days)}',
                    style: mutedBody,
                  ),
                ],
              ),
            ],
          ),
        ),
        for (final MapEntry(key: day, value: group) in days.entries) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Space.s2,
              Space.s4,
              Space.s2,
              Space.s2,
            ),
            child: Text(
              '${formatMEd(day)} 記的',
              style: const TextStyle(
                fontSize: TextSize.body,
                fontWeight: FontWeight.w700,
                color: AppColors.muted,
              ),
            ),
          ),
          QuoteBoard([for (final t in group) _row(context, t)]),
        ],
      ],
    );
  }

  Widget _row(BuildContext context, Trashed t) {
    final e = t.entry;
    final (glyph, color) = entryMark(ledger, e);
    final left = ledger.trashDaysLeft(t);
    final account = ledger.account(e.account).name;
    final title = [
      e.title,
      if (e.merchant.isNotEmpty && e.merchant != e.title) e.merchant,
    ].join(' · ');
    final detail = [if (e.category.isNotEmpty) e.category, account].join(' · ');
    // On two lines: beside both the amount and 放回, a name had no room at
    // all on a small phone at 130%, and the days left were cut on any.
    return Padding(
      padding: const EdgeInsets.all(Space.s3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SquareIcon(glyph, color, size: IconTile.medium),
          const SizedBox(width: Space.s3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // The amount goes under a name that leaves it no room.
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: Space.s2,
                  children: [
                    OneLine(
                      title,
                      style: const TextStyle(
                        fontSize: TextSize.title,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      child: EntryFigure(ledger, e),
                    ),
                  ],
                ),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          OneLine(detail, style: mutedSmall),
                          // By the time that passed, not the day the clock
                          // says.
                          OneLine(
                            '還剩 ${countOf(left, CountUnit.days)}',
                            style: mutedSmall,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: Space.s2),
                    _putBack(context, t, title),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _putBack(BuildContext context, Trashed t, String title) =>
      FilledButton(
        onPressed: () => unawaited(_restore(context, t)),
        style: solidButton(
          AppColors.selected,
          ink: AppColors.accent,
          minimumSize: Size(Controls.wordWidth, Controls.button),
          radius: Radii.large,
          padding: const EdgeInsets.symmetric(horizontal: Space.s4),
        ),
        child: Text(
          '放回',
          semanticsLabel: putBackNamed(title),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      );
}
