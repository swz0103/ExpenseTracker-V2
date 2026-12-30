import 'package:design/components.dart';
import 'package:design/page_zoom.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'accessibility_checks.dart';
import 'ink_contrast.dart';
import 'android_text_scale.dart';
import 'places.dart';

/// The places that show the start of a long message on purpose: 記一筆 with
/// its other fields folded away, where a tap shows the note whole.
const _excerpts = {'通知匣 讀不懂的'};

/// Every page and tab, the panels in the middle of the screen and each
/// page of 記一筆, on a small phone (320 dp), a common one (360 dp) and a
/// large one (412 dp), with the text at 100%, 115%, 130% and 150%, and at
/// Android's own 200% (AndroidTextScaler200), and in dark
/// at 360 dp: nothing overflows, no words are drawn over other words, and
/// none are shrunk to fit below six tenths of their size; and
/// no word is cut short ([cutShort]); and no figure or date is
/// broken across lines at any size ([wrapped]). Words
/// running into each other, or a block too small for what it holds, is
/// how a page breaks on a real phone though it looked right at one size.
///
/// Each width is a file of its own (layout_*_test.dart), so the three
/// run side by side. [at] checks other places than [allPlaces], such as
/// [largePlaces], and [what] says so in the test's name.
///
/// At 100%, the place opened for its layout is checked by
/// accessibility_test.dart's rules as well, so the same look is not
/// opened again for them: with [tapTargets], in
/// light, its tap targets ([tapTargetFaults]); with [contrast], in each
/// theme, its words on their grounds ([faintWords]). Each fault
/// names the place and the rule.
void layoutTests(
  double width, {
  List<bool> dark = const [false],
  List<double> texts = const [1.0, 1.15, 1.3, 1.5],
  bool android200 = true,
  List<Place>? at,
  String what = '',
  bool tapTargets = false,
  bool contrast = false,
}) {
  setUpAll(loadFonts);

  for (final (text, dark) in [
    for (final dark in dark)
      for (final text in texts)
        if (!dark || text == 1.0 || text == 1.5) (text, dark),
    // Android's own 200%, the largest the phone offers.
    if (android200) (2.0, false),
  ]) {
    // As the page itself lays out: also a small phone's, whose words outgrew
    // the page from 130% ([largeText]).
    final scaler = TextScaler.linear(text);
    final large = asksLarge(ZoomedText(scaler, PageZoom.of(scaler, width)));
    final targets = tapTargets && text == 1.0 && !dark;
    final inks = contrast && text == 1.0;
    testWidgets('${width.toInt()} dp, text ${(text * 100).round()}%'
        '${dark ? ', dark' : ''}$what: '
        'nothing overflows and no words overlap'
        '${targets ? '; tap targets are 48 dp and named' : ''}'
        '${inks ? '; words read at 4.5:1' : ''}', (tester) async {
      Shade.dark = dark;
      addTearDown(() => Shade.dark = false);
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
        // A name, a date or a button's word read as 「飲…」 is a guess,
        // most of all to the person who needs the text large. At the usual
        // size the names and amounts [at] stretches may be cut.
        if (large || at == null && !_excerpts.contains(name)) {
          for (final words in cutShort(tester)) {
            faults.add('$name: 「$words」 cut short with an ellipsis');
          }
        }
        for (final words in withoutAppFont(tester)) {
          faults.add('$name: 「$words」 not in the app\'s fonts');
        }
        // Short words may wrap with large text; a figure or a date never,
        // as half of 52,000 on each line reads as two numbers.
        for (final words in wrapped(tester, figuresOnly: large)) {
          faults.add('$name: 「$words」 wraps onto a second line');
        }
        if (targets) {
          for (final fault in await tapTargetFaults(tester)) {
            faults.add('$name: tap targets: $fault');
          }
        }
        if (inks) {
          for (final fault in await faintWords(tester)) {
            faults.add('$name: words below 4.5:1: $fault');
          }
        }
      }
      semantics.dispose();
      expect(faults, isEmpty, reason: faults.join('\n'));
    });
  }
}

