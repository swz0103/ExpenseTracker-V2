import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

/// Three short lines, the handle a row is dragged by.
class Grip extends StatelessWidget {
  const Grip({super.key});

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < 3; i++)
          Container(
            width: 20,
            height: 2.5,
            margin: const EdgeInsets.symmetric(vertical: Space.half),
            decoration: BoxDecoration(
              color: AppColors.muted,
              borderRadius: BorderRadius.circular(Radii.extraSmall),
            ),
          ),
      ],
    );
  }
}
