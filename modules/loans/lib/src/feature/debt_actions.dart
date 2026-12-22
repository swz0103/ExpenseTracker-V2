import 'package:design/spacing.dart';
import 'package:flutter/widgets.dart';

/// What is done with a person or a loan, side by side under its figure,
/// each as wide as the next: the row 帳戶's pages have.
class DebtActions extends StatelessWidget {
  const DebtActions(this.actions, {super.key});

  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: Space.s2),
    child: Row(
      children: [
        for (final (i, action) in actions.indexed) ...[
          if (i > 0) const SizedBox(width: Space.s2),
          Expanded(child: action),
        ],
      ],
    ),
  );
}
