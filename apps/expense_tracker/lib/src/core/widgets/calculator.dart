import 'package:core/foundation_values.dart' show Currency;
import 'package:core/money/amount_format.dart' show roundHalfAwayFromZero;
import 'package:core/money/amount_parser.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show KeyUpEvent, LogicalKeyboardKey;

import 'package:design/display/amount.dart';
import 'package:design/glyphs.dart';
import 'package:design/haptics.dart';
import 'package:design/theme.dart';
import 'package:design/design_system.dart';

import 'amount_keys.dart';

import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/words/words.dart';

import '../messages/amount_messages.dart';

export 'amount_keys.dart';

/// The amount calculator: digits and the four operations; 完成 returns
/// the amount in the smallest unit of [unit] (whole NT$, US cents), or
/// null when dismissed. A sum that is not an amount (÷0, below zero,
/// past 999,999,999) says why, and 完成 waits until it is one.
Future<int?> showCalculator(
  BuildContext context, {
  required String title,
  required int initial,
  required Color color,
  String unit = Currency.ntd,
  String? drop,
}) async {
  // The currency's own decimals (review 50 6); a unit that is no
  // currency is typed whole.
  final scale = Currency.supported.contains(unit) ? Currency.scaleOf(unit) : 0;
  return showSheet<int>(
    context,
    (_) => _Calculator(
      title: title,
      // The keys type no minus: a balance below zero starts from nothing.
      initial: initial <= 0 ? '' : keyedAmount(initial, scale),
      color: color,
      unit: unit,
      scale: scale,
      drop: drop,
    ),
  );
}

/// The calculator for a price with two decimals, such as 194.35.
Future<double?> showPriceCalculator(
  BuildContext context, {
  required String title,
  required double initial,
  required Color color,
}) async {
  final cents = await showSheet<int>(
    context,
    (_) => _Calculator(
      title: title,
      initial: initial == 0
          ? ''
          : keyedAmount(roundHalfAwayFromZero(initial, 2), 2),
      color: color,
      unit: '元／股',
      scale: 2,
    ),
  );
  return cents == null ? null : cents / 100;
}

/// An amount to change with the calculator: all of it opens it, the
/// figure and the calculator mark beside it, which only says so. At
/// least 48 dp high. It takes the amount, [minor] units of [currency],
/// not a widget, and shows it as an [AmountFigure] of its unit and
/// figures: fitted to the width left beside the mark, shrunk down to a
/// point, then laid out otherwise, so a nine-digit figure never overflows
/// it (review 132, review 140). It is read out as [label] and the amount
/// in words ([spokenAmount]): 金額 美元 15.00, never its minor units
/// (review 146 MED-3).
class AmountTap extends StatelessWidget {
  const AmountTap({
    super.key,
    required this.label,
    required this.onTap,
    required this.minor,
    required this.currency,
    this.color,
  });

  /// What the amount is, said before it: 金額, 每月上限.
  final String label;
  final VoidCallback? onTap;

  /// The amount, in minor units of [currency]: 1500 for USD 15.00.
  final int minor;

  /// The amount's currency, such as TWD or USD.
  final String currency;

  /// The figure's colour; the words' when null.
  final Color? color;

