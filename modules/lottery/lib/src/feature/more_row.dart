import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

/// A row that opens more of [label] on a sheet: what is looked up now and
/// then (怎麼領, 中獎號碼, the invoices that did not win) stays off the
/// page until asked for.
class MoreRow extends StatelessWidget {
  const MoreRow({super.key, required this.label, required this.builder});

  final String label;

  /// What the sheet holds under [label], given room to scroll in.
  final WidgetBuilder builder;

  @override
  Widget build(BuildContext context) => MergeSemantics(
    child: Semantics(
      button: true,
      child: GroupBox(
        padding: const EdgeInsets.symmetric(horizontal: Space.s4),
        onTap: () => showSheet<void>(
          context,
          capHeight: true,
          (_) => _MoreSheet(label: label, builder: builder),
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Space.target),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(
                    fontSize: TextSize.body,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const GlyphIcon(Glyph.next, size: 16, color: AppColors.muted),
            ],
          ),
        ),
      ),
    ),
  );
}

class _MoreSheet extends StatelessWidget {
  const _MoreSheet({required this.label, required this.builder});

  final String label;
  final WidgetBuilder builder;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s2),
        child: Semantics(
          header: true,
          child: Text(
            label,
            style: const TextStyle(
              fontSize: TextSize.heading,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
      ),
      Flexible(child: builder(context)),
    ],
  );
}
