import 'package:flutter/material.dart';

import 'package:design/display/date.dart' show formatDayRange;
import 'package:design/glyphs.dart';
import 'package:design/theme.dart';
import 'package:design/design_system.dart';

import '../../../core/messages/flow_messages.dart';
import '../../../core/widgets/narrow_row.dart';
import 'entries_filter_sheet.dart';

import 'package:design/spacing.dart';

/// What narrows 紀錄, on one row at the top of the entries (2026-12-25):
/// the kinds as pills that slide sideways, then the search and 篩選 as two
/// buttons alike. While [searching] the search's box stands in the pills'
/// and its button's place.
class EntriesTools extends StatelessWidget {
  const EntriesTools({
    super.key,
    required this.kind,
    required this.onKind,
    required this.searching,
    required this.onSearch,
    required this.text,
    required this.focus,
    required this.decoration,
    required this.onChanged,
    required this.filterCount,
    required this.onFilter,
  });

  final KindFilter kind;
  final ValueChanged<KindFilter> onKind;

  /// Whether the search's box is open; [onSearch] opens it.
  final bool searching;
  final VoidCallback onSearch;

  /// What is typed, kept by the page so the line can be built again.
  final TextEditingController text;
  final FocusNode focus;

  /// The box's look, with the ✕ that closes it.
  final InputDecoration Function() decoration;
  final ValueChanged<String> onChanged;

  /// How many filters 篩選 says are on.
  final int filterCount;
  final VoidCallback onFilter;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: searching
            ? TextField(
                controller: text,
                focusNode: focus,
                textInputAction: TextInputAction.search,
                decoration: decoration(),
                onChanged: onChanged,
              )
            : SlidingPills(
                labels: [for (final kind in KindFilter.values) kind.label],
                selected: kind.index,
                onSelected: (i) => onKind(KindFilter.values[i]),
              ),
      ),
      if (!searching) ...[
        const SizedBox(width: Space.s1),
        NarrowButton(
          glyph: Glyph.search,
          label: FlowWords.searchRecords,
          onTap: onSearch,
        ),
      ],
      const SizedBox(width: Space.s1),
      NarrowButton(
        glyph: Glyph.sliders,
        label: '篩選',
        count: filterCount,
        onTap: onFilter,
      ),
    ],
  );
}

/// The filters on, as pills under the search; each pill's ✕ takes its
/// filter off through [onChange]. The kind has one only [withKind], while
/// the kinds' own pills are out of sight.
class EntriesFilterPills extends StatelessWidget {
  const EntriesFilterPills({
    super.key,
    required this.filter,
    required this.accountName,
    required this.today,
    required this.onChange,
    this.withKind = true,
  });

  final EntryFilter filter;
  final bool withKind;

  /// The name of the account filtered on, if any.
  final String? accountName;

  /// The ledger's today: days of another year say theirs.
  final DateTime today;

  /// Applies a change to the page's filter as it is then.
  final void Function(EntryFilter Function(EntryFilter) change) onChange;

  @override
  Widget build(BuildContext context) {
    final accountName = this.accountName;
    final category = filter.category;
    return Padding(
      padding: const EdgeInsets.only(top: Space.s2),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          if (withKind && filter.kind != KindFilter.all)
            ChoicePill.removable(
              label: filter.kind.label,
              onRemove: () => onChange((f) => f.withKind(KindFilter.all)),
            ),
          if (filter.range case final range?)
            ChoicePill.removable(
              label: formatDayRange(range.start, range.end, today: today),
              onRemove: () => onChange((f) => f.withoutRange()),
            ),
          if (filter.boundsAmount)
            ChoicePill.removable(
              label: filter.amountLabel,
              onRemove: () => onChange((f) => f.withoutAmounts()),
            ),
          if (accountName != null)
            ChoicePill.removable(
              label: accountName,
              onRemove: () => onChange((f) => f.withoutAccount()),
            ),
          if (category != null)
            ChoicePill.removable(
              label: category,
              onRemove: () => onChange((f) => f.withoutCategory()),
            ),
        ],
      ),
    );
  }
}

/// What a search or a filter lists comes to: how many entries, and what
/// came in and went out in all of them. [sums] are a name, an amount and
/// its colour each.
class EntriesSum extends StatelessWidget {
  const EntriesSum({super.key, required this.count, required this.sums});

  final String count;
  final List<(String, String, Color)> sums;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Padding(
      padding: const EdgeInsets.only(top: Space.s2),
      child: Wrap(
        spacing: Space.s3,
        children: [
          Text(count, style: mutedText),
          for (final (name, amount, color) in sums)
            Text.rich(
              TextSpan(
                children: [
                  TextSpan(text: '$name '),
                  TextSpan(
                    text: amount,
                    style: TextStyle(fontWeight: FontWeight.w700, color: color),
                  ),
                ],
              ),
              style: mutedText,
            ),
        ],
      ),
    ),
  );
}
