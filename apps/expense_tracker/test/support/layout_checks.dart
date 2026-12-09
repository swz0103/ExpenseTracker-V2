import 'package:design/components.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'android_text_scale.dart';
import 'places.dart';

/// Every page and tab, the panels in the middle of the screen and each
/// page of 記一筆, on a small phone (320 dp), a common one (360 dp) and a
/// large one (412 dp), with the text at 100%, 130% and 150%, and at
/// Android's own 200% (AndroidTextScaler200), and in dark
/// at 360 dp: nothing overflows, no words are drawn over other words, and
/// none are shrunk to fit below six tenths of their size; and from
/// 150% up, no word is cut short with an ellipsis but secondary words
/// marked [MayShorten] that a screen reader reads whole ([cutShort]). Words
/// running into each other, or a block too small for what it holds, is
/// how a page breaks on a real phone though it looked right at one size.
///
/// Each width is a file of its own (layout_*_test.dart), so the three
/// run side by side. [at] checks other places than [allPlaces], such as
/// [largePlaces], and [what] says so in the test's name.
void layoutTests(
  double width, {
  List<bool> dark = const [false],
  List<double> texts = const [1.0, 1.3, 1.5],
  bool android200 = true,
  List<Place>? at,
  String what = '',
}) {
  setUpAll(loadFonts);

  for (final (text, dark) in [
    for (final dark in dark)
      for (final text in texts)
        if (!dark || text != 1.3) (text, dark),
    // Android's own 200%, the largest the phone offers.
    if (android200) (2.0, false),
  ]) {
    testWidgets('${width.toInt()} dp, text ${(text * 100).round()}%'
        '${dark ? ', dark' : ''}$what: '
        'nothing overflows and no words overlap', (tester) async {
      Shade.dark = dark;
      addTearDown(() => Shade.dark = false);
      // What is cut short must be read out whole ([cutShort]).
      final semantics = tester.ensureSemantics();
      final faults = <String>[];
      for (final place in at ?? allPlaces) {
        final name = place.name;
        await place.open(
          tester,
          Look(
            width,
            text,
            scaler: text == 2.0 ? const AndroidTextScaler200() : null,
          ),
        );
        final error = tester.takeException();
        if (error != null) faults.add('$name: $error');
        final shrunk = <String>[];
        for (final (a, b) in overlapping(tester, shrunk)) {
          faults.add('$name: 「$a」 overlaps 「$b」');
        }
        for (final words in shrunk) {
          faults.add('$name: 「$words」 shrunk too small to read');
        }
        for (final words in cutOff(tester)) {
          faults.add('$name: 「$words」 cut off by a box too small for it');
        }
        // With large text a name, a date or a button's word read as
        // 「飲…」 is a guess: the person who needs the text large reads
        // by the words (A11Y-01).
        if (text >= 1.5) {
          for (final words in cutShort(tester)) {
            faults.add('$name: 「$words」 cut short with an ellipsis');
          }
        }
        for (final words in withoutAppFont(tester)) {
          faults.add('$name: 「$words」 not in the app\'s fonts');
        }
        // Short words may wrap with large text; a figure never, as half
        // of 52,000 on each line reads as two numbers.
        for (final words in wrapped(tester, figuresOnly: text >= 1.5)) {
          faults.add('$name: 「$words」 wraps onto a second line');
        }
      }
      semantics.dispose();
      expect(faults, isEmpty, reason: faults.join('\n'));
    });
  }
}

/// Short words, such as a label or a figure, laid out on two lines or
/// more: a word broken in the middle reads badly and makes its block
/// taller than the ones beside it. Text meant to run on, a sentence of
/// more than [short] characters, may wrap. With [figuresOnly], only a
/// figure, such as −1,390 or 52.5%, counts.
List<String> wrapped(
  WidgetTester tester, {
  int short = 12,
  bool figuresOnly = false,
}) {
  final figure = RegExp(r'^[+−\-]?[\d,]+(\.\d+)?%?$');
  final found = <String>[];
  for (final element in find.byType(RichText).evaluate()) {
    final route = ModalRoute.of(element);
    if (route != null && !route.isCurrent) continue;
    final box = element.renderObject;
    if (box is! RenderParagraph || !box.hasSize || !box.attached) continue;
    final words = box.text.toPlainText().trim();
    if (words.isEmpty || words.contains('\n') || words.length > short) {
      continue;
    }
    if (figuresOnly && !figure.hasMatch(words)) continue;
    final boxes = box.getBoxesForSelection(
      TextSelection(baseOffset: 0, extentOffset: box.text.toPlainText().length),
    )..sort((a, b) => a.top.compareTo(b.top));
    // Runs in two fonts sit at slightly different heights on one line;
    // a run wholly below the lines before it starts another.
    var lines = 0;
    var floor = double.negativeInfinity;
    for (final b in boxes) {
      if (b.top >= floor - 1) lines++;
      if (b.bottom > floor) floor = b.bottom;
    }
    if (lines > 1) found.add(words);
  }
  return found;
}

/// Words in a box less tall than they are, such as a fixed-height
/// [SizedBox] around a line: the bottom of the letters is cut off.
List<String> cutOff(WidgetTester tester) {
  final found = <String>[];
  for (final element in find.byType(RichText).evaluate()) {
    final route = ModalRoute.of(element);
    if (route != null && !route.isCurrent) continue;
    final box = element.renderObject;
    if (box is! RenderParagraph || !box.hasSize || !box.attached) continue;
    final words = box.text.toPlainText().trim();
    if (words.isEmpty) continue;
    // Below the height the words take at this width; half a pixel is
    // rounding.
    if (box.size.height + 0.5 < box.getMaxIntrinsicHeight(box.size.width)) {
      found.add(words);
    }
  }
  return found;
}

