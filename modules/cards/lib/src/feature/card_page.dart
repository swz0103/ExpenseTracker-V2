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
import 'package:domain/credit_cards.dart' show BillOverdue;
import 'package:ledger_entries/model.dart';
import 'package:shell/book.dart';

import '../calc/card_summary.dart';
import '../model/card_book.dart';
import '../model/words.dart';
import 'card_timeline.dart';
import 'cards_looks.dart';

/// A credit card: what the last statement asks and when it is due or, once
/// that is paid, what the one under way comes to so far and when it closes;
/// today on the line of its days; what has been spent since, the credit left
/// and the year's cashback; 繳卡款, purchases paid in instalments, the
/// entries not billed yet and the card's closing and payment days. Every sum comes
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
  String _spoken(int value) =>
      Shown(page.book.amountsHidden).spoken(value, sense: AmountSense.plain);

  /// Lets the person move the next close by up to a week, as banks do
  /// around holidays, and only between the closes before and after it:
  /// the days the book allows, from today on. A close
  /// moved to a day gone would close the statement at once, purchases
  /// already made sliding to the next. The day marked is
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
            CardTimeline(
              card: card,
              color: _color(card),
              onMoveClose: () => _moveClose(context, card),
            ),
            _figures(card),
            _actions(context, card),
            if (card.plans.isNotEmpty) ..._plans(card),
            ..._unbilled(card),
            const SectionTitle(Words.settings),
            _settings(card),
          ],
        );
      },
    );
  }

  /// The card's colour, as its card on 帳戶 is drawn.
  Color _color(CardSummary card) => switch (card.card.color) {
    final argb? => shownColor(Color(argb)),
    null => AppColors.card,
  };

  /// What the last statement still asks, in the middle of the page: over
  /// what days, how much, and when it is due. Paid, it gives way to the
  /// one under way: a 0 there read as if nothing had been spent.
  Widget _statement(CardSummary card) {
    final settled = card.settled;
    final amount = settled ? card.notBilled : card.owed;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.s2),
      child: Column(
        children: [
          OneLine(
            settled
                ? CardWords.underWay(_day(card.nextStart), _day(card.nextClose))
                : CardWords.statement(_day(card.start), _day(card.end)),
            alignment: Alignment.center,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: TextSize.small,
              fontWeight: FontWeight.w700,
              color: deepOf(_color(card)),
            ),
          ),
          OneLine(
            _money(amount),
            alignment: Alignment.center,
            textAlign: TextAlign.center,
            semanticsLabel: _spoken(amount),
            style: TextStyle(
              fontSize: TextSize.big,
              fontWeight: FontWeight.w800,
              height: 1.15,
              color: settled ? AppColors.ink : AppColors.negative,
            ),
          ),
          const SizedBox(height: Space.s2),
          _bill(card),
        ],
      ),
    );
  }

  /// 10/15 繳款 · 還有 11 天, 今天繳款, 已逾期 2 天 or, paid, 11/20 結帳 ·
  /// 還有 26 天, on a tint of how it stands.
  Widget _bill(CardSummary card) {
    final color = switch (card.billStatus) {
      BillOverdue() => AppColors.negative,
      _ => _color(card),
    };
    return DecoratedBox(
      decoration: BoxDecoration(
        color: tintOf(color, 0.3),
        borderRadius: BorderRadius.circular(Radii.small),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: Space.s2,
          vertical: Space.half,
        ),
        child: KeepFigures(
          textAlign: TextAlign.center,
          child: Text(
            card.settled
                ? _closes(card)
                : looks.billWords(
                    card.billStatus,
                    postponed: postponedTo(card.due, card.payBy),
                  ),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: TextSize.small,
              fontWeight: FontWeight.w600,
              color: deepOf(color),
            ),
          ),
        ),
      ),
    );
  }

  /// 11/20 結帳 · 還有 26 天, or 今天結帳.
  static String _closes(CardSummary card) {
    final days = card.cycleDays - card.daysGone;
    return CardWords.closes(
      _day(card.nextClose),
      days > 0 ? countOf(days, CountUnit.days) : null,
    );
  }

  /// 繳卡款 while something is owed, 記一筆 and 對帳.
  Widget _actions(BuildContext context, CardSummary card) {
    final payment = card.payment;
    final actions = [
      if (payment != null)
        looks.action(
          icon: Glyph.card,
          label: CardWords.pay,
          solid: true,
          onTap: () => nav.compose(type: EntryType.transfer, draft: payment),
        ),
      looks.action(
        icon: Glyph.add,
        label: Words.record,
        solid: false,
        onTap: () => nav.compose(type: EntryType.expense, draft: card.spending),
      ),
      // 對帳 needs NT$: another currency would need a rate.
      if (!card.card.foreign)
        looks.action(
          icon: Glyph.calculator,
          label: Words.reconcile,
          solid: false,
          onTap: () => page.edits.reconcile(context, card.card.id),
        ),
    ];
    return Padding(
      padding: const EdgeInsets.only(top: Space.s2),
      child: Row(
        children: [
          for (final (i, action) in actions.indexed) ...[
            if (i > 0) const SizedBox(width: Space.s2),
            Expanded(child: action),
          ],
        ],
      ),
    );
  }

  /// What the next statement asks so far (or, when that leads the page,
  /// the last one as paid), the credit left, and the year's cashback, with
  /// the annual fee in a year it was charged; a tap on the cashback
  /// records one.
  Widget _figures(CardSummary card) {
    final available = card.available;
    final reward = card.markedThisYear(EntryMark.reward);
    final fee = card.markedThisYear(EntryMark.annualFee);
    return FigureColumns([
      card.settled
          ? FigureColumn(
              label: CardWords.lastStatement,
              value: StatusWords.paid,
              color: AppColors.positive,
              sub: '${_day(card.start)}–${_day(card.end)}',
            )
          : FigureColumn(
              label: CardWords.unbilled,
              value: _money(card.notBilled),
              spoken: _spoken(card.notBilled),
              sub: CardWords.from(_day(card.nextStart)),
            ),
      FigureColumn(
        label: CardWords.available,
        value: available == null ? '—' : _money(available),
        spoken: available == null ? null : _spoken(available),
        color: card.nearLimit ? AppColors.negative : null,
        sub: available == null
            ? CardWords.noLimit
            : CardWords.used(card.usedPercent),
      ),
      FigureColumn(
        label: CardWords.rewardThisYear,
        value: _money(reward),
        spoken: _spoken(reward),
        color: AppColors.positive,
        sub: fee == 0 ? null : CardWords.fee(_money(fee)),
        hint: CardWords.addReward,
        onTap: () => nav.compose(
          type: EntryType.income,
          draft: card.extra(EntryType.income),
        ),
      ),
    ]);
  }

  /// The purchases still being paid in instalments.
  List<Widget> _plans(CardSummary card) => [
    SectionTitle(
      CardWords.plans,
      // With one plan its own row says it.
      trailing: card.plans.length < 2
          ? null
          : Text(CardWords.pending(_money(card.pending)), style: mutedSmall),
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

  /// The entries since the close under their days, and what else the next
  /// statement asks or takes off: together the figure above.
  List<Widget> _unbilled(CardSummary card) => [
    const SectionTitle(CardWords.unbilled),
    if (card.unbilled.isEmpty &&
        card.openedWith == 0 &&
        card.instalments == 0 &&
        card.overpaid == 0)
      const EmptyState.inline(CardWords.noneSince)
    else ...[
      for (final (day, list) in card.unbilledByDay) ...[
        looks.dayHeading(day, today: card.today),
        for (final (i, e) in list.indexed)
          looks.entryRow(
            page.book,
            e,
            onOpen: nav.showEntry,
            line: (above: i > 0, below: i < list.length - 1),
          ),
      ],
      if (card.openedWith > 0)
        _setting(CardWords.openedWith, _money(card.openedWith)),
      if (card.instalments != 0)
        _setting(CardWords.instalments, _money(card.instalments)),
      if (card.overpaid > 0)
        _setting(CardWords.overpaid, _money(-card.overpaid)),
    ],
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
          const Divider(height: 1),
          // A tap records one.
          MergeSemantics(
            child: Semantics(
              button: true,
              hint: CardWords.addFee,
              child: InkWell(
                onTap: () => nav.compose(
                  type: EntryType.expense,
                  draft: card.extra(EntryType.expense),
                ),
                child: _setting(
                  CardWords.feeThisYear,
                  _money(card.markedThisYear(EntryMark.annualFee)),
                  end: const GlyphIcon(Glyph.add, size: 16),
                ),
              ),
            ),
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

  /// A line of the settings, [end] after its value.
  Widget _setting(String label, String value, {Widget? end}) {
    return Container(
      constraints: const BoxConstraints(minHeight: Space.target),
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
          if (end != null) ...[const SizedBox(width: Space.s1), end],
        ],
      ),
    );
  }
}
