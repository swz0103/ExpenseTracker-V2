import 'package:design/design_system.dart';
import 'package:design/display/date.dart';
import 'package:design/glyphs.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

import '../core/ledger/ledger.dart';
import '../core/messages/review_messages.dart';
import '../core/navigation/nav.dart';
import '../core/widgets/entry_tile.dart';
import '../features/categories/ui/categories_page.dart' show addCategory;
import '../features/entries/forms/composer.dart';
import 'composer_editors.dart';
import 'review_list.dart';

/// 待檢查紀錄, assembled here as it shows records of every
/// kind and opens them in 記一筆: the records an older version left in a shape
/// the app no longer writes, each with what is wrong in plain words and
/// what to do; a tap opens it in 記一筆 with that said below the form.
/// Put right, a record leaves the list. After them, the categories the
/// book no longer has but records are under, each once; a tap makes it
/// again. Below, the records the app put right by itself lately, to check.
class ReviewPage extends StatelessWidget {
  const ReviewPage({super.key, required this.ledger, required this.nav});

  final Ledger ledger;
  final Nav nav;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: ledger.watch(ReviewList.reads),
    builder: (context, _) {
      final list = ReviewList.of(ledger);
      return HeadedList(
        padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s6),
        header: CenterHeader(ReviewMessages.title, onBack: nav.back),
        children: [
          const Padding(
            padding: EdgeInsets.only(bottom: Space.s2),
            child: Text(ReviewMessages.intro, style: mutedSmall),
          ),
          if (list.isEmpty)
            const EmptyState(
              glyph: Glyph.records,
              color: AppColors.positive,
              message: ReviewMessages.none,
            ),
          if (list.toFix.isNotEmpty || list.loose.isNotEmpty) ...[
            RuleHead(
              '${ReviewMessages.toFixHead}（${ReviewMessages.countPill(list.toFix.length + list.loose.length)}）',
            ),
            for (final item in list.toFix)
              _item(
                context,
                item,
                onSeen: item.canBeSeen ? () => _see(item.fixes) : null,
              ),
            for (final c in list.loose)
              LooseCategoryCard(
                category: c,
                onTap: () => addCategory(
                  context,
                  ledger,
                  income: c.income,
                  name: c.name,
                ),
              ),
          ],
          if (list.autoFixed.isNotEmpty) ...[
            RuleHead(
              '${ReviewMessages.autoFixedHead}（${ReviewMessages.countPill(list.autoFixed.length)}）',
              trailing: list.toCheck == 0
                  ? null
                  : SmallLink(
                      ReviewMessages.seen,
                      () => _see(list.autoFixedToSee),
                      key: Keys.reviewSeenAll,
                    ),
            ),
            const Padding(
              padding: EdgeInsets.only(bottom: Space.s2),
              child: Text(ReviewMessages.autoFixedIntro, style: mutedSmall),
            ),
            for (final item in list.autoFixed) _item(context, item),
          ],
        ],
      );
    },
  );

  Widget _item(BuildContext context, ReviewItem item, {VoidCallback? onSeen}) =>
      ReviewCard(
        ledger: ledger,
        item: item,
        onOpen: () => _open(context, item),
        onSeen: onSeen,
      );

  /// Keeps [fixes] seen: their records shown muted, and no longer
  /// counted in 更多.
  void _see(List<AutoFix> fixes) => ledger.settingsCommands.markSeen(fixes);

  /// Opens [item]'s record in 記一筆, what is wrong said below the form.
  Future<void> _open(BuildContext context, ReviewItem item) async {
    final broker = ledger.settings.broker;
    await openComposer(
      context,
      ledger,
      editors: composerEditors,
      entry: item.entry,
      brokerDiscount: broker.discount,
      brokerMinimums: broker.minimums,
      note: ReviewMessages.formNote(item.problem, item.action),
    );
  }
}

/// One record of 待檢查紀錄: its day and accounts, the record as the lists
/// show it, what is wrong and what to do; muted once the person said
/// 看過了 of it, with 看過了 beside what to do while [onSeen] is
/// given.
class ReviewCard extends StatelessWidget {
  const ReviewCard({
    super.key,
    required this.ledger,
    required this.item,
    required this.onOpen,
    this.onSeen,
  });

