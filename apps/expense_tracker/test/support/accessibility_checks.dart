import 'dart:ui' show Tristate;

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

/// Android's accessibility guidelines on the place on the screen, for
/// test/rules/accessibility_test.dart (400 dp) and the 100% rounds of
/// layout_small_test.dart (320 dp) and layout_common_test.dart (360 dp),
/// which check the place they open with these as well as its layout:
/// each opening of every place takes most of the
/// time, so a look is opened once for all that is checked on it.

/// What is wrong with the tap targets on the screen: each at least 48 dp
/// ([smallTargets]) and named for a screen reader, none read out
/// twice or read as a button that cannot be pressed, and no words drawn
/// in Flutter's warning style, the yellow double underline of text with
/// no Material above it. Semantics must be on.
Future<List<String>> tapTargetFaults(WidgetTester tester) async {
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
  for (final small in smallTargets(tester)) {
    faults.add('$small is smaller than 48 dp to tap');
  }
  final named = await labeledTapTargetGuideline.evaluate(tester);
  if (!named.passed) faults.add('${named.reason}');
  return faults;
}

/// What a day of a month or of the week is called in a row of seven.
final _day = RegExp('^[日一二三四五六]\$|^[^，]*(週[日一二三四五六]|\\d 日)');

/// Android's least size of a target, and WCAG 2.2's (2.5.8).
const _androidLeast = 48.0;
const _wcagLeast = 24.0;

/// The targets smaller than Android's 48 dp, each with its size. Flutter's
/// own guideline (`androidTapTargetGuideline`) leaves out whatever is near
/// any edge of a list, so every row as wide as its page; here only the way
/// a target is cut off by the edge of what scrolls is left out.
///
/// Days are the one exception: a week is seven across, seen at once, so on
/// a phone under about 376 dp a day is 48 dp high and as wide as a seventh
/// of the row, as the days of Material's own calendar are. Never less than
/// WCAG's 24 dp.
List<String> smallTargets(WidgetTester tester) {
  final targets = <({Rect rect, bool across, bool down, String name})>[];
  for (final view in tester.binding.renderViews) {
    final ratio = view.flutterView.devicePixelRatio;
    void visit(SemanticsNode node) {
      node.visitChildren((child) {
        visit(child);
        return true;
      });
      final data = node.getSemanticsData();
      if (node.isMergedIntoParent ||
          node.isInvisible ||
          data.flagsCollection.isHidden ||
          data.flagsCollection.isLink ||
          !(data.hasAction(SemanticsAction.tap) ||
              data.hasAction(SemanticsAction.longPress))) {
        return;
      }
      final (rect, across, down) = _onScreen(node);
      targets.add((
        rect: Rect.fromLTRB(
          rect.left / ratio,
          rect.top / ratio,
          rect.right / ratio,
          rect.bottom / ratio,
        ),
        across: across,
        down: down,
        name: (data.label.isEmpty ? data.value : data.label).replaceAll(
          '\n',
          ' ',
        ),
      ));
    }

    final root = view.owner?.semanticsOwner?.rootSemanticsNode;
    if (root != null) visit(root);
  }

  bool under(double size, double least) => size < least - 0.1;
  return [
    for (final (:rect, :across, :down, :name) in targets)
      if (!down && under(rect.height, _androidLeast) ||
          !across &&
              under(
                rect.width,
                _day.hasMatch(name) ? _wcagLeast : _androidLeast,
              ))
        '「$name」 (${rect.width.toStringAsFixed(1)} × '
            '${rect.height.toStringAsFixed(1)})',
  ];
}

/// Where [node] is on the screen, and whether what it scrolls in may have
/// cut it off across or down.
(Rect, bool across, bool down) _onScreen(SemanticsNode node) {
  var rect = node.rect;
  var across = false;
  var down = false;
  for (SemanticsNode? at = node; at != null; at = at.parent) {
    if (at.transform case final transform?) {
      rect = MatrixUtils.transformRect(transform, rect);
    }
    final parent = at.parent;
    if (parent == null || !parent.flagsCollection.hasImplicitScrolling) {
      continue;
    }
    final room = parent.rect;
    // What scrolls down cuts at the top and bottom alone, and what scrolls
    // across at its sides.
    final data = parent.getSemanticsData();
    final scrollsAcross =
        data.hasAction(SemanticsAction.scrollLeft) ||
        data.hasAction(SemanticsAction.scrollRight);
    if (scrollsAcross) {
      across |= rect.left - room.left < 1 || room.right - rect.right < 1;
    } else {
      down |= rect.top - room.top < 1 || room.bottom - rect.bottom < 1;
    }
  }
  return (rect, across, down);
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
