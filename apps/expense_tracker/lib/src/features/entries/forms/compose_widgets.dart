import '../../../core/messages/compose_messages.dart';

import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'package:design/sizes.dart';
import 'package:design/display/amount.dart';
import 'package:design/glyphs.dart';

import '../../../core/widgets/icons.dart';

import 'package:design/theme.dart';
import 'package:design/design_system.dart';

import '../../../core/ledger/ledger.dart';
import '../../../core/widgets/shown_amounts.dart';

import 'package:design/display/date.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/words/words.dart';

export 'merchant_tag_pickers.dart';

// The pieces of the entry form that hold no state of the form: its tabs,
// headers, amount, pickers and the squares in a row of choices.

/// The spending a refund belongs to, at the top of the refund form.
class OriginalEntryTile extends StatelessWidget {
  const OriginalEntryTile({
    super.key,
    required this.ledger,
    required this.entry,
  });

  final Ledger ledger;
  final Entry entry;

  @override
  Widget build(BuildContext context) {
    final currency = ledger.account(entry.account).currency;
    final category = ledger.category(entry.category);
    final amount = Text(
      '−${ledger.moneyIn(entry.amount, currency)}',
      semanticsLabel: ledger.spoken(
        entry.amount,
        currency: currency,
        sense: AmountSense.spending,
      ),
      style: const TextStyle(
        fontSize: TextSize.title,
        fontWeight: FontWeight.w700,
        color: AppColors.negative,
      ),
    );
    // Beside large words, the amount leaves the day no room on its line.
    final under = largeText(context);
    return Container(
      padding: const EdgeInsets.all(Space.s3),
      decoration: BoxDecoration(
        color: AppColors.tile,
        borderRadius: BorderRadius.circular(Radii.large),
      ),
      child: Row(
        children: [
          RoundIcon(
            iconFor(category.icon),
            shownColor(Color(category.color)),
            size: IconTile.row,
          ),
          const SizedBox(width: Space.s2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                WholeText(
                  '原支出 · ${formatDay(entry.date, today: ledger.today)}',
                  style: mutedSmall,
                ),
                WholeText(
                  entry.title,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                if (under) amount,
              ],
            ),
          ),
          if (!under) amount,
        ],
      ),
    );
  }
}

/// The kinds of entry along the top, sharing the width; the chosen one
/// in ink over a thick line of its colour, the others in hint over a thin
/// one. [onReset] adds 全部清掉 at the end, level with the words.
class EntryTypeTabs extends StatelessWidget {
  const EntryTypeTabs({
    super.key,
    required this.labels,
    required this.selected,
    required this.color,
    required this.onChanged,
    this.onReset,
    this.kept = const {},
  });

  /// The tabs with a form put aside, marked with a dot: what was put
  /// aside under 投資 is not seen from 支出.
  final Set<int> kept;

  final List<String> labels;
  final int selected;
  final Color color;
  final ValueChanged<int> onChanged;
  final VoidCallback? onReset;

  @override
  Widget build(BuildContext context) {
    final reset = onReset;
    Widget cell(Widget child, {required bool on}) => Container(
      height: 48,
      alignment: Alignment.center,
      foregroundDecoration: BoxDecoration(
        border: Border(
          bottom: BorderSide(
            color: on ? color : AppColors.line,
            width: on ? 3 : 1,
          ),
        ),
      ),
      child: child,
    );
    return Row(
      children: [
        for (final (i, label) in labels.indexed)
          Expanded(
            child: TapArea(
              selected: i == selected,
              onTap: () => onChanged(i),
              child: cell(
                _name(label, on: i == selected, kept: kept.contains(i)),
                on: i == selected,
              ),
            ),
          ),
        if (reset != null)
          SizedBox(
            width: 48,
            child: cell(
              IconButton(
                tooltip: '全部清掉',
                onPressed: reset,
                icon: const GlyphIcon(
                  Glyph.reset,
                  size: 20,
                  color: AppColors.hint,
                ),
              ),
              on: false,
            ),
          ),
      ],
    );
  }

