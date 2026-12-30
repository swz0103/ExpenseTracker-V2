import 'package:flutter/material.dart';

import 'package:design/sizes.dart';

import '../../../core/ledger/ledger.dart';

import 'package:design/glyphs.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/design_system.dart';

import '../../../core/widgets/icons.dart';

import 'package:design/words/words.dart';

// The pieces of the recurring item's form, each told what to show and
// what a tap does; the form holds the state.

/// 支出 and 收入 on two big buttons, the side chosen in its colour.
class SideChoice extends StatelessWidget {
  const SideChoice({super.key, required this.income, required this.onChanged});

  final bool income;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        for (final (i, side) in const [false, true].indexed) ...[
          if (i > 0) const SizedBox(width: Space.s2),
          Expanded(child: _button(side)),
        ],
      ],
    );
  }

  Widget _button(bool side) {
    final chosen = income == side;
    final kind = side ? AppColors.positive : AppColors.negative;
    return Semantics(
      selected: chosen,
      child: ButtonFace(
        color: chosen ? solidFill(kind) : PressColors.choice,
        onTap: () => onChanged(side),
        child: Text(
          side ? Words.income : Words.expense,
          style: TextStyle(
            fontSize: TextSize.body,
            fontWeight: FontWeight.w800,
            color: chosen ? solidInk(kind) : PressColors.quiet,
          ),
        ),
      ),
    );
  }
}

/// A white tile on the card with what a field holds, [label] above its
/// [value], that opens its choice.
class FormFieldTile extends StatelessWidget {
  const FormFieldTile({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
  });

  final String label;
  final String value;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: PressColors.raised,
      borderRadius: BorderRadius.circular(Radii.large),
      child: InkWell(
        borderRadius: BorderRadius.circular(Radii.large),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            Space.s3,
            Space.s2,
            Space.s2,
            Space.s2,
          ),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: _tileLabel),
                    WholeText(
                      value,
                      style: const TextStyle(
                        fontSize: TextSize.body,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
              const GlyphIcon(Glyph.next, size: 14, color: AppColors.muted),
            ],
          ),
        ),
      ),
    );
  }
}

/// A [FormFieldTile]'s label.
const _tileLabel = TextStyle(fontSize: TextSize.tiny, color: PressColors.quiet);

/// The usual categories in a row, [chosen] marked, and the grid button
/// that opens them all.
class CategoryChoiceRow extends StatelessWidget {
  const CategoryChoiceRow({
    super.key,
    required this.choices,
    required this.chosen,
    required this.onChosen,
    required this.onAll,
  });

  final List<Category> choices;
  final String chosen;
  final ValueChanged<String> onChosen;
  final VoidCallback onAll;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        // No gap between them, only the room around each icon: it is part
        // of what is pressed, 48 dp across even on a phone 320 dp wide.
        for (final c in choices)
          Expanded(
            child: CategoryChoice(
              category: c,
              chosen: c.name == chosen,
              onTap: () => onChosen(c.name),
            ),
          ),
        Expanded(
          child: Semantics(
            button: true,
            label: '全部分類',
            child: InkWell(
              onTap: onAll,
              borderRadius: BorderRadius.circular(Radii.large),
              child: Column(
                children: [
                  Container(
                    width: IconTile.large,
                    height: IconTile.large,
                    decoration: BoxDecoration(
                      color: PressColors.choice,
                      borderRadius: BorderRadius.circular(Radii.large),
                    ),
                    alignment: Alignment.center,
                    child: const GlyphIcon(
                      Glyph.grid,
                      size: 20,
                      color: AppColors.muted,
                    ),
                  ),
                  const SizedBox(height: Space.s4),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// One usual category: its icon on a tint, solid with a tick when
/// [chosen], and its name under it.
class CategoryChoice extends StatelessWidget {
  const CategoryChoice({
    super.key,
    required this.category,
    required this.chosen,
    required this.onTap,
  });

  final Category category;
  final bool chosen;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = shownColor(Color(category.color));
    return ReadAsButton(
      selected: chosen,
      label: category.name,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(Radii.large),
        child: Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                chosen
                    ? SquareIcon(
                        iconFor(category.icon),
                        color,
                        size: IconTile.large,
                      )
                    : Container(
                        width: IconTile.large,
                        height: IconTile.large,
                        decoration: BoxDecoration(
                          color: tintOf(color, 0.22),
                          borderRadius: BorderRadius.circular(Radii.large),
                        ),
                        alignment: Alignment.center,
                        child: GlyphIcon(
                          iconFor(category.icon),
                          size: 20,
                          color: color,
                        ),
                      ),
                if (chosen && !Shade.dark)
                  Positioned(
                    right: -4,
                    top: -4,
                    child: Container(
                      width: 18,
                      height: 18,
                      decoration: const BoxDecoration(
                        color: AppColors.white,
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: GlyphIcon(Glyph.check, size: 11, color: color),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: Space.s1),
            // Apart from the names beside it when grown to fill its square;
            // at the standard size four characters just fit a phone 320 dp
            // wide.
            Padding(
              padding: EdgeInsets.symmetric(
                horizontal: grownText(context) ? Space.half : 0,
              ),
              child: WholeText(
                category.name,
                style: TextStyle(
                  fontSize: TextSize.caption,
                  fontWeight: chosen ? FontWeight.w800 : FontWeight.w400,
                  color: chosen ? pressInk(deepOf(color)) : AppColors.muted,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The strip with what differs from the defaults, [notes], that opens
/// 其他設定.
class OtherSettingsStrip extends StatelessWidget {
  const OtherSettingsStrip({
    super.key,
    required this.notes,
    required this.onTap,
  });

  final List<String> notes;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return ColorCard(
      color: AppColors.faint,
      amount: 0.18,
      radius: Radii.large,
      onTap: onTap,
      label: '其他設定',
      padding: const EdgeInsets.symmetric(
        horizontal: Space.s4,
        vertical: Space.s4,
      ),
      child: Row(
        children: [
          const GlyphIcon(Glyph.calendar, size: 18, color: AppColors.muted),
          const SizedBox(width: Space.s2),
          Expanded(
            child: Text(
              notes.join(' · '),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ),
          const GlyphIcon(Glyph.next, size: 14, color: AppColors.muted),
        ],
      ),
    );
  }
}
