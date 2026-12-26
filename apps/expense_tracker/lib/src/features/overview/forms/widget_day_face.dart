// Exception to the radius scale: the home-screen widgets match the
// corners Android draws its widgets with, not the app's own scale.

import 'package:flutter/material.dart';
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
            WidgetLines(
              shown.text('dayLabel') ?? shown.text('shortLabel') ?? '',
              shown.text('dayFigure') ?? shown.text('shortFigure') ?? '',
              shown.text('dayDetail') ?? '',
              size: 22,
              state: shown.text('dayState'),
            ),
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

/// 一鍵記 (usual_widget.xml): the entries recorded again and again, side by
/// side, under a line that says what was just recorded ([tapped]).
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
    padding: const EdgeInsets.fromLTRB(Space.s4, 0, Space.s4, Space.s2),
    child: _Usual(snapshot, across: 4, tapped: tapped, onRecord: onRecord),
  );
}

/// 今天和本月 (combined_widget.xml): 今天還能花, with 支出 and 收入 beside it,
/// over the month's bar and its figures in one line, and three of 一鍵記.
/// What was just recorded ([tapped]) is said over them.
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
        Space.s2,
        Space.s2,
        Space.s2,
      ),
      child: GestureDetector(
        onTap: onOpen,
        behavior: HitTestBehavior.opaque,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            WidgetHead(
              label: shown.text('dayLabel') ?? shown.text('shortLabel') ?? '',
              figure:
                  shown.text('dayFigure') ?? shown.text('shortFigure') ?? '',
              detail: tapped != null && figures != null
                  ? WidgetWords.usualWaiting
                  : '',
              state: shown.text('dayState'),
              onExpense: onExpense,
              onIncome: onIncome,
            ),
            Padding(
              padding: const EdgeInsets.only(right: Space.s2),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  WidgetBar(snapshot: shown, height: 6, top: 4),
                  if (figures != null) ...[
                    const SizedBox(height: Space.s1),
                    _Month(shown),
                  ],
                  _Usual(
                    snapshot,
                    across: 3,
                    tapped: tapped,
                    onRecord: onRecord,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The month in one line: what it spent, and what is left of its budget.
class _Month extends StatelessWidget {
  const _Month(this.shown);

  final JsonFields shown;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Text(shown.text('title') ?? '', style: widgetNote),
      const SizedBox(width: Space.s1),
      Text(shown.text('figure') ?? '', style: widgetNote),
      const SizedBox(width: Space.s2),
      Expanded(
        child: Text(
          shown.text('detail') ?? '',
          textAlign: TextAlign.end,
          style: widgetNote.copyWith(
            color: widgetStateColor(shown.text('state')),
          ),
        ),
      ),
    ],
  );
}

/// The entries of 一鍵記, the first [across] of them in a row under their
/// line; three stand without it until there is something to say.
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
    final flat = across == 3;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!flat || tapped != null) _line(),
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
        if (items.isNotEmpty)
          Row(
            children: [
              for (var i = 0; i < across; i++) ...[
                if (i > 0) const SizedBox(width: Space.s2),
                Expanded(
                  child: i < items.length
                      ? _Tile(items[i], flat: flat, onRecord: onRecord)
                      : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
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

/// One entry of 一鍵記: its shop over its amount, or beside it where it is
/// [flat]; pressed in the room of a finger, drawn lower.
class _Tile extends StatelessWidget {
  const _Tile(this.item, {required this.flat, required this.onRecord});

  final JsonFields item;
  final bool flat;
  final ValueChanged<String>? onRecord;

  @override
  Widget build(BuildContext context) {
    final amount = item.text('amount') ?? '';
    final entry = item.text('entry');
    final tap = onRecord == null || entry == null
        ? null
        : () => onRecord!(entry);
    final name = Text(
      item.text('name') ?? '',
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: widgetText(13, WidgetColors.ink),
    );
    final paid = Text(amount, style: widgetText(11, WidgetColors.ink));
    return Semantics(
      button: tap != null,
      label: item.text('say'),
      onTap: tap,
      excludeSemantics: true,
      child: GestureDetector(
        onTap: tap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          height: flat ? 38 : 46,
          margin: EdgeInsets.symmetric(vertical: flat ? 5 : 1),
          padding: const EdgeInsets.symmetric(horizontal: Space.s2),
          decoration: BoxDecoration(
            color: WidgetColors.tile,
            borderRadius: BorderRadius.circular(Radii.large),
          ),
          child: flat
              ? Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Flexible(child: name),
                    if (amount.isNotEmpty) ...[
                      const SizedBox(width: Space.s1),
                      paid,
                    ],
                  ],
                )
              : Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [name, if (amount.isNotEmpty) paid],
                ),
        ),
      ),
    );
  }
}