  /// The word of a tab, with the dot of one [kept].
  Widget _name(String label, {required bool on, required bool kept}) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Text(
        label,
        semanticsLabel: kept ? '$label，$draftKeptWords' : null,
        style: TextStyle(
          fontSize: TextSize.title,
          fontWeight: FontWeight.w700,
          color: on ? AppColors.ink : AppColors.hint,
        ),
      ),
      if (kept)
        const Padding(
          padding: EdgeInsets.only(left: Space.s1),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: AppColors.accent,
              shape: BoxShape.circle,
            ),
            child: SizedBox.square(dimension: 6),
          ),
        ),
    ],
  );
}

/// The title of a choice opened inside the sheet, centred, with the
/// arrow back to the form on its left.
class SubpageHeader extends StatelessWidget {
  const SubpageHeader({super.key, required this.title, required this.onBack});

  final String title;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.line)),
      ),
      child: Row(
        children: [
          IconButton(
            tooltip: Words.back,
            onPressed: onBack,
            icon: const GlyphIcon(Glyph.back, size: 20, color: AppColors.muted),
          ),
          Expanded(
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: TextSize.title,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 48),
        ],
      ),
    );
  }
}

/// The amount, centred, NT$ small at its foot; the calculator mark on
/// the right opens the keypad, as does a tap on the figure. [label] names
/// it for a screen reader, such as 金額 or 代墊金額. [under] goes below,
/// such as 常用.
class AmountHero extends StatelessWidget {
  const AmountHero({
    super.key,
    required this.label,
    required this.unit,
    required this.value,
    required this.color,
    required this.onTap,
    this.sub,
    this.under,
    this.lead,
    this.empty = false,
    this.spoken,
  });

  /// What stands on the amount's left, level with it, such as the day.
  final Widget? lead;
  final String label;
  final String unit;
  final String value;
  final Color color;

  /// Nothing typed yet: the 0 waits in the grey of a placeholder (hint,
  /// 4.5:1), as the unit beside it, not in the kind's colour of an amount.
  final bool empty;

  /// What a screen reader says for [value] when it is an amount with a
  /// sign: its direction in words (支出 200 元).
  final String? spoken;
  final VoidCallback? onTap;
  final String? sub;
  final Widget? under;

  @override
  Widget build(BuildContext context) {
    final tap = onTap;
    final note = sub;
    final below = under;
    // Read as its name and the figure, 應付 0, not the unit drawn beside
    // the figure as well.
    Widget amount({double left = 0}) => Semantics(
      button: tap != null,
      label: label,
      value: spoken ?? value,
      onTap: tap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: tap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Space.target),
          child: Padding(
            padding: EdgeInsets.only(left: left),
            child: FittedBox(fit: BoxFit.scaleDown, child: _figure()),
          ),
        ),
      ),
    );
    final calculator = SizedBox(
      width: 48,
      child: tap == null
          ? null
          : IconButton(
              tooltip: label,
              onPressed: tap,
              icon: const GlyphIcon(
                Glyph.calculator,
                size: 20,
                color: AppColors.muted,
              ),
            ),
    );
    final lead = this.lead;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: Space.s4),
        // Large words leave the figure no room to grow between the day and
        // the calculator: it takes the line under them.
        if (largeText(context)) ...[
          if (lead != null || tap != null)
            Row(children: [?lead, const Spacer(), calculator]),
          amount(),
        ] else
          Row(
            children: [
              lead ?? const SizedBox(width: 48),
              Expanded(child: amount(left: lead == null ? 0 : Space.s2)),
              calculator,
            ],
          ),
        if (note != null) Sentence(note, style: mutedSmall),
        if (below != null) ...[const SizedBox(height: Space.s3), below],
      ],
    );
  }

  /// [unit] and [value], their feet level, so the figure reads on its own.
  Widget _figure() => Row(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.end,
    children: [
      Padding(
        padding: const EdgeInsets.only(bottom: Space.s2),
        child: Text(
          unit,
          style: TextStyle(
            fontSize: TextSize.title,
            fontWeight: FontWeight.w700,
            // Says what money the figure is in, so it reads at 4.5:1.
            color: AppColors.hint,
          ),
        ),
      ),
      const SizedBox(width: Space.s2),
      Text(
        value,
        maxLines: 1,
        style: TextStyle(
          fontSize: TextSize.hero,
          fontWeight: FontWeight.w700,
          height: 1.1,
          color: empty ? AppColors.hint : color,
        ),
      ),
    ],
  );
}

/// Small rounded words under the amount, such as one of 常用.
class Bubble extends StatelessWidget {
  const Bubble(
    this.label,
    this.onTap, {
    super.key,
    this.glyph,
    this.color,
    this.ink,
  });