  /// What a screen reader says: [label], then the amount in words.
  String get spoken => '$label ${spokenAmount(minor, currency: currency)}';

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: onTap != null,
      label: spoken,
      onTap: onTap,
      excludeSemantics: true,
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(Radii.large),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: Space.target),
            child: Row(
              children: [
                Expanded(
                  child: AmountFigure(
                    unit: currencyLabel(currency),
                    figure: figuresIn(minor, currency),
                    color: color,
                  ),
                ),
                if (onTap != null)
                  const Padding(
                    padding: EdgeInsets.all(Space.s3),
                    child: GlyphIcon(
                      Glyph.calculator,
                      size: 20,
                      color: AppColors.muted,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// What a key is called aloud: 減 for −, 兩個零 for 00.
String spokenKey(String key) => switch (key) {
  '÷' => '除以',
  '×' => '乘以',
  '−' => '減',
  '+' => '加',
  'C' => '清除',
  '⌫' => Words.delete,
  '00' => '兩個零',
  '000' => '三個零',
  '.' => '小數點',
  _ => key,
};

class _Calculator extends StatefulWidget {
  const _Calculator({
    required this.title,
    required this.initial,
    required this.color,
    required this.unit,
    this.scale = 0,
    this.drop,
  });

  final String title;
  final String initial;
  final Color color;
  final String unit;

  /// The decimals typed.
  final int scale;

  /// The word that does away with what the amount is of, closing at none.
  final String? drop;

  @override
  State<_Calculator> createState() => _CalculatorState();
}

class _CalculatorState extends State<_Calculator> {
  late final _keys = AmountKeys(
    widget.initial,
    decimal: widget.scale > 0,
    scale: widget.scale,
  );

  void _press(String key) {
    Haptics.selection();
    if (key == Words.done) {
      // Only an amount is kept, the one shown; otherwise the reason
      // stays on screen.
      final amount = _keys.amount;
      if (amount is! AmountOk) return;
      WidgetsBinding.instance
        ..addPostFrameCallback((_) {
          if (mounted) EditGuard.close(context, amount.minor);
        })
        // A key typed draws nothing, unlike a tap's ripple: a frame is
        // asked for, or the closing would wait for one.
        ..ensureVisualUpdate();
      return;
    }
    setState(() => _keys.press(key));
  }

  @override
  Widget build(BuildContext context) {
    // A sum typed is not lost to a slip: leaving it asks first (D83); the
    // keys' C clears it, a swipe or back with nothing typed leaves.
    return EditGuard(
      changed: _keys.expression != widget.initial,
      // A keyboard types on it too: a Bluetooth keyboard, a Chromebook's,
      // or switch access sending keys.
      child: Focus(autofocus: true, onKeyEvent: _typed, child: _pad()),
    );
  }

  /// The number pad's figures, 0 to 9.
  static final _numpad = [
    LogicalKeyboardKey.numpad0,
    LogicalKeyboardKey.numpad1,
    LogicalKeyboardKey.numpad2,
    LogicalKeyboardKey.numpad3,
    LogicalKeyboardKey.numpad4,
    LogicalKeyboardKey.numpad5,
    LogicalKeyboardKey.numpad6,
    LogicalKeyboardKey.numpad7,
    LogicalKeyboardKey.numpad8,
    LogicalKeyboardKey.numpad9,
  ];

  /// The calculator's key for [event]: a figure, a point where decimals
  /// are kept, + − × ÷ (and * / as a keyboard writes them), ⌫ for
  /// Backspace, C for Delete, 完成 for Enter or =.
  KeyEventResult _typed(FocusNode _, KeyEvent event) {
    if (event is KeyUpEvent) return KeyEventResult.ignored;
    final logical = event.logicalKey;
    final key = switch (logical) {
      LogicalKeyboardKey.backspace => '⌫',
      LogicalKeyboardKey.delete => 'C',
      LogicalKeyboardKey.enter || LogicalKeyboardKey.numpadEnter => Words.done,
      LogicalKeyboardKey.numpadAdd => '+',
      LogicalKeyboardKey.numpadSubtract => '−',
      LogicalKeyboardKey.numpadMultiply => '×',
      LogicalKeyboardKey.numpadDivide => '÷',
      LogicalKeyboardKey.numpadDecimal when widget.scale > 0 => '.',
      _ when _numpad.contains(logical) => '${_numpad.indexOf(logical)}',
      _ => switch (event.character) {
        final c? when RegExp(r'^[0-9]$').hasMatch(c) => c,
        '.' when widget.scale > 0 => '.',
        '+' => '+',
        '-' => '−',
        '*' || 'x' || 'X' => '×',
        '/' => '÷',
        '=' => Words.done,
        _ => null,
      },
    };
    if (key == null) return KeyEventResult.ignored;
    _press(key);
    return KeyEventResult.handled;
  }

  Widget _pad() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(Space.s4, 0, Space.s4, Space.s4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            widget.title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontSize: TextSize.title,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (widget.drop case final drop?)
            Center(
              child: TextButton(
                onPressed: () => EditGuard.close(context, 0),
                style: wordButton(AppColors.danger),
                child: Text(drop),
              ),
            )
          else
            const SizedBox(height: Space.s3),
          _display(),
          const SizedBox(height: Space.s4),
          SizedBox(
            height: 5 * 54 + 4 * 8,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(flex: 3, child: _digits()),
                const SizedBox(width: Space.s2),
                Expanded(child: _operators()),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// The amount so far, large in the calculator's colour, with the sum
  /// being worked above it (or the unit when there is none), and why it
  /// cannot be kept when it is not an amount.
  Widget _display() {
    final amount = _keys.amount;
    final scale = _keys.scale;
    final shown = switch (amount) {
      AmountOk(:final minor) => keyedResult(minor, scale),
      AmountRefused(:final cameTo?) when cameTo.isValidInt =>
        cameTo.isNegative
            ? '−${keyedResult(-cameTo.toInt(), scale)}'
            : keyedResult(cameTo.toInt(), scale),
      AmountRefused() => '…',
    };
    final problem = switch (amount) {
      AmountRefused(:final problem) => amountProblemMessage(problem),
      AmountOk() => null,
    };
    final working = _keys.working;
    return Container(
      padding: const EdgeInsets.fromLTRB(
        Space.s4,
        Space.s3,
        Space.s4,
        Space.s4,
      ),
      decoration: BoxDecoration(
        color: AppColors.hero,
        borderRadius: BorderRadius.circular(Radii.largeIncreased),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          // A currency by the name 記一筆 shows (NT\$, USD), never TWD
          // (UX-07); a unit that is no currency (股, 元／股) as it is.
          Text(
            working
                ? _keys.expression
                : Currency.supported.contains(widget.unit)
                ? currencyLabel(widget.unit)
                : widget.unit,
            style: mutedBody,
          ),
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              shown,
              style: TextStyle(
                fontSize: TextSize.hero,
                fontWeight: FontWeight.w700,
                color: problem == null ? widget.color : AppColors.muted,
              ),
            ),
          ),
          if (problem != null)
            Text(
              problem,
              key: Keys.calcProblem,
              textAlign: TextAlign.end,
              style: const TextStyle(
                fontSize: TextSize.small,
                fontWeight: FontWeight.w600,
                color: AppColors.danger,
              ),
            ),
        ],
      ),
    );
  }

  /// The digits, clear and delete, three to a row.
  Widget _digits() => Column(
    children: [
      for (final (i, row) in [
        ['C', '⌫', '÷'],
        ['7', '8', '9'],
        ['4', '5', '6'],
        ['1', '2', '3'],
        ['00', '0', if (widget.scale > 0) '.' else '000'],
      ].indexed) ...[
        if (i > 0) const SizedBox(height: Space.s2),
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (j, key) in row.indexed) ...[
                if (j > 0) const SizedBox(width: Space.s2),
                Expanded(child: _key(key)),
              ],
            ],
          ),
        ),
      ],
    ],
  );

  /// The operations down the side, 完成 twice as tall at the bottom.
  Widget _operators() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Expanded(child: _key('×')),
      const SizedBox(height: Space.s2),
      Expanded(child: _key('−')),
      const SizedBox(height: Space.s2),
      Expanded(child: _key('+')),
      const SizedBox(height: Space.s2),
      Expanded(flex: 2, child: _key(Words.done)),
    ],
  );

  Widget _key(String key) {
    final operator = '÷×−+'.contains(key);
    final done = key == Words.done;
    // 完成 waits while the sum is not an amount.
    final held = done && _keys.amount is! AmountOk;
    final background = held
        ? PressColors.pill
        : done
        ? solidFill(AppColors.accent)
        : operator || key == 'C' || key == '⌫'
        ? PressColors.padSide
        : PressColors.pill;
    final ink = held
        ? PressColors.quiet
        : done
        ? solidInk(AppColors.accent)
        : operator || key == 'C' || key == '⌫'
        ? AppColors.accent
        : AppColors.ink;
    return Pressable(
      key: Keys.calc(key),
      depth: 0.93,
      child: Material(
        color: background,
        borderRadius: BorderRadius.circular(Radii.large),
        child: Semantics(
          button: true,
          enabled: !held,
          label: spokenKey(key),
          // The key itself, as the words inside are left out.
          onTap: held ? null : () => _press(key),
          excludeSemantics: true,
          child: InkWell(
            borderRadius: BorderRadius.circular(Radii.large),
            onTap: () => _press(key),
            child: Center(
              child: key == '⌫'
                  ? GlyphIcon(
                      Glyph.backspace,
                      size: 24,
                      color: AppColors.accent,
                    )
                  // 000 on a narrow phone with its largest text shrinks a
                  // little rather than wraps.
                  : FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        key,
                        style: TextStyle(
                          fontSize: done ? TextSize.title : TextSize.large,
                          fontWeight: done ? FontWeight.w700 : FontWeight.w500,
                          color: ink,
                        ),
                      ),
                    ),
            ),
          ),
        ),
      ),
    );
  }
}
