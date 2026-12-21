import 'package:flutter/material.dart';

import 'package:design/sizes.dart';
import 'package:design/glyphs.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/design_system.dart';

/// One of an account's actions in the row under its balance, such as 記一筆
/// or 對帳: the same tile on every account's page.
class AccountAction extends StatelessWidget {
  const AccountAction({
    super.key,
    required this.icon,
    required this.label,
    required this.onTap,
    this.solid = false,
  });

  final Glyph icon;
  final String label;
  final VoidCallback onTap;

  /// The one to do first, such as 繳卡款: filled in the app's own colour.
  final bool solid;

  @override
  Widget build(BuildContext context) {
    return GroupBox(
      color: solid ? chosenFill(AppColors.accent) : AppColors.white,
      padding: const EdgeInsets.symmetric(
        vertical: Space.s2,
        horizontal: Space.s1,
      ),
      onTap: onTap,
      child: Column(
        children: [
          if (solid)
            SizedBox(
              height: IconTile.small,
              child: Center(
                child: GlyphIcon(
                  icon,
                  size: IconTile.small * 0.6,
                  color: chosenInk(AppColors.accent),
                  tinted: false,
                ),
              ),
            )
          else
            SquareIcon(icon, AppColors.accent, size: IconTile.small),
          const SizedBox(height: Space.s1),
          // A little smaller where three stand side by side at the
          // largest text, never cut short.
          OneLine(
            label,
            alignment: Alignment.center,
            style: TextStyle(
              fontSize: TextSize.body,
              fontWeight: FontWeight.w700,
              color: solid ? chosenInk(AppColors.accent) : AppColors.ink,
            ),
          ),
        ],
      ),
    );
  }
}
