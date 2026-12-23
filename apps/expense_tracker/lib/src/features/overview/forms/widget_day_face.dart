// Exception to the radius scale: the home-screen widgets match the
// corners Android draws its widgets with, not the app's own scale.

import 'package:flutter/material.dart';
import 'package:design/components.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/widget_colors.dart';
import 'package:design/words/words.dart';

import '../../../core/formatting/json_fields.dart';
import '../../../core/messages/widget_messages.dart';
import 'widget_parts.dart';

/// What was just recorded with a tap on 一鍵記, as the widget says it, and
/// what takes it back.
typedef WidgetTap = ({String line, VoidCallback undo});

/// 今天還能花 (today_widget.xml): what today may still take of the month's
/// budget, over what it has spent and how much of its share that is; a
/// picture without [onOpen].
class TodayFace extends StatelessWidget {
  const TodayFace({super.key, required this.snapshot, this.onOpen});

  final Map<String, Object?>? snapshot;
  final VoidCallback? onOpen;

  @override
  Widget build(BuildContext context) {
    final shown = JsonFields(snapshot ?? hiddenWidgetFace);
    final progress = shown.whole('dayProgress');
    return WidgetCard(
      radius: 26,
      padding: const EdgeInsets.all(Space.s4),
      child: GestureDetector(
        onTap: onOpen,
        behavior: HitTestBehavior.opaque,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Today(shown),
            if (progress != null)
              WidgetBar(
                snapshot: JsonFields({'progress': progress}),
                height: 6,
                top: 6,
              ),
          ],
        ),
      ),
    );
  }
}

/// 一鍵記 (usual_widget.xml): the entries recorded again and again, two a
/// row, under a line that says what was just recorded ([tapped]).
class UsualFace extends StatelessWidget {
  const UsualFace({
    super.key,
    required this.snapshot,
    this.tapped,
    this.onRecord,
  });

  final Map<String, Object?>? snapshot;
  final WidgetTap? tapped;

  /// Records the entry of this id again.
  final ValueChanged<String>? onRecord;

  @override
  Widget build(BuildContext context) => WidgetCard(
    radius: 26,
    padding: const EdgeInsets.fromLTRB(Space.s4, Space.s1, Space.s4, Space.s4),
    child: _Usual(snapshot, across: 2, tapped: tapped, onRecord: onRecord),
  );
}

/// 今天和本月 (combined_widget.xml): 今天還能花 beside the month's spending
/// over the month's bar, three of 一鍵記, and 支出 and 收入 at the foot.
class CombinedFace extends StatelessWidget {
  const CombinedFace({
    super.key,
    required this.snapshot,
    this.tapped,
    this.onOpen,
    this.onExpense,
    this.onIncome,
    this.onRecord,
  });

  final Map<String, Object?>? snapshot;
  final WidgetTap? tapped;
  final VoidCallback? onOpen;
  final VoidCallback? onExpense;
  final VoidCallback? onIncome;
  final ValueChanged<String>? onRecord;

  @override
  Widget build(BuildContext context) {
    final figures = snapshot?['figure'] == null ? null : snapshot;
    final shown = JsonFields(figures ?? hiddenWidgetFace);
    return WidgetCard(
      radius: 26,
      padding: const EdgeInsets.fromLTRB(
        Space.s4,
        Space.s4,
        Space.s4,
        Space.s2,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          GestureDetector(
            onTap: onOpen,
            behavior: HitTestBehavior.opaque,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Expanded(child: _Today(shown)),
                    if (figures != null) ...[
                      const SizedBox(width: Space.s3),
                      Expanded(
                        child: _Lines(
                          shown.text('title') ?? '',
                          shown.text('figure') ?? '',
                          shown.text('detail') ?? '',
                          state: shown.text('state'),
                          end: true,
                        ),
                      ),
                    ],
                  ],
                ),
                WidgetBar(snapshot: shown, height: 6, top: 6),
              ],
            ),
          ),
          _Usual(snapshot, across: 3, tapped: tapped, onRecord: onRecord),
          const SizedBox(height: Space.s2),
          SizedBox(
            height: 48,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: WidgetHalf(
                    label: Words.expense,
                    mark: '−',
                    color: WidgetColors.expense,
                    tint: WidgetColors.expenseTint,
                    onTap: onExpense,
                  ),
                ),
                const SizedBox(width: Space.s2),
                Expanded(
                  child: WidgetHalf(
                    label: Words.income,
                    mark: '＋',
                    color: WidgetColors.income,
                    tint: WidgetColors.incomeTint,
                    onTap: onIncome,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Today's three lines of a snapshot; one with no figure has the short
/// ones' words.
class _Today extends StatelessWidget {
  const _Today(this.shown);

  final JsonFields shown;

  @override
  Widget build(BuildContext context) => _Lines(
    shown.text('dayLabel') ?? shown.text('shortLabel') ?? '',
    shown.text('dayFigure') ?? shown.text('shortFigure') ?? '',
    shown.text('dayDetail') ?? '',
    state: shown.text('dayState'),
  );
}

/// A label, its figure and a line under it, the label (or, at the [end],
/// the line) in the colour of its [state].
class _Lines extends StatelessWidget {
  const _Lines(
    this.label,
    this.figure,
    this.detail, {
    this.state,
    this.end = false,
  });

  final String label;
  final String figure;
  final String detail;
  final String? state;
  final bool end;

  @override
  Widget build(BuildContext context) {
    final color = switch (state) {
      'over' => WidgetColors.expense,
      'near' => WidgetColors.pace,
      _ => WidgetColors.muted,
    };
    final align = end ? TextAlign.end : TextAlign.start;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          textAlign: align,
          style: widgetText(11, end ? WidgetColors.muted : color),
        ),
        const SizedBox(height: Space.half),
        OneLine(
          figure,
          alignment: end
              ? AlignmentDirectional.centerEnd
              : AlignmentDirectional.centerStart,
          style: widgetText(22, WidgetColors.ink),
        ),
        const SizedBox(height: Space.half),
        if (detail.isNotEmpty)
          Text(
            detail,
            textAlign: align,
            style: widgetText(11, end ? color : WidgetColors.muted),
          ),
      ],
    );
  }
}