/// Short words, such as a label, laid out on two lines or more: a word
/// broken in the middle reads badly and makes its block taller than the
/// ones beside it. Text meant to run on, a sentence of more than [short]
/// characters, may wrap. A figure with its sign and currency, such as
/// −1,390, USD 1,250.00 or 52.5%, or a date, such as 2025/3/12, never
/// may, wherever it stands, alone or in a sentence ([Unbroken]). With
/// [figuresOnly], only those count.
List<String> wrapped(
  WidgetTester tester, {
  int short = 12,
  bool figuresOnly = false,
}) {
  final found = <String>[];
  for (final element in find.byType(RichText).evaluate()) {
    final route = ModalRoute.of(element);
    if (route != null && !route.isCurrent) continue;
    final box = element.renderObject;
    if (box is! RenderParagraph || !box.hasSize || !box.attached) continue;
    final plain = box.text.toPlainText();
    final words = plain.trim();
    if (words.isEmpty) continue;
    for (final run in Unbroken.runs(plain)) {
      if (linesOf(box, run) > 1) {
        found.add('${run.textInside(plain)} in $words');
      }
    }
    // A market's arrow and its figure, as 「▲ 22,500」: the arrow alone on
    // a line reads as nothing, whatever space is between.
    for (final move in _arrowed.allMatches(plain)) {
      final range = TextRange(start: move.start, end: move.end);
      if (linesOf(box, range) > 1) {
        found.add('${range.textInside(plain)} in $words');
      }
    }
    if (figuresOnly || words.contains('\n') || words.length > short) {
      continue;
    }
    if (linesOf(box, TextRange(start: 0, end: plain.length)) > 1) {
      found.add(words);
    }
  }
  return found;
}

/// An arrow of a market's move and the figure after it.
final _arrowed = RegExp(r'[▲▼]\s?[\d,.]+');

/// The lines [range] of [box] is drawn on, told apart by where each
/// character's middle sits: with the app's fonts the glyph box of a line
/// is taller than the line, so each overlaps the next and their tops
/// alone cannot tell the lines apart; runs in two fonts on
/// one line sit a few pixels apart, less than half a line.
int linesOf(RenderParagraph box, TextRange range) {
  final middles = <double>[];
  for (var i = range.start; i < range.end; i++) {
    for (final b in box.getBoxesForSelection(
      TextSelection(baseOffset: i, extentOffset: i + 1),
    )) {
      middles.add((b.top + b.bottom) / 2);
    }
  }
  if (middles.isEmpty) return 0;
  middles.sort();
  final half = box.preferredLineHeight / 2;
  var lines = 1;
  for (var i = 1; i < middles.length; i++) {
    if (middles[i] - middles[i - 1] > half) lines++;
  }
  return lines;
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
    if (drawn.height < rect.height * FigureScale.least) {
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

/// Words cut short on screen, with an ellipsis, at their line limit, or
/// clipped or faded on a line that does not wrap: with large text a
/// name, a date, a figure, a button's word or a page's title read as
/// 「飲…」 or 12,5 is a guess.
List<String> cutShort(WidgetTester tester) {
  final found = <String>[];
  for (final element in find.byType(RichText).evaluate()) {
    final route = ModalRoute.of(element);
    if (route != null && !route.isCurrent) continue;
    final box = element.renderObject;
    if (box is! RenderParagraph || !box.hasSize || !box.attached) continue;
    final words = box.text.toPlainText().trim();
    if (words.isEmpty) continue;
    final limited =
        box.overflow != TextOverflow.visible && box.didExceedMaxLines;
    // Laid out on one line as wide as it is, then cut by its box: the
    // paragraph never knows it ran past.
    final clipped =
        !box.softWrap &&
        box.overflow != TextOverflow.visible &&
        box.size.width + 0.5 < box.getMaxIntrinsicWidth(double.infinity);
    if (limited || clipped) found.add(words);
  }
  return found;
}
