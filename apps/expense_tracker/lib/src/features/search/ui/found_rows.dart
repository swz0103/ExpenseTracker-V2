import 'package:domain/data_exchange.dart' show shopName;
import 'package:flutter/material.dart';

import 'package:design/design_system.dart';
import 'package:design/display/amount.dart';
import 'package:design/display/amount_text.dart';
import 'package:design/display/date.dart';
import 'package:design/display/shown.dart';
import 'package:design/glyphs.dart';
import 'package:design/sizes.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/words/status_words.dart';
import 'package:ledger_recurring/ledger_recurring.dart';

import '../../../core/ledger/ledger.dart' show Recurring;
import '../../../core/messages/search_messages.dart';
import '../../../core/widgets/icons.dart';
import '../model/search_finder.dart';

/// Whether the line of marks a row stands on goes on up to the row
/// before and down to the next, as `EntryTile.line` has it.
typedef MarkLine = ({bool above, bool below});

/// The day over the records found on it: they may be of any month, and a
/// record's own row does not say its day.
class FoundDay extends StatelessWidget {
  const FoundDay(this.day, {super.key, required this.today});

  final DateTime day;
  final DateTime today;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: Space.s2, left: Space.s1),
    child: Text(
      recentDay(day, today: today),
      semanticsLabel: SearchWords.day(day, today: today),
      style: mutedSmall,
    ),
  );
}

/// A merchant found: how often it was visited and what was spent there.
class FoundMerchantRow extends StatelessWidget {
  const FoundMerchantRow(
    this.merchant, {
    super.key,
    required this.hidden,
    required this.line,
    required this.onTap,
  });

  final FoundMerchant merchant;
  final bool hidden;
  final MarkLine line;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final (:name, :visits, :spent) = merchant;
    final color = nameColor(name);
    final times = countOf(visits, CountUnit.times);
    return _FoundRow(
      leading: RoundIcon.letter(
        name.trim().characters.first,
        color,
        size: IconTile.small,
      ),
      color: color,
      title: shopName(name),
      detail: visits == 0
          ? SearchWords.onlyPlanned
          : SearchWords.visits(times, Shown(hidden).money(spent)),
      spoken: visits == 0
          ? null
          : SearchWords.visits(times, spokenAmount(spent, hidden: hidden)),
      line: line,
      onTap: onTap,
    );
  }
}

/// A recurring item found: how often it comes and when next, or that it
/// is paused, and its amount.
class FoundRecurringRow extends StatelessWidget {
  const FoundRecurringRow(
    this.item, {
    super.key,
    required this.book,
    required this.today,
    required this.hidden,
    required this.line,
    required this.onTap,
  });

  final Recurring item;
  final RecurringBook book;
  final DateTime today;
  final bool hidden;
  final MarkLine line;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final icon = book.iconOf(item.category);
    final color = item.active ? ToolColors.recurring : AppColors.faint;
    final next = item.active ? book.nextDate(item) : null;
    return _FoundRow(
      leading: RoundIcon(iconFor(icon), color, size: IconTile.small),
      color: color,
      title: item.name,
      detail: [
        rhythmOf(item),
        if (!item.active)
          StatusWords.paused
        else if (next != null)
          SearchWords.next(formatDay(next, today: today)),
      ].join(' · '),
      amount: AmountText.of(
        item.amount,
        currency: book.accountOf(item.account).currency,
        sense: item.income ? AmountSense.income : AmountSense.spending,
        hidden: hidden,
        style: TextStyle(
          fontSize: TextSize.title,
          fontWeight: FontWeight.w500,
          color: !item.active
              ? AppColors.muted
              : item.income
              ? AppColors.positive
              : AppColors.negative,
        ),
      ),
      line: line,
      onTap: onTap,
    );
  }
}

/// A setting found, and the page of 設定 it is on.
class FoundSettingRow extends StatelessWidget {
  const FoundSettingRow(
    this.setting, {
    super.key,
    required this.line,
    required this.onTap,
  });

  final FoundSetting setting;
  final MarkLine line;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => _FoundRow(
    leading: const RoundIcon(Glyph.gear, Palette.slate, size: IconTile.small),
    color: Palette.slate,
    title: setting.name,
    detail: SearchWords.inSettings(setting.page),
    line: line,
    onTap: onTap,
  );
}

/// A row of something found, in the shape of a record's on 紀錄
/// (`EntryTile.line`), so a page of different things reads as one list:
/// its mark on the line, its [title] over a [detail], and its [amount];
/// an arrow in its place for what opens a page.
class _FoundRow extends StatelessWidget {
  const _FoundRow({
    required this.leading,
    required this.color,
    required this.title,
    required this.detail,
    this.spoken,
    this.amount = const GlyphIcon(Glyph.next, size: 16, color: AppColors.muted),
    required this.line,
    required this.onTap,
  });

  final Widget leading;
  final Color color;
  final String title;
  final String detail;

  /// [detail] as a screen reader says it, when it holds an amount.
  final String? spoken;
  final Widget amount;
  final MarkLine line;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => TimelineRecord.custom(
    leading: leading,
    color: color,
    body: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        WholeText(
          title,
          style: const TextStyle(
            fontSize: TextSize.body,
            fontWeight: FontWeight.w700,
          ),
        ),
        WholeText(detail, semanticsLabel: spoken, style: mutedSmall),
      ],
    ),
    amount: amount,
    onTap: onTap,
    above: line.above,
    below: line.below,
  );
}
