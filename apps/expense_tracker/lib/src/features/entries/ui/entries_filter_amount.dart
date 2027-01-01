import 'package:core/foundation_values.dart' show Currency;
import 'package:design/display/amount.dart';
import 'package:design/number_pad.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

import '../../../core/messages/amount_messages.dart';
import '../../../core/widgets/calculator.dart';

/// A bound for the amount filter in whole NT\$, [name] while there is none
/// and typed on the calculator, where 0 is none.
class FilterAmountField extends StatelessWidget {
  const FilterAmountField(
    this.value,
    this.name, {
    super.key,
    required this.onChanged,
  });

  final int? value;
  final String name;
  final ValueChanged<int?> onChanged;

  Future<void> _type(BuildContext context) async {
    final typed = await showCalculator(
      context,
      title: boundTitle(name),
      initial: value ?? 0,
      color: AppColors.accent,
    );
    if (typed != null && context.mounted) onChanged(typed == 0 ? null : typed);
  }

  @override
  Widget build(BuildContext context) => PadBox(
    label: name,
    text: value == null ? '' : figuresIn(value!, Currency.ntd),
    hint: name,
    sum: true,
    onTap: () => _type(context),
    style: const TextStyle(fontSize: TextSize.title),
    decoration: InputDecoration(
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