/// The line of 一鍵記 and its entries, [across] in a row.
class _Usual extends StatelessWidget {
  const _Usual(
    this.snapshot, {
    required this.across,
    required this.tapped,
    required this.onRecord,
  });

  final Map<String, Object?>? snapshot;
  final int across;
  final WidgetTap? tapped;
  final ValueChanged<String>? onRecord;

  @override
  Widget build(BuildContext context) {
    final usual = snapshot?['usual'];
    final items = [
      if (usual case {'items': final List<Object?> items})
        for (final item in items)
          if (item is Map<String, Object?>) JsonFields(item),
    ];
    // Two rows of two, or one of three.
    final rows = across == 2 ? 2 : 1;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _line(),
        if (items.isEmpty)
          SizedBox(
            height: 48,
            child: Center(
              child: Text(
                WidgetWords.noUsual,
                textAlign: TextAlign.center,
                style: widgetText(12, WidgetColors.muted),
              ),
            ),
          ),
        for (var row = 0; row < rows; row++)
          if (items.length > row * across) ...[
            if (row > 0) const SizedBox(height: Space.s2),
            Row(
              children: [
                for (var i = row * across; i < (row + 1) * across; i++) ...[
                  if (i > row * across) const SizedBox(width: Space.s2),
                  Expanded(
                    child: i < items.length
                        ? _Tile(items[i], onRecord: onRecord)
                        : const SizedBox.shrink(),
                  ),
                ],
              ],
            ),
          ],
      ],
    );
  }

  Widget _line() => SizedBox(
    height: 40,
    child: Row(
      children: [
        Expanded(
          child: Text(
            tapped?.line ?? WidgetWords.usual,
            style: widgetText(11, WidgetColors.muted),
          ),
        ),
        if (tapped case final tapped?)
          GestureDetector(
            onTap: tapped.undo,
            behavior: HitTestBehavior.opaque,
            child: Padding(
              padding: const EdgeInsets.all(Space.s2),
              child: Text(
                Words.undo,
                style: widgetText(13, WidgetColors.accent),
              ),
            ),
          ),
      ],
    ),
  );
}

/// One entry of 一鍵記: its shop over its amount.
class _Tile extends StatelessWidget {
  const _Tile(this.item, {required this.onRecord});

  final JsonFields item;
  final ValueChanged<String>? onRecord;

  @override
  Widget build(BuildContext context) {
    final amount = item.text('amount') ?? '';
    final entry = item.text('entry');
    final tap = onRecord == null || entry == null
        ? null
        : () => onRecord!(entry);
    return Semantics(
      button: tap != null,
      label: item.text('say'),
      onTap: tap,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: tap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          height: 48,
          padding: const EdgeInsets.symmetric(horizontal: Space.s2),
          decoration: BoxDecoration(
            color: WidgetColors.tile,
            borderRadius: BorderRadius.circular(Radii.large),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(
                item.text('name') ?? '',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: widgetText(13, WidgetColors.ink),
              ),
              if (amount.isNotEmpty)
                Text(amount, style: widgetText(11, WidgetColors.muted)),
            ],
          ),
        ),
      ),
    );
  }
}
