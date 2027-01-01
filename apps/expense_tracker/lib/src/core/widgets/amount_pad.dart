import 'package:flutter/material.dart';

import 'package:design/design_system.dart';
import 'package:design/glyphs.dart';
import 'package:design/haptics.dart';
import 'package:design/number_pad.dart' show spokenKey;
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';

/// 記一筆's keys, under the form as it opens (2026-12-20, keys B):
///
///     7 8 9 ⌫
///     4 5 6 −
///     1 2 3 ✓
///     + 0 00 ✓
///
/// ✓ two rows tall in the tab's [color], read as [done] (記下支出); with
/// [decimal], `.` in place of `00`. Each key is at least 48 dp tall and
/// read as what it types (減, 兩個零).
class AmountPad extends StatelessWidget {
  const AmountPad({
    super.key,
    required this.color,
    required this.done,
    required this.onKey,
    required this.onDone,
    this.decimal = false,
  });

  final Color color;
  final String done;
  final ValueChanged<String> onKey;
  final VoidCallback onDone;
  final bool decimal;

  /// How tall a key is on the glass, and the gap between two: large words
  /// grow the figures on it, not the key, which leaves the form its room.
  static double _height(BuildContext context) =>
      (largeText(context) ? Space.target : Space.target + Space.s1) /
      pageGrowth(context);
  static double _gap(BuildContext context) => Space.s2 / pageGrowth(context);

  /// How tall the keys stand together; what takes the keypad's place
  /// keeps to it, so the form above does not move.
  static double keysHeight(BuildContext context) =>
      4 * _height(context) + 3 * _gap(context);

  /// Around the keys.
  static const padding = EdgeInsets.fromLTRB(
    Space.s4,
    Space.s3,
    Space.s4,
    Space.s4,
  );

  @override
  Widget build(BuildContext context) {
    final gap = _gap(context);
    final rows = [
      ['7', '8', '9'],
      ['4', '5', '6'],
      ['1', '2', '3'],
      ['+', '0', if (decimal) '.' else '00'],
    ];
    return ColoredBox(
      color: PressColors.pad,
      child: Padding(
        padding: padding,
        child: SizedBox(
          height: keysHeight(context),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                flex: 3,
                child: Column(
                  children: [
                    for (final (i, row) in rows.indexed) ...[
                      if (i > 0) SizedBox(height: gap),
                      Expanded(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (final (j, key) in row.indexed) ...[
                              if (j > 0) SizedBox(width: gap),
                              Expanded(child: _key(key)),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              SizedBox(width: gap),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(child: _key('⌫')),
                    SizedBox(height: gap),
                    Expanded(child: _key('−')),
                    SizedBox(height: gap),
                    Expanded(flex: 2, child: _done()),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _key(String key) {
    final side = key == '⌫' || key == '−' || key == '+';
    return _Key(
      key: Keys.pad(key),
      label: spokenKey(key),
      fill: side ? PressColors.padSide : PressColors.padKey,
      onTap: () {
        Haptics.selection();
        onKey(key);
      },
      child: key == '⌫'
          ? const GlyphIcon(
              Glyph.backspace,
              size: 24,
              color: PressColors.accent,
            )
          : FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                key,
                style: TextStyle(
                  fontSize: TextSize.large,
                  fontWeight: FontWeight.w500,
                  color: side ? PressColors.accent : AppColors.ink,
                ),
              ),
            ),
    );
  }

  Widget _done() => _Key(
    key: Keys.save,
    label: done,
    fill: solidFill(color),
    onTap: onDone,
    child: GlyphIcon(Glyph.check, size: 28, color: solidInk(color)),
  );
}

/// One key: [child] on [fill], read as [label].
class _Key extends StatelessWidget {
  const _Key({
    super.key,
    required this.label,
    required this.fill,
    required this.onTap,
    required this.child,
  });

  final String label;
  final Color fill;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Pressable(
    depth: 0.93,
    child: Material(
      color: fill,
      borderRadius: BorderRadius.circular(Radii.large),
      child: Semantics(
        button: true,
        label: label,
        onTap: onTap,
        excludeSemantics: true,
        child: InkWell(
          borderRadius: BorderRadius.circular(Radii.large),
          onTap: onTap,
          child: Center(child: child),
        ),
      ),
    ),
  );
}

/// The keypad's ✓ on its own, where 商家、標籤、備註 stand in the keypad's
/// place: [color]'s solid square read as [label].
class SaveTick extends StatelessWidget {
  const SaveTick({
    super.key,
    required this.color,
    required this.label,
    required this.onTap,
  });

  final Color color;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => SizedBox(
    width: Space.target + Space.s2,
    height: Space.target,
    child: _Key(
      key: Keys.save,
      label: label,
      fill: solidFill(color),
      onTap: onTap,
      child: GlyphIcon(Glyph.check, size: 24, color: solidInk(color)),
    ),
  );
}
