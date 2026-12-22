import 'package:flutter/material.dart';

import '../shape.dart';
import '../sizes.dart';
import '../spacing.dart';

/// A button that looks [Controls.button] high and is pressed anywhere in
/// the [Space.target] it stands in: the few dp above and under the face
/// are its own too. The ripple stays on the face; larger words make the
/// face, and the button, taller.
class ButtonFace extends StatelessWidget {
  const ButtonFace({
    super.key,
    required this.onTap,
    required this.child,
    this.color,
    this.side = BorderSide.none,
    this.radius = Radii.medium,
    this.padding = const EdgeInsets.symmetric(
      horizontal: Space.s3,
      vertical: Space.s1,
    ),
  });

  final VoidCallback? onTap;

  /// The face's fill; none when null, as for an outline alone.
  final Color? color;
  final BorderSide side;
  final double radius;
  final EdgeInsets padding;
  final Widget child;

  /// What is left of the target above and under the face.
  static const inset = (Space.target - Controls.button) / 2;

  @override
  Widget build(BuildContext context) => Material(
    type: MaterialType.transparency,
    child: _FaceInk(
      onTap: onTap,
      radius: radius,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: inset),
        child: Ink(
          decoration: ShapeDecoration(
            color: color,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(radius),
              side: side,
            ),
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: Controls.button),
            child: Padding(
              padding: padding,
              child: Center(heightFactor: 1, child: child),
            ),
          ),
        ),
      ),
    ),
  );
}

/// The press of a [ButtonFace]: felt in the whole target, drawn on the
/// face alone.
class _FaceInk extends InkResponse {
  _FaceInk({super.onTap, super.child, required double radius})
    : super(
        containedInkWell: true,
        highlightShape: BoxShape.rectangle,
        borderRadius: BorderRadius.circular(radius),
      );

  @override
  RectCallback getRectCallback(RenderBox referenceBox) =>
      () =>
          EdgeInsets.symmetric(vertical: ButtonFace.inset)
              .deflateRect(Offset.zero & referenceBox.size);
}
