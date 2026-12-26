import 'package:core/money/typed_text.dart' show searchKey;
import 'package:flutter/material.dart';

import 'package:design/glyphs.dart';
import 'package:design/theme.dart';

import '../../../core/ledger/ledger.dart';

import 'package:design/shape.dart';
import 'package:design/spacing.dart';

import 'holding_cards.dart';

import 'package:design/words/words.dart';

// The page of every holding a trade may be in, opened from the entry
// form.

/// Every holding on a page of its own: a search, then cards three to a
/// row with their code, short name and shares, and 新增 at the end.
class HoldingChoices extends StatefulWidget {
  const HoldingChoices({
    super.key,
    required this.holdings,
    required this.shares,
    required this.selected,
    required this.onPick,
    this.onAdd,
  });

  final HoldingReader holdings;

  /// A count of shares as shown: dots while amounts are hidden.
  final String Function(int count) shares;
  final String? selected;
  final ValueChanged<String> onPick;
  final VoidCallback? onAdd;

  @override
  State<HoldingChoices> createState() => _HoldingChoicesState();
}

class _HoldingChoicesState extends State<HoldingChoices> {
  var _typed = '';

  @override
  Widget build(BuildContext context) {
    // Matched as 紀錄's search matches (review 67 #4).
    final words = searchKey(_typed);
    final cards = <Widget>[
      for (final h in widget.holdings.all)
        if (words.isEmpty ||
            searchKey(h.code).contains(words) ||
            searchKey(h.name).contains(words))
          HoldingCard(
            code: h.code,
            name: shortHoldingName(h),
            held: h.shares > 0 ? '${widget.shares(h.shares)} 股' : '已賣完',
            picked: h.code == widget.selected,
            onTap: () => widget.onPick(h.code),
          ),
    ];
    final add = widget.onAdd;
    if (add != null) {
      cards.add(_addCard(add));
    }
    // Two to a row with large text, so a code and its name are whole.
    final across = largeText(context) ? 2 : 3;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          onChanged: (text) => setState(() => _typed = text),
          decoration: InputDecoration(
            hintText: '搜尋代號或名稱',
            hintMaxLines: hintLines(context),
            isDense: true,
            filled: true,
            fillColor: AppColors.surface,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(Radii.large),
              borderSide: BorderSide.none,
            ),
          ),
        ),
        const SizedBox(height: Space.s2),
        for (var i = 0; i < cards.length; i += across)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.s2),
            // Every card in a row as tall as the tallest, 新增 included.
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var j = i; j < i + across; j++) ...[
                    if (j > i) const SizedBox(width: Space.s2),
                    Expanded(
                      child: j < cards.length
                          ? cards[j]
                          : const SizedBox.shrink(),
                    ),
                  ],
                ],
              ),
            ),
          ),
      ],
    );
  }

  /// 新增 as the last card, opening [add].
  static Widget _addCard(VoidCallback add) => Material(
    color: Colors.transparent,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(Radii.large),
      side: const BorderSide(color: AppColors.line, width: 1.5),
    ),
    child: InkWell(
      borderRadius: BorderRadius.circular(Radii.large),
      onTap: add,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: Space.s18),
        child: const Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            GlyphIcon(Glyph.add, size: 20, color: AppColors.muted),
            Text(
              Words.add,
              style: TextStyle(
                fontSize: TextSize.small,
                fontWeight: FontWeight.w700,
                color: AppColors.muted,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
