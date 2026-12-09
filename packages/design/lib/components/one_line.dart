import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter/widgets.dart';

import '../type.dart';

/// Secondary words, such as a line of details under a name or the example
/// in an empty field, that may end in an ellipsis where large text leaves
/// them no room: a screen reader still reads them whole, and the place
/// they are about is named in full beside them. A name, a date, a
/// button's word or a page's title is never one: with large text those go
/// onto another line or another layout (A11Y-01), and the layout check
/// fails any of them cut short.
class MayShorten extends StatelessWidget {
  const MayShorten({super.key, required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}

/// Words of a row, such as a name or the line of details under it: on
/// `lines` lines, cut short with an ellipsis past them, at the standard
/// sizes; whole, on as many lines as they take, with [largeText], where a
/// name cut to 「飲…」 is a guess (A11Y-01).
class WholeText extends Text {
  const WholeText(
    super.data, {
    super.key,
    super.style,
    super.textAlign,
    int lines = 1,
    super.semanticsLabel,
  }) : super(maxLines: lines, overflow: TextOverflow.ellipsis);

  @override
  Widget build(BuildContext context) {
    if (!largeText(context)) return super.build(context);
    // What a plain Text with no limit builds, in place: one widget, not a
    // second within it, as a row's words are many on 總覽 and are built
    // again on every change there (test/perf/rebuild_gate_test).
    return Text(
      data!,
      style: style,
      textAlign: textAlign,
      semanticsLabel: semanticsLabel,
    ).build(context);
  }
}

/// Words that stay on one line, never broken onto a second, which reads
/// badly and makes a block taller than the ones beside it: shrunk to fit
/// their room down to [least] of their size, and past that cut short with
/// an ellipsis, so they are never too small to read. With [largeText],
/// past [least] they go onto more lines instead: a name cut to 「飲…」
/// is a guess (A11Y-01); a figure, such as −1,390 or 52.5%, shrinks
/// further first, to six tenths.
class OneLine extends StatelessWidget {
  const OneLine(
    this.text, {
    super.key,
    this.style,
    this.textAlign,
    this.alignment = AlignmentDirectional.centerStart,
    this.least = 0.75,
    this.semanticsLabel,
  });

  final String text;
  final TextStyle? style;
  final TextAlign? textAlign;
  final AlignmentGeometry alignment;
  final double least;

  /// What a screen reader says in place of [text], such as an amount
  /// with its direction in words.
  final String? semanticsLabel;

  /// How far a figure shrinks with large text before it, too, goes onto
  /// another line: six tenths, the least the layout check reads.
  static const _figureLeast = 0.6;

  /// A figure, as the layout check reads one: digits with their
  /// separators, a sign and a percent.
  static final _figure = RegExp(r'^[+\u2212\-]?[\d,]+(\.\d+)?%?$');

  @override
  Widget build(BuildContext context) {
    final whole = largeText(context);
    final figure = whole && _figure.hasMatch(text.trim());
    return _Fit(
      alignment: alignment.resolve(Directionality.of(context)),
      least: figure ? math.min(least, _figureLeast) : least,
      child: Text(
        text,
        semanticsLabel: semanticsLabel,
        style: style,
        textAlign: textAlign,
        maxLines: whole ? null : 1,
        softWrap: whole,
        overflow: whole ? TextOverflow.visible : TextOverflow.ellipsis,
      ),
    );
  }
}

class _Fit extends SingleChildRenderObjectWidget {
  const _Fit({required this.alignment, required this.least, super.child});

  final Alignment alignment;
  final double least;

  @override
  _RenderFit createRenderObject(BuildContext context) =>
      _RenderFit(alignment, least);

  @override
  void updateRenderObject(BuildContext context, _RenderFit box) {
    box
      ..alignment = alignment
      ..least = least;
  }
}

/// Lays the words out at their full width; when that is wider than the
/// room, scales them down to fit, or, below [least], lays them out in the
/// room: to end in an ellipsis, or on more lines with large text.
class _RenderFit extends RenderProxyBox {
  _RenderFit(this._alignment, this._least);

  Alignment _alignment;
  set alignment(Alignment value) {
    if (value == _alignment) return;
    _alignment = value;
    markNeedsLayout();
  }

  double _least;
  set least(double value) {
    if (value == _least) return;
    _least = value;
    markNeedsLayout();
  }

  double _scale = 1;
  Offset _shift = Offset.zero;

  @override
  void performLayout() {
    final child = this.child!;
    _scale = 1;
    final room = constraints.maxWidth;
    final natural = child.getMaxIntrinsicWidth(double.infinity);
    if (!room.isFinite || natural <= room) {
      child.layout(constraints.loosen(), parentUsesSize: true);
      size = constraints.constrain(child.size);
    } else if (room / natural >= _least) {
      _scale = room / natural;
      child.layout(
        BoxConstraints(maxHeight: constraints.maxHeight / _scale),
        parentUsesSize: true,
      );
      size = constraints.constrain(Size(room, child.size.height * _scale));
    } else {
      child.layout(constraints.loosen(), parentUsesSize: true);
      size = constraints.constrain(child.size);
    }
    final drawn = child.size * _scale;
    _shift = _alignment.alongOffset(
      Offset(
        math.max(0, size.width - drawn.width),
        math.max(0, size.height - drawn.height),
      ),
    );
  }

  Matrix4 get _transform =>
      Matrix4.translationValues(_shift.dx, _shift.dy, 0)
        ..scaleByDouble(_scale, _scale, 1, 1);

  @override
  void paint(PaintingContext context, Offset offset) {
    final child = this.child;
    if (child == null) return;
    if (_scale == 1) {
      context.paintChild(child, offset + _shift);
    } else {
      layer = context.pushTransform(
        needsCompositing,
        offset,
        _transform,
        (context, offset) => context.paintChild(child, offset),
        oldLayer: layer is TransformLayer ? layer as TransformLayer : null,
      );
    }
  }

  @override
  void applyPaintTransform(RenderBox child, Matrix4 transform) {
    transform.multiply(_transform);
  }

  @override
  bool hitTestChildren(BoxHitTestResult result, {required Offset position}) {
    return result.addWithPaintTransform(
      transform: _transform,
      position: position,
      hitTest: (result, position) => child!.hitTest(result, position: position),
    );
  }

  @override
  double computeMinIntrinsicWidth(double height) => 0;

  @override
  double computeMinIntrinsicHeight(double width) => _heightAt(width);

  @override
  double computeMaxIntrinsicHeight(double width) => _heightAt(width);

  /// How tall the words are laid out [width] wide: one line, shrunk to
  /// fit or not, or the lines they take past [least].
  double _heightAt(double width) {
    final child = this.child;
    if (child == null) return 0;
    final natural = child.getMaxIntrinsicWidth(double.infinity);
    if (!width.isFinite || natural <= width) {
      return child.getMaxIntrinsicHeight(natural);
    }
    final scale = width / natural;
    return scale >= _least
        ? child.getMaxIntrinsicHeight(natural) * scale
        : child.getMaxIntrinsicHeight(width);
  }

  @override
  Size computeDryLayout(BoxConstraints constraints) {
    final child = this.child!;
    final natural = child.getMaxIntrinsicWidth(double.infinity);
    final room = constraints.maxWidth;
    if (!room.isFinite || natural <= room) {
      return constraints.constrain(child.getDryLayout(constraints.loosen()));
    }
    final scale = room / natural;
    final full = child.getDryLayout(const BoxConstraints());
    return constraints.constrain(
      scale >= _least
          ? Size(room, full.height * scale)
          : child.getDryLayout(constraints.loosen()),
    );
  }
}
