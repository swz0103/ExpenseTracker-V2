import 'package:design/design_system.dart';
import 'package:design/display/amount.dart';
import 'package:design/display/date.dart';
import 'package:design/display/shown.dart';
import 'package:design/glyphs.dart';
import 'package:design/shape.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/words/progress_words.dart';
import 'package:design/words/status_words.dart';
import 'package:design/words/words.dart';
import 'package:flutter/material.dart';
import 'package:ledger_entries/model.dart';
import 'package:shell/book.dart';

import '../calc/card_summary.dart';
import '../model/card_book.dart';
import '../model/words.dart';
import 'cards_looks.dart';

/// A credit card: the last statement and when it is due, with 繳卡款;
/// what has been spent since, the credit left, purchases paid in
/// instalments and the card's closing and payment days. Every sum comes
/// from [CardSummary]; the page only shows them and passes on the taps.
class CardPage extends StatelessWidget {
  const CardPage({
    super.key,
    required this.page,
    required this.book,
    required this.looks,
    required this.accountId,
  });

  /// The page's book, its changes and its frame.
  final PageContext page;

  /// What the page reads of the book.
  final CardBook book;
  final CardsLooks looks;
  final String accountId;

  ShellNav get nav => page.nav;

  String _money(int value) => Shown(page.book.amountsHidden).money(value);

