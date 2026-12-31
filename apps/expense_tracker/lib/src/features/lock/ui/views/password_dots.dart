import 'dart:async';
import 'dart:math';

import 'package:design/motion.dart';
import 'package:design/theme.dart';
import 'package:flutter/material.dart';

import '../../../../core/messages/lock_messages.dart' show LockWords;

/// What the password box shows: what to do here until something is typed,
/// then a dot for each letter, and while it is [typing] the caret where the
/// next letter goes, so the box is seen to be the one the keyboard types
/// into.
class PasswordDots extends StatelessWidget {
  const PasswordDots({
    super.key,
    required this.typed,
    required this.typing,
    this.wrong = false,
    this.taps = 0,
  });

  /// How many letters are typed.
  final int typed;

  /// Whether the keyboard types into the box now.
  final bool typing;

  /// The last try was wrong and nothing is typed since.
  final bool wrong;

  /// Taps on the box so far: each lights the caret anew, as in any field.
  final int taps;

  /// The most dots shown; a longer password keeps the row this full.
  static const _most = 18;

  /// A dot with its gap, wide; closer together once they fill the box.
  static const _dotSlot = 20.0;

  /// The caret's room: kept when it does not show, so nothing moves.
  static const _caretRoom = 6.0;

  Widget get _caret => SizedBox(
    width: _caretRoom,
    child: typing ? TypingCaret(key: ValueKey((typed, taps))) : null,
  );

  @override
  Widget build(BuildContext context) => typed == 0 ? _words() : _dots();

  Widget _words() => Row(
    children: [
      _caret,
      Flexible(
        child: Text(
          LockWords.typePassword,
          style: TextStyle(
            fontSize: TextSize.title,
            color: wrong ? AppColors.danger : AppColors.muted,
          ),
        ),
      ),
    ],
  );

  Widget _dots() => LayoutBuilder(
    builder: (context, box) {
      final dots = min(typed, _most);
      final slot = min(_dotSlot, (box.maxWidth - _caretRoom) / dots);
      return Row(
        children: [
          for (var i = 0; i < dots; i++)
            SizedBox(
              width: slot,
              child: Center(
                child: Container(
                  width: min(11, slot * 0.6),
                  height: min(11, slot * 0.6),
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.accent,
                  ),
                ),
              ),
            ),
          _caret,
        ],
      );
    },
  );
}

/// A caret like any field's: lit as it comes, then on and off for
/// [Motion.long2] each, as Flutter's own; steady when the phone asks for
/// less motion.
class TypingCaret extends StatefulWidget {
  const TypingCaret({super.key});

  @override
  State<TypingCaret> createState() => _TypingCaretState();
}

class _TypingCaretState extends State<TypingCaret> {
  /// None while motion is off: it stands still, lit.
  Timer? _blink;
  var _lit = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _blink?.cancel();
    _lit = true;
    _blink = MediaQuery.disableAnimationsOf(context)
        ? null
        : Timer.periodic(Motion.long2, (_) => setState(() => _lit = !_lit));
  }

  @override
  void dispose() {
    _blink?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Align(
    alignment: AlignmentDirectional.centerStart,
    widthFactor: 1,
    child: Container(
      width: 2,
      height: 22 * max(1, textGrowth(context)),
      decoration: BoxDecoration(
        color: _lit ? AppColors.accent : AppColors.none,
        borderRadius: BorderRadius.circular(1),
      ),
    ),
  );
}