/// Words drawn in a font the app does not bring, such as a button whose
/// style left the family out: the phone then draws them in its own font.
List<String> withoutAppFont(WidgetTester tester) {
  const ours = {'Nunito', 'NotoSansTC', 'MaterialIcons'};
  final found = <String>[];
  for (final element in find.byType(RichText).evaluate()) {
    final route = ModalRoute.of(element);
    if (route != null && !route.isCurrent) continue;
    final box = element.renderObject;
    if (box is! RenderParagraph) continue;
    var plain = true;
    box.text.visitChildren((span) {
      if (span is TextSpan && (span.text ?? '').trim().isNotEmpty) {
        final family = span.style?.fontFamily ?? box.text.style?.fontFamily;
        if (family == null || !ours.contains(family)) plain = false;
      }
      return plain;
    });
    if (!plain) found.add(box.text.toPlainText().trim());
  }
  return found;
}

/// Pairs of words drawn over each other on screen: each run of words is
/// measured by the boxes its glyphs take, not the box laid out for it,
/// so words that only sit near each other do not count.
List<(String, String)> overlapping(
  WidgetTester tester, [
  List<String>? shrunk,
]) {
  final small = shrunk ?? <String>[];
  final bottom = tester.view.physicalSize.height / tester.view.devicePixelRatio;
  final runs = <(String, Rect)>[];
  for (final element in find.byType(RichText).evaluate()) {
    // Only the page or sheet on top: what lies under a sheet is covered.
    final route = ModalRoute.of(element);
    if (route != null && !route.isCurrent) continue;
    final box = element.renderObject;
    if (box is! RenderParagraph || !box.hasSize || !box.attached) continue;
    final words = box.text.toPlainText().trim();
    if (words.isEmpty) continue;
    final boxes = box.getBoxesForSelection(
      TextSelection(baseOffset: 0, extentOffset: box.text.toPlainText().length),
    );
    if (boxes.isEmpty) continue;
    var rect = boxes.first.toRect();
    for (final b in boxes.skip(1)) {
      rect = rect.expandToInclude(b.toRect());
    }
    // Words cut off by their own box, such as an ellipsis, only count
    // where they are drawn.
    rect = rect.intersect(Offset.zero & box.size);
    if (rect.isEmpty) continue;
    // Through every transform above it, such as a FittedBox scaling the
    // words down: what is drawn, not what was laid out.
    final drawn = MatrixUtils.transformRect(box.getTransformTo(null), rect);
    // Shrunk to fit below six tenths of its size, words cannot be read.
    if (drawn.height < rect.height * 0.6) {
      small.add(words);
    }
    // Only what is seen: cut by every clip above it, such as a row that
    // slides sideways, and not under the tab bar along the bottom.
    var seen = drawn;
    RenderObject child = box;
    var parent = box.parent;
    while (parent != null && !seen.isEmpty) {
      final clip = parent.describeApproximatePaintClip(child);
      if (clip != null) {
        seen = seen.intersect(
          MatrixUtils.transformRect(parent.getTransformTo(null), clip),
        );
      }
      child = parent;
      parent = parent.parent;
    }
    if (seen.isEmpty || seen.width <= 0 || seen.height <= 0) continue;
    if (seen.top > bottom - 110) continue;
    runs.add((words, seen));
  }
  final found = <(String, String)>[];
  for (var i = 0; i < runs.length; i++) {
    for (var j = i + 1; j < runs.length; j++) {
      final both = runs[i].$2.intersect(runs[j].$2);
      // A pixel of touching ascenders is not two words on each other.
      if (both.width > 2 && both.height > 2) {
        found.add((runs[i].$1, runs[j].$1));
      }
    }
  }
  return found;
}

/// Words cut short on screen, with an ellipsis or at their line limit:
/// with large text a name, a date, a button's word or a page's title
/// read as 「飲…」 is a guess (A11Y-01). Secondary words marked
/// [MayShorten] may be cut, if a screen reader reads them whole; all
/// else counts.
List<String> cutShort(WidgetTester tester) {
  final found = <String>[];
  for (final element in find.byType(RichText).evaluate()) {
    final route = ModalRoute.of(element);
    if (route != null && !route.isCurrent) continue;
    final box = element.renderObject;
    if (box is! RenderParagraph || !box.hasSize || !box.attached) continue;
    if (box.overflow == TextOverflow.visible || !box.didExceedMaxLines) {
      continue;
    }
    final words = box.text.toPlainText().trim();
    if (words.isEmpty) continue;
    final secondary = element.findAncestorWidgetOfExactType<MayShorten>();
    if (secondary != null && _readWhole(tester, element, words)) continue;
    found.add(words);
  }
  return found;
}

/// Whether a screen reader reads [words] whole where [element] is.
bool _readWhole(WidgetTester tester, Element element, String words) {
  final SemanticsNode node;
  try {
    node = tester.getSemantics(find.byElementPredicate((e) => e == element));
  } on StateError {
    return false;
  }
  final data = node.getSemanticsData();
  String plain(String s) => s.replaceAll(RegExp(r'\s'), '');
  return plain([data.label, data.value, data.hint, data.tooltip].join())
      .contains(plain(words));
}