  /// Lets the person move the next close by up to a week, as banks do
  /// around holidays, and only between the closes before and after it
  /// (review 96 #2): the days the book allows, from today on. A close
  /// moved to a day gone would close the statement at once, purchases
  /// already made sliding to the next (review 104 #6). The day marked is
  /// the one the bank schedules: for a statement joined across a change
  /// of days, its close on the new days.
  Future<void> _moveClose(BuildContext context, CardSummary card) async {
    final scheduled = card.scheduledClose;
    final range = book.closeMoveRange(card.card, scheduled);
    final today = page.book.today;
    final (earliest, latest) = switch (range) {
      (final first, final last) when !last.isBefore(today) => (
        first.isBefore(today) ? today : first,
        last,
      ),
      _ => (card.nextClose, card.nextClose),
    };
    final picked = await looks.pickDate(
      context,
      title: CardWords.moveCloseTitle,
      selected: card.nextClose,
      earliest: earliest,
      latest: latest,
      marked: {book.scheduledDay(card.card, scheduled)},
    );
    if (picked == null || !context.mounted) return;
    // A day the card cannot close on is said as the ledger refuses it.
    looks.refusalShown(
      context,
      () => book.moveClose(card.card.id, scheduled, picked),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      // The card, its statements and charges, their categories' icons.
      listenable: page.book.watch(const {
        BookTopic.entries,
        BookTopic.accounts,
        BookTopic.categories,
      }),
      builder: (context, _) {
        // Gone by another way, such as a restore: nothing to show.
        if (!book.contains(accountId)) {
          WidgetsBinding.instance.addPostFrameCallback((_) => nav.back());
          return const SizedBox.shrink();
        }
        final card = CardSummary.of(
          book.account(accountId),
          book: book,
          today: page.book.today,
        );
        return HeadedList(
          padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s4),
          header: CenterHeader(
            card.card.name,
            onBack: nav.back,
            actions: [
              TextButton(
                onPressed: () async {
                  final gone = await looks.editAccount(
                    context,
                    page.book,
                    card.card.id,
                  );
                  // Deleted or archived: back to the accounts.
                  if (gone) nav.back();
                },
                style: wordButton(AppColors.accent),
                child: const Text(Words.edit),
              ),
            ],
          ),
          children: [
            _statement(card),
            _actions(context, card),
            _figures(card),
            Padding(
              padding: const EdgeInsets.only(top: Space.s2),
              child: FigureCard(
                key: Keys.moveClose,
                color: Palette.violet,
                icon: Glyph.calendar,
                label: CardWords.nextClose,
                value: _day(card.nextClose),
                sub: CardWords.moveCloseHint,
                trailing: const GlyphIcon(Glyph.edit, size: 16),
                onTap: () => _moveClose(context, card),
              ),
            ),
            _extras(card),
            if (card.plans.isNotEmpty) ..._plans(card),
            ..._unbilled(card),
            const SectionTitle(Words.settings),
            _settings(card),
          ],
        );
      },
    );
  }

  /// The last statement, what is owed on it and 繳卡款.
  Widget _statement(CardSummary card) {
    final owed = card.owed;
    final payment = card.payment;
    return HeroFigure(
      icon: Glyph.card,
      label: CardWords.statement(_day(card.start), _day(card.end)),
      trailing: Pill(owed == 0 ? StatusWords.paid : StatusWords.billed),
      value: _money(owed),
      valueColor: owed > 0 ? AppColors.negative : AppColors.positive,
      sub: looks.billWords(
        card.billStatus,
        postponed: postponedTo(card.due, card.payBy),
      ),
      child: payment == null
          ? null
          : Padding(
              padding: const EdgeInsets.only(top: Space.s3),
              child: FilledButton(
                onPressed: () =>
                    nav.compose(type: EntryType.transfer, draft: payment),
                style: solidButton(
                  AppColors.accent,
                  minimumSize: Size.fromHeight(Space.target),
                  radius: Radii.medium,
                ),
                child: const Text(CardWords.pay),
              ),
            ),
    );
  }

  /// The same actions as every account's page, under its figure.
  Widget _actions(BuildContext context, CardSummary card) => Padding(
    padding: const EdgeInsets.only(top: Space.s2),
    child: Row(
      children: [
        Expanded(
          child: looks.action(
            icon: Glyph.add,
            label: Words.record,
            onTap: () =>
                nav.compose(type: EntryType.expense, draft: card.spending),
          ),
        ),
        // 對帳 needs NT$: another currency would need a rate.
        if (!card.card.foreign) ...[
          const SizedBox(width: Space.s2),
          Expanded(
            child: looks.action(
              icon: Glyph.calculator,
              label: Words.reconcile,
              onTap: () => page.edits.reconcile(context, card.card.id),
            ),
          ),
        ],
      ],
    ),
  );

  /// What has been spent since the close, and the credit left.
  Widget _figures(CardSummary card) {
    final limit = card.limit;
    final available = card.available;
    final used = card.usedShare;
    final spent = _money(card.spentSince);
    final left = available == null ? '—' : _money(available);
    return CardRow(fit: FigureCard.fitOf([spent, left]), [
      FigureCard(
        color: Palette.orange,
        icon: Glyph.calendar,
        label: CardWords.unbilled,
        value: spent,
        sub: CardWords.dayOf(
          card.daysGone,
          countOf(card.cycleDays, CountUnit.days),
        ),
        child: Padding(
          padding: const EdgeInsets.only(top: Space.s2),
          child: LinearProgressIndicator(
            value: card.cycleDays == 0 ? 0 : card.daysGone / card.cycleDays,
            // Read as words and a percent, not a bare number first.
            semanticsLabel: ProgressWords.cycleGone,
            semanticsValue: wholePercent(card.daysGone, card.cycleDays),
            minHeight: 6,
            borderRadius: BorderRadius.circular(Radii.extraSmall),
            color: markOf(AppColors.accent),
            backgroundColor: AppColors.accentTrack,
          ),
        ),
      ),
      FigureCard(
        color: Palette.teal,
        icon: Glyph.budget,
        label: CardWords.available,
        value: left,
        sub: limit == null
            ? CardWords.noLimit
            : card.pending == 0
            ? CardWords.limit(
                Shown(page.book.amountsHidden).orDots(shortAmount(limit)),
              )
            : CardWords.withPending(_money(card.pending)),
        // How much of the limit is taken, the instalments still to be
        // billed included.
        child: used == null
            ? null
            : Padding(
                padding: const EdgeInsets.only(top: Space.s2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    LinearProgressIndicator(
                      value: used,
                      semanticsLabel: ProgressWords.limitUsed,
                      semanticsValue: ratioWholePercent(used),
                      minHeight: 6,
                      borderRadius: BorderRadius.circular(Radii.extraSmall),
                      color: markOf(
                        card.nearLimit ? AppColors.negative : AppColors.accent,
                      ),
                      backgroundColor: AppColors.accentTrack,
                    ),
                    const SizedBox(height: Space.s1),
                    // A large book's share of a small limit (已用 355891%)
                    // never broken across lines (review 146 MED-2).
                    KeepFigures(
                      child: Text(
                        CardWords.used(card.usedPercent),
                        style: mutedSmall,
                      ),
                    ),
                  ],
                ),
              ),
      ),
    ]);
  }

  /// Cashback and fees this year, each with ＋ to record one.
  Widget _extras(CardSummary card) {
    final reward = _money(card.markedThisYear(EntryMark.reward));
    final fee = _money(card.markedThisYear(EntryMark.annualFee));
    return CardRow(fit: FigureCard.fitOf([reward, fee]), [
      FigureCard(
        color: AppColors.positive,
        icon: Glyph.sparkle,
        label: CardWords.rewardThisYear,
        value: reward,
        valueColor: AppColors.positive,
        sub: CardWords.sinceClose(
          _money(card.markedSinceClose(EntryMark.reward)),
        ),
        trailing: const GlyphIcon(Glyph.add, size: 16),
        onTap: () => nav.compose(
          type: EntryType.income,
          draft: card.extra(EntryType.income),
        ),
      ),
      FigureCard(
        color: AppColors.negative,
        icon: Glyph.ticket,
        label: CardWords.feeThisYear,
        value: fee,
        trailing: const GlyphIcon(Glyph.add, size: 16),
        onTap: () => nav.compose(
          type: EntryType.expense,
          draft: card.extra(EntryType.expense),
        ),
      ),
    ]);
  }

  /// The purchases still being paid in instalments.
  List<Widget> _plans(CardSummary card) => [
    SectionTitle(
      CardWords.plans,
      trailing: Text(
        countOf(card.plans.length, CountUnit.entries),
        style: mutedSmall,
      ),
    ),
    GroupBox(
      padding: const EdgeInsets.symmetric(
        horizontal: Space.s4,
        vertical: Space.s1,
      ),
      child: Column(
        children: [
          for (final e in card.plans)
            _plan(
              e,
              card.periodsBilled(e),
              card.nextBilled(e),
              card.unbilledOf(e),
            ),
        ],
      ),
    ),
  ];

  /// The entries since the close.
  List<Widget> _unbilled(CardSummary card) => [
    SectionTitle(
      CardWords.unbilled,
      trailing: Text(
        CardWords.from(_day(card.end.add(const Duration(days: 1)))),
        style: mutedSmall,
      ),
    ),
    if (card.unbilled.isEmpty)
      const EmptyState.inline(CardWords.noneSince)
    else
      GroupBox(
        // None: a row's 編輯 and 刪除 reach the card's edges.
        padding: EdgeInsets.zero,
        child: Column(
          children: [
            for (final e in card.unbilled)
              looks.entryRow(
                page.book,
                e,
                onOpen: nav.showEntry,
                divider: !identical(e, card.unbilled.last),
              ),
          ],
        ),
      ),
  ];

  /// The card's billing days and limit.
  Widget _settings(CardSummary card) {
    final limit = card.limit;
    return GroupBox(
      padding: const EdgeInsets.symmetric(
        horizontal: Space.s4,
        vertical: Space.s1,
      ),
      child: Column(
        children: [
          _setting(CardWords.closingDay, CardWords.monthly(card.closingDay)),
          const Divider(height: 1),
          _setting(CardWords.dueDay, CardWords.monthly(card.dueDay)),
          const Divider(height: 1),
          _setting(
            CardWords.creditLimit,
            limit == null ? CardWords.notSet : _money(limit),
          ),
        ],
      ),
    );
  }

  static String _day(DateTime day) => formatMd(day);

  /// An instalment purchase: [periods] of its periods billed, [next] what
  /// the next statement bills of it, and [left] still to bill.
  Widget _plan(Entry e, int periods, int next, int left) {
    final category = book.category(e.category);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.s2),
      child: Row(
        children: [
          RoundIcon(
            looks.glyphOf(category.icon),
            shownColor(Color(category.color)),
            size: IconTile.small,
          ),
          const SizedBox(width: Space.s2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        e.title,
                        style: const TextStyle(fontSize: TextSize.body),
                      ),
                    ),
                    Text(
                      CardWords.nextInstalment(_money(next)),
                      style: const TextStyle(
                        fontSize: TextSize.body,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: Space.s2),
                LinearProgressIndicator(
                  value: periods / e.installments,
                  semanticsLabel: ProgressWords.instalmentsPaid,
                  semanticsValue: wholePercent(periods, e.installments),
                  minHeight: 5,
                  borderRadius: BorderRadius.circular(Radii.extraSmall),
                  color: markOf(shownColor(Color(category.color))),
                  backgroundColor: AppColors.track,
                ),
                const SizedBox(height: Space.s1),
                Text(
                  CardWords.planLine(
                    periods,
                    countOf(e.installments, CountUnit.periods),
                    _money(left),
                  ),
                  style: mutedSmall,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _setting(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.s3),
      child: Row(
        children: [
          Text(label, style: const TextStyle(fontSize: TextSize.body)),
          const Spacer(),
          Text(
            value,
            style: const TextStyle(
              fontSize: TextSize.body,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