  final Ledger ledger;
  final ReviewItem item;
  final VoidCallback onOpen;

  /// Says 看過了 of the record; none where it cannot be said of it alone.
  final VoidCallback? onSeen;

  @override
  Widget build(BuildContext context) {
    final e = item.entry;
    final seen = item.seen;
    final to = e.to;
    final accounts = [
      ledger.account(e.account).name,
      if (to != null && to.isNotEmpty) ledger.account(to).name,
    ].join(' → ');
    return Padding(
      key: Keys.review(e.id),
      padding: const EdgeInsets.only(bottom: Space.s2),
      child: GroupBox(
        padding: const EdgeInsets.fromLTRB(
          Space.s3,
          Space.s2,
          Space.s3,
          Space.s3,
        ),
        onTap: onOpen,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('${formatYMd(e.date)} · $accounts', style: mutedSmall),
            ExcludeSemantics(
              child: IgnorePointer(
                child: Opacity(
                  opacity: seen ? setAsideOpacity : 1,
                  child: EntryTile(
                    ledger: ledger,
                    entry: e,
                    divider: false,
                    onTap: onOpen,
                  ),
                ),
              ),
            ),
            Text(item.problem, style: seen ? mutedText : null),
            const SizedBox(height: Space.s1),
            Row(
              children: [
                Expanded(
                  child: Text(
                    '→ ${item.action}',
                    style: seen
                        ? _actionStyle.copyWith(color: AppColors.muted)
                        : _actionStyle,
                  ),
                ),
                if (onSeen case final see?)
                  SmallLink(
                    ReviewMessages.seen,
                    see,
                    key: Keys.reviewSeen(e.id),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// A category the book no longer has, as [ReviewPage] lists it: its name,
/// what of the book is under it, what is wrong and what to do.
class LooseCategoryCard extends StatelessWidget {
  const LooseCategoryCard({
    super.key,
    required this.category,
    required this.onTap,
  });

  final LooseCategory category;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    key: Keys.review('category:${category.name}'),
    padding: const EdgeInsets.only(bottom: Space.s2),
    child: GroupBox(
      padding: const EdgeInsets.all(Space.s3),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            ReviewMessages.looseTitle(category),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          Text(ReviewMessages.looseUses(category), style: mutedSmall),
          const SizedBox(height: Space.s2),
          const Text(ReviewMessages.looseProblem),
          const SizedBox(height: Space.s1),
          const Text('→ ${ReviewMessages.looseAction}', style: _actionStyle),
        ],
      ),
    ),
  );
}

/// What to do about a record listed.
const _actionStyle = TextStyle(
  fontSize: TextSize.small,
  fontWeight: FontWeight.w700,
  color: AppColors.accent,
);

/// 更多's way to 待檢查紀錄, shown only while it lists any: its name, a
/// line on why to look and, in red, how many records need the person
/// ([count]). With none to count, the line says how many records
/// put right by themselves are yet to be checked ([toCheck]), or that all
/// were looked at, and nothing is red.
class ReviewEntry extends StatelessWidget {
  const ReviewEntry({
    super.key,
    required this.count,
    required this.toCheck,
    required this.onTap,
  });

  final int count;
  final int toCheck;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final counted = count > 0;
    return Padding(
      key: Keys.tool(ReviewMessages.title),
      padding: const EdgeInsets.only(top: Space.s3),
      child: GroupBox(
        onTap: onTap,
        padding: const EdgeInsets.all(Space.s3),
        child: Row(
          children: [
            SquareIcon(
              Glyph.records,
              counted ? AppColors.negative : AppColors.muted,
            ),
            const SizedBox(width: Space.s3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    ReviewMessages.title,
                    style: TextStyle(fontWeight: FontWeight.w700),
                  ),
                  Text(switch ((count, toCheck)) {
                    (> 0, _) => ReviewMessages.moreDetail(count),
                    (_, > 0) => ReviewMessages.moreToCheck(toCheck),
                    _ => ReviewMessages.moreAllSeen,
                  }, style: mutedSmall),
                ],
              ),
            ),
            if (counted)
              Pill(ReviewMessages.countPill(count), color: AppColors.negative),
          ],
        ),
      ),
    );
  }
}
