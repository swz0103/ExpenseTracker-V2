import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

/// A month's line: `month` on the left and `arrows` on the right, on one
/// line, their middles lined up; `aside`, when given, between them when
/// the line has room for it, else on a line of its own under them, at
/// the right. The month has the room the arrows leave, so at large text
/// it wraps rather than pushing them off the line or being cut.
class MonthLine extends MultiChildRenderObjectWidget {
  MonthLine({
    super.key,
    required Widget month,
    required Widget arrows,
    Widget? aside,
    this.gap = 8,
  }) : super(children: [month, ?aside, arrows]);

  /// The least room between `month` and `aside` on one line.
  final double gap;

  @override
  RenderMonthLine createRenderObject(BuildContext context) =>
      RenderMonthLine(gap);

  @override
  void updateRenderObject(BuildContext context, RenderMonthLine renderObject) {
    renderObject.gap = gap;
  }
}

class _MonthLineData extends ContainerBoxParentData<RenderBox> {}

/// Lays [MonthLine] out: its children are the month, the aside when there
/// is one, and the arrows, in that order (the order they are read in).
class RenderMonthLine extends RenderBox
    with
        ContainerRenderObjectMixin<RenderBox, _MonthLineData>,
        RenderBoxContainerDefaultsMixin<RenderBox, _MonthLineData> {
  RenderMonthLine(this._gap);

  double _gap;
  set gap(double value) {
    if (value == _gap) return;
    _gap = value;
    markNeedsLayout();
  }

  /// Whether the aside was laid out beside the month, on its line.
  bool get asideBeside => _beside;
  var _beside = false;

  @override
  void setupParentData(RenderBox child) {
    if (child.parentData is! _MonthLineData) {
      child.parentData = _MonthLineData();
    }
  }

  /// The month, the aside when there is one, and the arrows.
  (RenderBox, RenderBox?, RenderBox) get _children {
    final month = firstChild!;
    return (month, childCount > 2 ? childAfter(month) : null, lastChild!);
  }

  /// How the children are laid out within [constraints], each child's
  /// size found by [layout] (laid out, or measured dry): the line's
  /// width, the height of its first line and of the whole, and whether
  /// the aside is beside the month. Of no bound on the width (review 118,
  /// R118-9), as wide as the three on one line.
  ({double width, double line, double height, bool beside}) _arrange(
    BoxConstraints constraints,
    ChildLayouter layout,
  ) {
    final (month, aside, arrows) = _children;
    final most = constraints.maxWidth;
    final arrowsSize = layout(arrows, BoxConstraints(maxWidth: most));
    final room = math.max(0.0, most - arrowsSize.width);
    final monthSize = layout(month, BoxConstraints(maxWidth: room));
    var line = math.max(monthSize.height, arrowsSize.height);
    var height = line;
    var beside = false;
    var wide = monthSize.width + arrowsSize.width;
    if (aside != null) {
      final asideSize = layout(aside, BoxConstraints(maxWidth: most));
      beside = monthSize.width + _gap + asideSize.width <= room;
      if (beside) {
        line = math.max(line, asideSize.height);
        height = line;
        wide += _gap + asideSize.width;
      } else {
        height = line + asideSize.height;
        wide = math.max(wide, asideSize.width);
      }
    }
    final width = constraints.constrainWidth(most.isFinite ? most : wide);
    return (width: width, line: line, height: height, beside: beside);
  }

  @override
  Size computeDryLayout(covariant BoxConstraints constraints) {
    final (:width, :height, line: _, beside: _) = _arrange(
      constraints,
      ChildLayoutHelper.dryLayoutChild,
    );
    return constraints.constrain(Size(width, height));
  }

  @override
  double computeMinIntrinsicWidth(double height) {
    final (month, aside, arrows) = _children;
    return math.max(
      month.getMinIntrinsicWidth(double.infinity) +
          arrows.getMinIntrinsicWidth(double.infinity),
      aside?.getMinIntrinsicWidth(double.infinity) ?? 0,
    );
  }

  @override
  double computeMaxIntrinsicWidth(double height) {
    final (month, aside, arrows) = _children;
    return month.getMaxIntrinsicWidth(double.infinity) +
        arrows.getMaxIntrinsicWidth(double.infinity) +
        (aside == null
            ? 0
            : _gap + aside.getMaxIntrinsicWidth(double.infinity));
  }

  @override
  double computeMinIntrinsicHeight(double width) =>
      getDryLayout(BoxConstraints(maxWidth: width)).height;

  @override
  double computeMaxIntrinsicHeight(double width) =>
      computeMinIntrinsicHeight(width);

  @override
  void performLayout() {
    final (month, aside, arrows) = _children;
    final (:width, :line, :height, :beside) = _arrange(
      constraints,
      ChildLayoutHelper.layoutChild,
    );
    _beside = beside;
    final room = math.max(0.0, width - arrows.size.width);
    void place(RenderBox child, double x, double y) =>
        (child.parentData! as _MonthLineData).offset = Offset(x, y);
    place(month, 0, (line - month.size.height) / 2);
    place(arrows, width - arrows.size.width, (line - arrows.size.height) / 2);
    if (aside != null) {
      beside
          ? place(
              aside,
              room - aside.size.width,
              (line - aside.size.height) / 2,
            )
          : place(aside, width - aside.size.width, line);
    }
    size = constraints.constrain(Size(width, height));
  }

  @override
  void paint(PaintingContext context, Offset offset) =>
      defaultPaint(context, offset);

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) =>
      defaultHitTestChildren(result, position: position);
}