  final String label;

  /// A small mark before the words.
  final Glyph? glyph;
  final VoidCallback? onTap;
  final Color? color;
  final Color? ink;

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
      fontSize: TextSize.small,
      fontWeight: FontWeight.w600,
      color: ink ?? PressColors.quiet,
    );
    return TapArea(
      onTap: onTap,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: color ?? PressColors.choice,
          borderRadius: BorderRadius.circular(Radii.full),
        ),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: Space.s3,
            vertical: Space.s2,
          ),
          child: switch (glyph) {
            final glyph? => MarkedWords(glyph, label, style: style),
            null => Text(label, maxLines: 1, style: style),
          },
        ),
      ),
    );
  }
}

/// A row of [Bubble]s, centred, sliding sideways when they do not fit.
class BubbleRow extends StatelessWidget {
  const BubbleRow(this.children, {super.key});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: [
            for (final (i, child) in children.indexed) ...[
              if (i > 0) const SizedBox(width: Space.s2),
              child,
            ],
          ],
        ),
      ),
    );
  }
}

/// One square in a row of choices, such as a category: a grey mark over
/// its name, tinted and ringed in [color] when [picked]; [solid] fills it
/// with [color] instead, such as 拆分中. A part of a split has its
/// [amount] under its name.
class ChoiceStripItem extends StatelessWidget {
  const ChoiceStripItem({
    super.key,
    required this.label,
    required this.icon,
    required this.color,
    required this.picked,
    required this.onTap,
    this.solid = false,
    this.amount,
  });

  final String label;
  final Glyph icon;
  final Color color;
  final bool picked;
  final VoidCallback? onTap;
  final bool solid;
  final String? amount;

  /// The narrowest it is laid out: its square's width.
  static const least = 50.0;

  @override
  Widget build(BuildContext context) => largeText(context)
      // Measured whole in a list's line, which a layout callback is not;
      // a smaller square, so a name of four letters is whole beside it.
      ? _item(context, 40)
      : LayoutBuilder(
          // Sharing a row's width, a square a little narrower than its
          // room, so the squares and their names stand apart.
          builder: (context, room) => _item(
            context,
            room.maxWidth < 58
                ? math.max(44.0, room.maxWidth - Space.s2)
                : least,
          ),
        );

  /// The square of its icon, [side] to a side.
  Widget _mark(double side) {
    // Picked it is filled on the dark theme, as every other one there.
    final full = solid || (picked && Shade.dark);
    return Container(
      width: side,
      height: side,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: full
            ? solidFill(color)
            : picked
            ? color.withValues(alpha: 0.14)
            : PressColors.choice,
        borderRadius: BorderRadius.circular(Radii.large),
        border: picked && !Shade.dark
            ? Border.all(color: color, width: 2)
            : null,
      ),
      child: GlyphIcon(
        icon,
        size: 22,
        color: full
            ? solidInk(color)
            : picked
            ? color
            : AppColors.muted,
      ),
    );
  }

  Widget _item(BuildContext context, double side) {
    final lit = picked || solid;
    final mark = _mark(side);
    final style = TextStyle(
      fontSize: TextSize.caption,
      fontWeight: lit ? FontWeight.w700 : FontWeight.w500,
      color: lit ? pressInk(color) : AppColors.muted,
    );
    final figure = switch (amount) {
      final amount? => FittedBox(
        fit: BoxFit.scaleDown,
        child: Text(
          amount,
          maxLines: 1,
          style: const TextStyle(
            fontSize: TextSize.body,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      null => null,
    };
    // With large text, a line of the list [ChoiceStrip] lays out: the
    // mark beside the whole name, which a square 58 wide cuts to 「飲…」.
    if (largeText(context)) {
      return TapArea(
        onTap: onTap,
        selected: picked,
        child: Row(
          children: [
            mark,
            const SizedBox(width: Space.s2),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(label, style: style),
                  ?figure,
                ],
              ),
            ),
          ],
        ),
      );
    }
    return TapArea(
      onTap: onTap,
      selected: picked,
      child: SizedBox(
        width: 58,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            mark,
            const SizedBox(height: Space.s1),
            // Apart from the names beside it when each fills its square.
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.half),
              child: WholeText(label, style: style),
            ),
            ?figure,
          ],
        ),
      ),
    );
  }
}
