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

  @override
  void performLayout() {
    final month = firstChild!;
    final arrows = lastChild!;
    final aside = childCount > 2 ? childAfter(month) : null;
    final width = constraints.maxWidth;
    arrows.layout(BoxConstraints(maxWidth: width), parentUsesSize: true);
    final room = math.max(0.0, width - arrows.size.width);
    month.layout(BoxConstraints(maxWidth: room), parentUsesSize: true);
    var line = math.max(month.size.height, arrows.size.height);
    var height = line;
    _beside = false;
    if (aside != null) {
      aside.layout(BoxConstraints(maxWidth: width), parentUsesSize: true);
      _beside = month.size.width + _gap + aside.size.width <= room;
      if (_beside) {
        line = math.max(line, aside.size.height);
        height = line;
      } else {
        height = line + aside.size.height;
      }
    }
    void place(RenderBox child, double x, double y) =>
        (child.parentData! as _MonthLineData).offset = Offset(x, y);
    place(month, 0, (line - month.size.height) / 2);
    place(arrows, width - arrows.size.width, (line - arrows.size.height) / 2);
    if (aside != null) {
      _beside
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
