import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import 'ink_contrast.dart';

/// Android's accessibility guidelines on the place on the screen, for
/// test/rules/accessibility_test.dart (400 dp) and the 100% rounds of
/// layout_small_test.dart (320 dp) and layout_common_test.dart (360 dp),
/// which check the place they open with these as well as its layout
/// (review 159 R159-3): each opening of every place takes most of the
/// time, so a look is opened once for all that is checked on it.

/// The places with a row of seven day cells (DAY-01): kept seven across
/// by D107, at least 24 dp each (test/known_defects/r15_day_targets_test).
const sevenAcross = {'首頁', '首頁 月初', '首頁 新帳本', '首頁 全部區塊', '首頁 有刷卡通知'};

/// What is wrong with the tap targets of [place] on a phone [width] wide:
/// each at least 48 dp and named for a screen reader, none read out
/// twice or read as a button that cannot be pressed, and no words drawn
/// in Flutter's warning style, the yellow double underline of text with
/// no Material above it. Semantics must be on.
Future<List<String>> tapTargetFaults(
  WidgetTester tester, {
  required double width,
  required String place,
}) async {
  final faults = <String>[];
  for (final words in unstyled(tester)) {
    faults.add('「$words」 has no text style');
  }
  for (final words in readTwice(tester)) {
    faults.add('「$words」 is read out twice');
  }
  for (final words in unpressable(tester)) {
    faults.add('「$words」 is read as a button but cannot be pressed');
  }
  for (final guideline in [
    // Seven day cells across are narrower than 48 dp on a phone under
    // about 376 dp, as D107 keeps them (DAY-01).
    if (!(width < 376 && sevenAcross.contains(place)))
      androidTapTargetGuideline,
    labeledTapTargetGuideline,
  ]) {
    final result = await guideline.evaluate(tester);
    if (!result.passed) faults.add('${result.reason}');
  }
  return faults;
}

/// Words on their grounds that do not read at 4.5:1 (3:1 when large), by
/// Android's textContrastGuideline, which samples the pixels of each
/// semantics node's whole rect. A node it fails passes only when its
/// words are found drawn and each, in its own colour, reads well against
/// its own ground ([pixelOnly]): the places it used to skip (a tile's
/// icon, a clipped chip, a thin track inside the node's rect) are
/// artefacts of the rect, not low ink (review 68 #4). Empty when all
/// read; else the words that do not, then the guideline's reason.
/// Semantics must be on.
Future<List<String>> contrastFaults(WidgetTester tester) async {
  final result = await textContrastGuideline.evaluate(tester);
  if (result.passed) return const [];
  final unexplained = pixelOnly(tester, '${result.reason}');
  if (unexplained.isEmpty) return const [];
  return ['${unexplained.join(', ')}\n${result.reason}'];
}

/// Names a screen reader reads with the same words twice: a card's own
/// label followed by the words it was made from.
List<String> readTwice(WidgetTester tester) {
  final found = <String>[];
  void visit(SemanticsNode node) {
    final parts = [
      for (final part in node.label.split(RegExp('[\n，]')))
        if (part.trim().length > 1) part.trim(),
    ];
    if (parts.toSet().length < parts.length) {
      found.add(node.label.replaceAll('\n', ' '));
    }
    node.visitChildren((child) {
      visit(child);
      return true;
    });
  }

  for (final view in tester.binding.renderViews) {
    final root = view.owner?.semanticsOwner?.rootSemanticsNode;
    if (root != null) visit(root);
  }
  return found;
}

/// What a screen reader calls a button but cannot press: a button whose
/// own tap was left out with the words under it (`excludeSemantics`),
/// so double-tapping it with TalkBack does nothing.
List<String> unpressable(WidgetTester tester) {
  final found = <String>[];
  void visit(SemanticsNode node) {
    final data = node.getSemanticsData();
    if (data.flagsCollection.isButton &&
        data.flagsCollection.isEnabled != Tristate.isFalse &&
        !data.hasAction(SemanticsAction.tap) &&
        !node.isMergedIntoParent) {
      found.add(data.label.replaceAll('\n', ' '));
    }
    node.visitChildren((child) {
      visit(child);
      return true;
    });
  }

  for (final view in tester.binding.renderViews) {
    final root = view.owner?.semanticsOwner?.rootSemanticsNode;
    if (root != null) visit(root);
  }
  return found;
}

/// The words on screen drawn in the style Flutter gives text with no
/// Material above it: a yellow double underline.
List<String> unstyled(WidgetTester tester) => [
  for (final text in tester.widgetList<RichText>(find.byType(RichText)))
    if (text.text.style?.decorationStyle == TextDecorationStyle.double &&
        text.text.style?.decorationColor == const Color(0xFFFFFF00))
      text.text.toPlainText(),
];
