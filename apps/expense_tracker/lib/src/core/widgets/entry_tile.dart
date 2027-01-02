import 'package:flutter/material.dart';

import 'package:design/display/amount.dart';
import 'package:design/glyphs.dart';
import 'package:design/haptics.dart';

import 'icons.dart';

import 'package:design/theme.dart';
import 'package:design/design_system.dart';

import '../ledger/ledger.dart';
import 'entry_words.dart';
import 'swipe_actions.dart';
import 'shown_amounts.dart';

import 'package:design/display/date.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';
import 'package:design/words/words.dart';

import 'package:design/words/done_messages.dart';

import 'package:design/display/amount_text.dart';

export 'entry_words.dart';

/// The icon of an entry: its category's, or transfer and trade marks.
(Glyph, Color) entryMark(Ledger ledger, Entry e) {
  final category = ledger.category(e.category);
  return switch (e.type) {
    EntryType.transfer => (iconFor('transfer'), AppColors.transfer),
    EntryType.buy ||
    EntryType.sell => (iconFor('investment'), AppColors.investment),
    _ => (iconFor(category.icon), shownColor(Color(category.color))),
  };
}

/// The letter a row shows for [e] in place of its category's icon: the
/// first of its merchant's name, so a day of meals does not read as one
/// row of the same icon. Null when there is no merchant, or for transfers
/// and trades.
String? entryLetter(Entry e) {
  if (e.merchant.trim().isEmpty) return null;
  return switch (e.type) {
    EntryType.expense || EntryType.income => e.merchant.trim().characters.first,
    _ => null,
  };
}

/// The mark of [e] as a round badge: its merchant's first letter, or its
/// icon, in its category's colour.
Widget entryBadge(Ledger ledger, Entry e, {double size = 34}) {
  final (icon, color) = entryMark(ledger, e);
  return switch (entryLetter(e)) {
    final letter? => RoundIcon.letter(letter, color, size: size),
    null => RoundIcon(icon, color, size: size),
  };
}

/// [entry]'s amount at the end of a list row: [entryAmount] in its
/// account's currency, dots while amounts are hidden, read out with its
/// direction. The one way a row other than [EntryTile] shows an entry's
/// amount (tag, merchant and trash rows), so a US\$ entry never reads as
/// NT\$ cents.
class EntryFigure extends StatelessWidget {
  const EntryFigure(this.ledger, this.entry, {super.key});

  final Ledger ledger;
  final Entry entry;

  @override
  Widget build(BuildContext context) {
    final currency = ledger.account(entry.account).currency;
    return RowFigure(
      ledger.orDots(entryAmount(entry, currency: currency)),
      spoken: entrySpoken(
        entry,
        currency: currency,
        hidden: ledger.amounts.hidden,
      ),
    );
  }
}

/// One entry as a list row.
class EntryTile extends StatelessWidget {
  const EntryTile({
    super.key,
    required this.ledger,
    required this.entry,
    required this.onTap,
    this.divider = true,
    this.merge = false,
    this.line,
    this.merged = true,
    this.picked,
    this.on,
  });

  final Ledger ledger;
  final Entry entry;
  final VoidCallback onTap;

  /// As [TimelineRecord.picked], for a row [line] draws.
  final bool? picked;

  /// The account whose page the row is on ([entryDetail]), by its id.
  final String? on;

  /// Whether a row [line] draws is one node to a screen reader by itself;
  /// [EntryRow] merges it with its 編輯 and 刪除 instead.
  final bool merged;

  /// Drawn as a card in its category's tint on a line of marks (紀錄,
  /// 2026-12-20): whether the line goes on up to the row before and down
  /// to the next. Null for the plain row, on a white board.
  final ({bool above, bool below})? line;

  /// Shows an entry written as one with what was paid in it for others
  /// as the whole: in the record list, which leaves the others out.
  final bool merge;

  /// A rule under the tile; the last one of a list goes without.
  final bool divider;

