import 'package:design/components.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

import '../model/compose_form_trade.dart';
import 'compose_widgets.dart';
import 'composer_fields.dart';
import 'composer_state.dart';
import 'form_frame.dart';

/// How the parts of the entry form stand on its sheet.
extension ComposerLayout on ComposerState {
  /// The form: the [top], the amount pinned under it, the fields under
  /// that, which scroll, cut off at the amount's foot, and what is wrong
  /// or doubtful under them, which stays: at the end of the fields it was
  /// out of sight, and 記下 seemed to do nothing.
  List<Widget> formOf(Widget top, List<Widget> all) {
    final hero = switch (all) {
      [final AmountHero first, ...] => first,
      _ => null,
    };
    final problem = shownProblem;
    // Said before saving; the entry may still be kept.
    final warning = viewing ? null : form.warning;
    final below = [
      if (hero?.under case final under?) ...[
        const SizedBox(height: Space.s1),
        under,
      ],
      ...hero == null ? all : all.skip(1),
    ];
    return [
      top,
      if (hero != null)
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.s5),
          child: IgnorePointer(
            ignoring: viewing,
            child: AmountHero(
              // While the keypad stands under the form; a trade keeps the
              // day among its fields.
              lead: padShown ? dateChip() : null,
              label: hero.label,
              unit: hero.unit,
              value: hero.value,
              color: hero.color,
              onTap: hero.onTap,
              sub: hero.sub,
              // Kept from the tab's own hero: the untouched 0 stays faint.
              empty: hero.empty,
              spoken: hero.spoken,
            ),
          ),
        ),
      const SizedBox(height: Space.s2),
      // Past the sheet's most, the fields scroll inside it.
      Flexible(
        child: ClipRect(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, 0),
            child: IgnorePointer(
              ignoring: viewing,
              // Each tab takes only the room its fields need: kept at the
              // tallest one's height, a short tab after 投資 left a blank.
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: below,
              ),
            ),
          ),
        ),
      ),
      if (problem ?? warning case final said?)
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.s5, Space.s2, Space.s5, 0),
          child: Semantics(
            liveRegion: true,
            child: Sentence(
              said,
              style: problem != null
                  ? dangerText
                  : const TextStyle(color: AppColors.goldText),
            ),
          ),
        )
      else if (cleared)
        ClearedRow(onPutBack: putBackCleared),
    ];
  }
}
