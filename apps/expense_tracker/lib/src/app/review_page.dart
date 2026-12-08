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
import '../features/entries/forms/composer.dart';
import 'review_list.dart';

/// 待檢查紀錄 (D153, D124), assembled here as it shows records of every
/// kind and opens them in 記一筆: the records an older version left in a shape
/// the app no longer writes, each with what is wrong in plain words and
/// what to do; a tap opens it in 記一筆 with that said below the form.
/// Put right, a record leaves the list. Below, the records the app put
/// right by itself lately, to check.
class ReviewPage extends StatelessWidget {
  const ReviewPage({super.key, required this.ledger, required this.nav});

  final Ledger ledger;
  final Nav nav;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: ledger.watch(const {
      Topic.entries,
      Topic.accounts,
      Topic.categories,
    }),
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
          if (list.toFix.isNotEmpty) ...[
            RuleHead(
              '${ReviewMessages.toFixHead}（${ReviewMessages.countPill(list.toFix.length)}）',
            ),
            for (final item in list.toFix) _item(context, item),
          ],
          if (list.autoFixed.isNotEmpty) ...[
            RuleHead(
              '${ReviewMessages.autoFixedHead}（${ReviewMessages.countPill(list.autoFixed.length)}）',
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

  Widget _item(BuildContext context, ReviewItem item) => ReviewCard(
    ledger: ledger,
    item: item,
    onOpen: () => _open(context, item),
  );

  /// Opens [item]'s record in 記一筆, what is wrong said below the form.
  Future<void> _open(BuildContext context, ReviewItem item) async {
    final broker = ledger.settings.broker;
    await openComposer(
      context,
      ledger,
      entry: item.entry,
      brokerDiscount: broker.discount,
      brokerMinimums: broker.minimums,
      note: ReviewMessages.formNote(item.problem, item.action),
    );
  }
}

/// One record of 待檢查紀錄: its day and accounts, the record as the lists
/// show it, what is wrong and what to do.
class ReviewCard extends StatelessWidget {
  const ReviewCard({
    super.key,
    required this.ledger,
    required this.item,
    required this.onOpen,
  });

  final Ledger ledger;
  final ReviewItem item;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final e = item.entry;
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
                child: EntryTile(
                  ledger: ledger,
                  entry: e,
                  divider: false,
                  onTap: onOpen,
                ),
              ),
            ),
            Text(item.problem),
            const SizedBox(height: Space.s1),
            Text(
              '→ ${item.action}',
              style: const TextStyle(
                fontSize: TextSize.small,
                fontWeight: FontWeight.w700,
                color: AppColors.accent,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 更多's way to 待檢查紀錄, shown only while it lists any: its name, how
/// many records and a line on why to look.
class ReviewEntry extends StatelessWidget {
  const ReviewEntry({super.key, required this.count, required this.onTap});

  final int count;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    key: Keys.tool(ReviewMessages.title),
    padding: const EdgeInsets.only(top: Space.s3),
    child: GroupBox(
      onTap: onTap,
      padding: const EdgeInsets.all(Space.s3),
      child: Row(
        children: [
          const SquareIcon(Glyph.records, AppColors.negative),
          const SizedBox(width: Space.s3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  ReviewMessages.title,
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(ReviewMessages.moreDetail(count), style: mutedSmall),
              ],
            ),
          ),
          Pill(ReviewMessages.countPill(count), color: AppColors.negative),
        ],
      ),
    ),
  );
}
