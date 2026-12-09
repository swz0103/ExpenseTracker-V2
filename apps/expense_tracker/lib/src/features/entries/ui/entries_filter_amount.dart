import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

/// A bound for the amount filter, digits only, with what is wrong with it.
class FilterAmountField extends StatelessWidget {
  const FilterAmountField(this.controller, this.hint, {super.key, this.error});

  final TextEditingController controller;
  final String hint;
  final String? error;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    keyboardType: TextInputType.number,
    decoration: InputDecoration(
      hintText: hint,
      hintMaxLines: hintLines(context),
      errorText: error,
      isDense: true,
      filled: true,
      fillColor: AppColors.surface,
      contentPadding: const EdgeInsets.symmetric(
        horizontal: Space.s4,
        vertical: Space.s4,
      ),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Radii.large),
        borderSide: BorderSide.none,
      ),
    ),
  );
}
