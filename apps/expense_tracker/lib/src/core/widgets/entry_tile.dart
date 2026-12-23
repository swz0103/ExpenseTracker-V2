import 'package:flutter/material.dart';

import 'package:design/display/amount.dart';
import 'package:design/glyphs.dart';
import 'package:design/haptics.dart';

import 'icons.dart';

import 'package:design/theme.dart';
import 'package:design/design_system.dart';

import '../ledger/ledger.dart';
import 'swipe_actions.dart';
import 'shown_amounts.dart';

import 'package:design/display/date.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';
import 'package:design/words/words.dart';

import 'package:design/words/done_messages.dart';

import 'package:design/words/status_words.dart';

import 'package:design/display/amount_text.dart';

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

/// 「2330 台積電」, or only the code while the name is not known (the
/// name then falls back to the code).
String holdingLabel(Holding h) =>
    h.name == h.code || h.name.isEmpty ? h.code : '${h.code} ${h.name}';

/// The colour of [e]'s amount: refunds in a quiet colour, as they give
/// spending back rather than bring income.
Color entryTone(Entry e) => e.isRefund ? AppColors.muted : entryColor(e.type);

/// [item]'s amount in its account's currency, as the screens write it.
String recurringAmount(Ledger ledger, Recurring item) =>
    amountIn(item.amount, ledger.account(item.account).currency);

/// How [e]'s amount reads: spending (−) for spending and buys, nothing
/// for a transfer, a refund (+, read 退款) for spending given back,
/// income (+) for the rest.
AmountSense entrySense(Entry e) => switch (e.type) {
  EntryType.expense || EntryType.buy => AmountSense.spending,
  EntryType.transfer => AmountSense.plain,
  _ when e.isRefund => AmountSense.refund,
  _ => AmountSense.income,
};

/// What a trade or dividend is called when read out: 買進, 賣出, 股息 or
/// 減資. They move money without being the month's spending or income,
/// so they are not read as 支出 or 收入. Null for any other entry.
String? tradeWord(Entry e) => switch (e.type) {
  EntryType.buy => '買進',
  EntryType.sell => '賣出',
  EntryType.dividend when e.isReduction => '減資',
  EntryType.dividend => Words.dividend,
  _ => null,
};

/// What a screen reader says for [entryAmount]: 支出 200 元, 收入 52,000
/// 元, 退款 300 元, and for a trade what reached or left its account,
/// 買進 105,089 元; 金額已隱藏 while [hidden]. With [gross], a trade
/// reads its traded value instead, for a screen that shows that.
String entrySpoken(
  Entry e, {
  String currency = homeCode,
  bool hidden = false,
  bool gross = false,
}) {
  final word = tradeWord(e);
  if (word == null) {
    return spokenAmount(
      e.amount,
      currency: currency,
      sense: entrySense(e),
      hidden: hidden,
    );
  }
  final size = spokenAmount(
    gross ? e.amount : e.settlement.abs(),
    currency: currency,
    hidden: hidden,
  );
  return '$word $size';
}

/// `−200`, `+52,000`, or a plain amount for transfers, in the [currency]
/// of the entry's account. A trade or dividend shows what reached or left
/// the account (`Entry.settlement`), fee, tax and premium counted.
String entryAmount(Entry e, {String currency = homeCode}) {
  final amount = amountIn(
    e.isInvestment ? e.settlement.abs() : e.amount,
    currency,
  );
  return switch (e.type) {
    EntryType.expense || EntryType.buy => '−$amount',
    EntryType.transfer => amount,
    _ => '+$amount',
  };
}

/// [entry]'s amount at the end of a list row: [entryAmount] in its
/// account's currency, dots while amounts are hidden, read out with its
/// direction. The one way a row other than [EntryTile] shows an entry's
/// amount (tag, merchant and trash rows), so a US\$ entry never reads as
/// NT\$ cents (review 41 #2).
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

/// What a row says under [e]'s title: 「星巴克 · 隨身現金」, its merchant
/// and account, or the two accounts of a transfer. Its category is told by
/// the icon and the colour beside it (2026-12-23), so in words only to a
/// screen reader ([entryDetailSpoken]). On the page of the account [on],
/// that one is not named again on every row; empty when nothing is left.
String entryDetail(Ledger ledger, Entry e, {String? on}) {
  final detail = _detailOf(ledger, e, on: on);
  // A 預定 entry says so first: it counts nowhere until its day (D25).
  if (!isPlanned(e, ledger.today)) return detail;
  return [StatusWords.planned, if (detail.isNotEmpty) detail].join(' · ');
}