  @override
  Widget build(BuildContext context) {
    final currency = ledger.account(entry.account).currency;
    // A spending partly given back shows what is left of it.
    final back = entry.type == EntryType.expense
        ? ledger.entryQueryService.refunded(entry)
        : 0;
    // Written as one with what was paid for others: the whole paid, and
    // for whom how much.
    final group = merge ? ledger.entryQueryService.groupOf(entry) : [entry];
    final lent = [
      for (final m in group)
        if (m.type == EntryType.transfer) m,
    ];
    final whole = group.fold(0, (sum, m) => sum + m.amount);
    final shown = ledger.orDots(
      group.length > 1
          ? '−${amountIn(whole - back, currency)}'
          : back == 0
          ? entryAmount(entry, currency: currency)
          : '−${amountIn(entry.amount - back, currency)}',
    );
    final spoken = group.length > 1
        ? ledger.spoken(
            whole - back,
            currency: currency,
            sense: AmountSense.spending,
          )
        : back == 0
        ? entrySpoken(entry, currency: currency, hidden: ledger.amounts.hidden)
        : ledger.spoken(
            entry.amount - back,
            currency: currency,
            sense: AmountSense.spending,
          );
    final forOthers = group.length < 2
        ? null
        : '代墊 ${[for (final m in lent) '${ledger.account(m.to ?? m.account).name} ${ledger.orDots(amountIn(m.amount, ledger.account(m.account).currency))}'].join('、')}';
    if (line case (:final above, :final below)) {
      return TimelineRecord.custom(
        leading: entryBadge(ledger, entry, size: IconTile.small),
        color: entryMark(ledger, entry).$2,
        body: _words(forOthers),
        amount: _amount(shown, spoken, back, currency),
        onTap: onTap,
        above: above,
        below: below,
        merge: merged,
        picked: picked,
      );
    }
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: Space.s4),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: Space.s2),
          decoration: divider ? ruleBelow : null,
          child: Row(
            children: [
              entryBadge(ledger, entry),
              const SizedBox(width: Space.s3),
              Expanded(child: _words(forOthers)),
              const SizedBox(width: Space.s2),
              _amount(shown, spoken, back, currency),
            ],
          ),
        ),
      ),
    );
  }

  /// The entry's title over what it is and which account, and for whom
  /// how much when part was paid for others ([forOthers]).
  Widget _words(String? forOthers) {
    final name = entryName(entry);
    final detail = entryDetail(ledger, entry, on: on);
    final spoken = entryDetailSpoken(ledger, entry, on: on);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        WholeText(
          name,
          semanticsLabel: detail.isEmpty ? '$name，$spoken' : null,
          style: const TextStyle(
            fontSize: TextSize.body,
            fontWeight: FontWeight.w700,
          ),
        ),
        if (detail.isNotEmpty)
          Semantics(
            label: spoken,
            excludeSemantics: true,
            child: entry.isRefund
                ? MarkedWords(Glyph.refund, detail, style: mutedSmall)
                : WholeText(detail, style: mutedSmall),
          ),
        if (forOthers != null)
          WholeText(
            forOthers,
            style: const TextStyle(
              fontSize: TextSize.caption,
              fontWeight: FontWeight.w600,
              color: AppColors.receivable,
            ),
          ),
      ],
    );
  }

  /// The amount [shown] in the entry's colour, read out as [spoken], and
  /// under it how much was given [back] in [currency], if any.
  Widget _amount(String shown, String spoken, int back, String currency) =>
      Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          AmountText(
            shown,
            spoken: spoken,
            style: TextStyle(
              fontSize: TextSize.title,
              fontWeight: FontWeight.w500,
              color: entryTone(entry),
            ),
          ),
          if (back > 0)
            Text(
              ledger.orDots('已退 ${amountIn(back, currency)}'),
              style: mutedSmall,
            ),
        ],
      );
}

/// An entry as a list row that slides open to 編輯 and 刪除, or slid all
/// the way deletes it; a delete can be undone from the note it leaves.
/// A long press calls [onLongPress], with where it was.
class EntryRow extends StatelessWidget {
  const EntryRow({
    super.key,
    required this.ledger,
    required this.entry,
    required this.onOpen,
    this.divider = true,
    this.onLongPress,
    this.merge = false,
    this.line,
    this.on,
  });

  final Ledger ledger;
  final Entry entry;

  /// Shows the entry to edit it, from a tap or 編輯.
  final ValueChanged<Entry> onOpen;
  final bool divider;

  /// A long press, with where on the screen it was: the middle of the row
  /// when a screen reader's long press gives no place.
  final ValueChanged<Offset>? onLongPress;

  /// As [EntryTile.merge].
  final bool merge;

  /// As [EntryTile.line].
  final ({bool above, bool below})? line;

