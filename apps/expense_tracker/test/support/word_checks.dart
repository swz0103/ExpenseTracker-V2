import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// The most Han characters one text on a page may have: about a line and
/// a half on a phone.
const longestText = 30;

final _han = RegExp('[\u4e00-\u9fff]');

/// What a page says at too great a length: a line telling more than two
/// things (「A · B · C」), or, unless it [explains], a text of more than
/// [longestText] characters. docs/ui-redesign/decisions.md 「字太多、卡片太空」.
List<String> wordFaults(String place, {bool explains = false}) {
  final faults = <String>{};
  for (final e in find.byType(RichText).evaluate()) {
    if (ModalRoute.of(e)?.isCurrent == false) continue;
    final box = e.renderObject! as RenderParagraph;
    if (!box.attached || !box.hasSize) continue;
    final words = box.text.toPlainText(includePlaceholders: false).trim();
    if (' · '.allMatches(words).length > 1) {
      faults.add('$place: 「$words」 tells more than two things');
    }
    final length = _han.allMatches(words).length;
    if (length > longestText && !explains) {
      faults.add('$place: 「$words」 has $length characters');
    }
  }
  return [...faults];
}