/// [entryDetail] as a screen reader says it: with the category, and a
/// refund without its ↩ and with its original after a comma, 退款，原：
/// 午餐.
String entryDetailSpoken(Ledger ledger, Entry e, {String? on}) {
  final detail = _detailOf(ledger, e, on: on, spoken: true);
  return isPlanned(e, ledger.today) ? '${StatusWords.planned}，$detail' : detail;
}

String _detailOf(Ledger ledger, Entry e, {String? on, bool spoken = false}) {
  final account = ledger.account(e.account).name;
  final here = e.account == on;
  final split = e.parts.length > 1;
  final shares = '${e.holding} · ${countOf(e.shares, CountUnit.shares)}';
  return switch (e.type) {
    EntryType.transfer => '$account → ${ledger.account(e.to ?? '').name}',
    EntryType.buy ||
    EntryType.sell => spoken && !here ? '$shares · $account' : shares,
    EntryType.dividend when e.shares < 0 =>
      '${e.holding} · 減資 ${countOf(-e.shares, CountUnit.shares)}',
    EntryType.dividend when e.shares > 0 =>
      '${e.holding} · ${e.split ? '分割' : '配股'} ${countOf(e.shares, CountUnit.shares)}',
    _ when e.isRefund => switch (ledger.entries.byId(e.refundOf!)) {
      final original? =>
        spoken
            ? '${Words.refund}，原：${original.title}'
            : '↩ ${Words.refund} · 原：${original.title}',
      null =>
        spoken ? '${Words.refund}，$account' : '↩ ${Words.refund} · $account',
    },
    _ => [
      if (e.merchant.isNotEmpty) e.merchant,
      if (split)
        '${e.category} 等 ${e.parts.length} 類'
      else if (spoken)
        e.category,
      if (e.installments > 1) countOf(e.installments, CountUnit.periods),
      if (!here) account,
    ].join(' · '),
  };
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
    this.on,
  });

  final Ledger ledger;
  final Entry entry;
  final VoidCallback onTap;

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
    final detail = entryDetail(ledger, entry, on: on);
    final spoken = entryDetailSpoken(ledger, entry, on: on);
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        WholeText(
          entry.title,
          semanticsLabel: detail.isEmpty ? '${entry.title}，$spoken' : null,
          style: const TextStyle(
            fontSize: TextSize.body,
            fontWeight: FontWeight.w500,
          ),
        ),
        if (detail.isNotEmpty)
          Semantics(
            label: spoken,
            excludeSemantics: true,
            child: WholeText(detail, style: mutedSmall),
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
    final delete = SwipeAction(
      Words.delete,
      AppColors.danger,
      () => deleteEntries(context, ledger, [entry]).isNotEmpty,
    );
    final row = SwipeActions(
      key: ValueKey(entry.id),
      // On the page itself, not a white board, when drawn on a line.
      background: line == null ? AppColors.group : AppColors.paper,
      actions: [
        SwipeAction(Words.edit, AppColors.accent, () => onOpen(entry)),
        delete,
      ],
      // Slid all the way, it is deleted with no question; 復原 brings it
      // back (H1).
      full: delete,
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
/// (D127, `EntryCommands.removeAll`), and tells it with 復原 (D82):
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
  // One picked that took its refunds along (D127) is told as how many.
  final one =
      picked.length == 1 && !removed.any((e) => e.refundOf == picked.single.id)
      ? picked.single
      : null;
  // Counted as the list shows them: a group as one row, however many
  // entries it was written as (R159-2); a refund taken along as its own.
  final rows = {
    for (final e in removed) e.group == null ? 'e:${e.id}' : 'g:${e.group}',
  }.length;
  showUndo(
    context,
    one == null
        ? DoneWords.deletedEntries(rows)
        : one.recurring == null
        ? DoneWords.deleted(one.title)
        : DoneWords.deletedBooking(one.title),
    () => ledger.entryCommands.restoreAll(removed),
  );
  return removed;
}

/// A date line over a group of entries.
class DayHeading extends StatelessWidget {
  const DayHeading(this.date, {super.key, this.total});

  final DateTime date;

  /// The day's spending, written on the right.
  final String? total;

  @override
  Widget build(BuildContext context) {
    final sum = total;
    // The day large, its weekday beside it (2026-12-20); read out whole.
    final day = Semantics(
      header: true,
      label: formatMMMEd(date),
      excludeSemantics: true,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.baseline,
        textBaseline: TextBaseline.alphabetic,
        children: [
          Text(
            '${date.day}',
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