  /// As [EntryTile.on].
  final String? on;

  @override
  Widget build(BuildContext context) {
    final row = SwipeActions(
      key: ValueKey(entry.id),
      // On the page itself, not a white board, when drawn on a line.
      background: line == null ? AppColors.group : AppColors.paper,
      actions: [
        SwipeAction(Words.edit, AppColors.accent, () => onOpen(entry)),
        SwipeAction(
          Words.delete,
          AppColors.danger,
          () => deleteEntries(context, ledger, [entry]).isNotEmpty,
        ),
      ],
      child: GestureDetector(
        onLongPressStart: switch (onLongPress) {
          final pressed? => (details) => pressed(
            details.globalPosition == Offset.zero
                ? _middle(context)
                : details.globalPosition,
          ),
          null => null,
        },
        child: EntryTile(
          ledger: ledger,
          entry: entry,
          divider: divider,
          merge: merge,
          line: line,
          on: on,
          merged: false,
          onTap: () => onOpen(entry),
        ),
      ),
    );
    // On a line, the row is one thing to a screen reader: its words, its
    // amount, a tap, and 編輯 and 刪除 as its actions (2026-12-20).
    return line == null ? row : MergeSemantics(child: row);
  }
}

/// The middle of the box [context] is drawn in, on the screen.
Offset _middle(BuildContext context) {
  final box = context.findRenderObject() as RenderBox?;
  return box == null || !box.hasSize
      ? Offset.zero
      : box.localToGlobal(box.size.center(Offset.zero));
}

/// Deletes [entries] as one change, each with the entries written as one
/// with it (an entry's group goes with it) and a purchase's refunds
/// (`EntryCommands.removeAll`), and tells it with 復原:
/// the one way an entry is deleted, from its form, a swipe or a pick of
/// many; it is not asked first. Returns what was deleted; none when the
/// book refuses (a later sale would be short of shares), which it says
/// itself.
List<Entry> deleteEntries(
  BuildContext context,
  Ledger ledger,
  Iterable<Entry> entries,
) {
  final picked = [...entries];
  final removed = ledger.entryCommands.removeAll({
    for (final e in picked)
      for (final m in ledger.entryQueryService.groupOf(e)) m.id,
  });
  if (removed.isEmpty) return removed;
  Haptics.medium();
  // One picked that took its refunds along is told as how many.
  final one =
      picked.length == 1 && !removed.any((e) => e.refundOf == picked.single.id)
      ? picked.single
      : null;
  // Counted as the list shows them: a group as one row, however many
  // entries it was written as; a refund taken along as its own.
  final rows = {
    for (final e in removed) e.group == null ? 'e:${e.id}' : 'g:${e.group}',
  }.length;
  showUndo(
    context,
    one == null
        ? DoneWords.deletedEntries(rows)
        : one.recurring == null
        ? DoneWords.deleted(entryName(one))
        : DoneWords.deletedBooking(entryName(one)),
    () => ledger.entryCommands.restoreAll(removed),
  );
  return removed;
}

/// A date line over a group of entries.
class DayHeading extends StatelessWidget {
  const DayHeading(this.date, {super.key, this.total, this.among});

  final DateTime date;

  /// The day today, where days of other months are listed as well: the
  /// month is then written too, and the year when it is another. Null in a
  /// list of the one month its page names.
  final DateTime? among;

  /// The day's spending, written on the right.
  final String? total;

  @override
  Widget build(BuildContext context) {
    final sum = total;
    final today = among;
    // The day large, its weekday beside it (2026-12-20); read out whole.
    final day = Semantics(
      header: true,
      label: today == null || today.year == date.year
          ? formatMMMEd(date)
          : '${formatYear(date.year)} ${formatMMMEd(date)}',
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text(
            today == null ? '${date.day}' : formatDay(date, today: today),
            style: const TextStyle(
              fontSize: TextSize.large,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(width: Space.s2),
          Text(formatE(date), style: mutedSmall),
        ],
      ),
    );
    return Padding(
      padding: const EdgeInsets.only(top: Space.s3, bottom: Space.s1),
      // At the two ends, or the total under the day when both do not
      // fit, as with the phone's largest text.
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.end,
        runSpacing: Space.half,
        children: [
          day,
          if (sum != null) Text(sum, style: mutedSmall),
        ],
      ),
    );
  }
}
