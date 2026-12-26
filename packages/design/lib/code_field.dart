import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'components/buttons.dart';
import 'components/one_line.dart';
import 'password_field.dart';
import 'theme.dart';

/// How a recovery code is written: [count] groups of [size] letters and
/// digits, the first of them [start], [across] groups to a line.
abstract final class CodeGroups {
  static const start = 'ETR1';
  static const size = 4;
  static const count = 15;
  static const across = 5;
  static const length = size * count;

  /// A line's characters, the spaces between its groups among them.
  static const line = across * (size + 1) - 1;

  static final _between = RegExp(r'[\s-]');

  /// The code in [text]: its letters and digits alone, in capitals.
  static String lettersOf(String text) =>
      text.toUpperCase().replaceAll(_between, '');

  /// Whether [text] is the start of a code rather than a password.
  static bool holds(String text) => lettersOf(text).startsWith(start);

  /// [letters] in groups, a space after each and a new line after the last
  /// one across.
  static String grouped(String letters) {
    final out = StringBuffer();
    for (var i = 0; i < letters.length; i++) {
      if (i > 0 && i % size == 0) {
        out.write(i % (size * across) == 0 ? '\n' : ' ');
      }
      out.write(letters[i]);
    }
    return out.toString();
  }

  /// How many groups of [text] are still to come.
  static int missing(String text) =>
      count - min(lettersOf(text).length ~/ size, count);
}

/// Keeps a code in its groups while it is typed, pasted or corrected. With
/// [only] off, words that do not start as a code are left as they are: a
/// backup's password may be typed into the same field.
class CodeFormatter extends TextInputFormatter {
  const CodeFormatter({this.only = true});

  final bool only;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    if (!only && !CodeGroups.holds(newValue.text)) return newValue;
    final end = newValue.selection.isValid
        ? newValue.selection.end
        : newValue.text.length;
    var before = CodeGroups.lettersOf(newValue.text.substring(0, end));
    final after = CodeGroups.lettersOf(newValue.text.substring(end));
    // A space taken away takes the letter before it: the space itself comes
    // back.
    if (newValue.text.length < oldValue.text.length &&
        before.isNotEmpty &&
        before + after == CodeGroups.lettersOf(oldValue.text)) {
      before = before.substring(0, before.length - 1);
    }
    var letters = before + after;
    if (letters.length > CodeGroups.length) {
      letters = letters.substring(0, CodeGroups.length);
    }
    final at = min(before.length, letters.length);
    return TextEditingValue(
      text: CodeGroups.grouped(letters),
      selection: TextSelection.collapsed(
        offset: CodeGroups.grouped(letters.substring(0, at)).length,
      ),
    );
  }
}

/// Where a recovery code is typed (2026-12-25): it falls into groups of four
/// by itself, five to a line, as it is written down, so it can be checked
/// against the paper; faint dots stand for what is still to come. Under it
/// how many groups are missing, 貼上 and the eye, open at first. With
/// [password], the field takes a backup's password as well: hidden, on one
/// line, until what is typed starts as a code.
class CodeField extends StatefulWidget {
  const CodeField({
    super.key,
    required this.controller,
    required this.label,
    this.password = false,
    this.enabled = true,
    this.onSubmitted,
  });

  final TextEditingController controller;
  final String label;
  final bool password;
  final bool enabled;
  final VoidCallback? onSubmitted;

  static const _style = TextStyle(
    fontFamily: 'monospace',
    fontSize: TextSize.heading,
    fontWeight: FontWeight.w700,
    letterSpacing: 0,
  );

  @override
  State<CodeField> createState() => _CodeFieldState();
}

class _CodeFieldState extends State<CodeField> {
  /// What the eye was set to; null until it is touched: a code is shown,
  /// a password is not.
  bool? _shown;

  final _focus = FocusNode();

  @override
  void dispose() {
    _focus.dispose();
    super.dispose();
  }

  Future<void> _paste() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text?.trim() ?? '';
    if (text.isEmpty || !mounted || !widget.enabled) return;
    widget.controller.value = CodeFormatter(only: !widget.password)
        .formatEditUpdate(
          TextEditingValue.empty,
          TextEditingValue(
            text: text,
            selection: TextSelection.collapsed(offset: text.length),
          ),
        );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final text = widget.controller.text;
      final code = !widget.password || CodeGroups.holds(text);
      final shown = _shown ?? code;
      return GestureDetector(
        onTap: _focus.requestFocus,
        excludeFromSemantics: true,
        child: SecretBox(
          label: code ? null : widget.label,
          field: LayoutBuilder(
            builder: (context, box) => _field(box.maxWidth, code, shown),
          ),
          foot: Row(
            children: [
              Expanded(
                child: OneLine(switch (CodeGroups.missing(text)) {
                  _ when !code => '',
                  0 => '都齊了',
                  final missing => '還差 $missing 組',
                }, style: mutedSmall),
              ),
              TextButton(
                onPressed: widget.enabled ? _paste : null,
                style: wordButton(AppColors.accent),
                child: const Text('貼上'),
              ),
              SecretEye(
                shown: shown,
                what: widget.label,
                onTap: () => setState(() => _shown = !shown),
              ),
            ],
          ),
        ),
      );
    },
  );

  Widget _field(double width, bool code, bool shown) {
    final submit = widget.onSubmitted;
    // As large as the phone asks for, as long as a line of five fits.
    final one = _widthOf(CodeField._style);
    final size = min(
      drawnSize(context, CodeField._style.fontSize!),
      CodeField._style.fontSize! * (width - 4) / (one * CodeGroups.line),
    );
    // In whole pixels, as lines are laid out, so the dots sit on theirs.
    final line = (size * 1.8).roundToDouble();
    final style = CodeField._style.copyWith(
      fontSize: size,
      height: line / size,
    );
    final field = Semantics(
      label: widget.label,
      child: TextField(
        controller: widget.controller,
        focusNode: _focus,
        enabled: widget.enabled,
        inputFormatters: [CodeFormatter(only: !widget.password)],
        obscureText: !code && !shown,
        minLines: 1,
        maxLines: code ? CodeGroups.count ~/ CodeGroups.across : 1,
        textCapitalization: code
            ? TextCapitalization.characters
            : TextCapitalization.none,
        autocorrect: SecretKeyboard.autocorrect,
        enableSuggestions: SecretKeyboard.suggestions,
        enableIMEPersonalizedLearning: SecretKeyboard.personalizedLearning,
        keyboardType: SecretKeyboard.type,
        textInputAction: TextInputAction.go,
        onSubmitted: submit == null ? null : (_) => submit(),
        style: !code
            ? SecretBox.typed
            : shown
            ? style
            : style.copyWith(color: AppColors.none),
        strutStyle: code
            ? StrutStyle.fromTextStyle(style, forceStrutHeight: true)
            : null,
        cursorColor: AppColors.accent,
        decoration: code
            ? const InputDecoration.collapsed(hintText: '')
            : SecretBox.underLabel(context),
      ),
    );
    // The same widgets round the field either way, so it stays open while
    // what is typed turns out to be a code.
    final media = MediaQuery.of(context);
    return MediaQuery(
      data: code ? media.copyWith(textScaler: TextScaler.noScaling) : media,
      child: CustomPaint(
        painter: code
            ? _CodeDots(
                typed: CodeGroups.lettersOf(widget.controller.text).length,
                shown: shown,
                letter: one * size / CodeField._style.fontSize!,
                line: line,
              )
            : null,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            minHeight: code
                ? line * (CodeGroups.count ~/ CodeGroups.across)
                : 0,
          ),
          child: field,
        ),
      ),
    );
  }

  /// How wide one letter of [style] is; each is as wide as the next.
  double _widthOf(TextStyle style) {
    final painter = TextPainter(
      text: TextSpan(text: '0', style: style),
      textDirection: TextDirection.ltr,
    )..layout();
    final width = painter.width;
    painter.dispose();
    return width;
  }
}

/// The dots of a code: a faint one for each letter to come and, while it is
/// hidden, a dark one for each typed.
class _CodeDots extends CustomPainter {
  const _CodeDots({
    required this.typed,
    required this.shown,
    required this.letter,
    required this.line,
  });

  final int typed;
  final bool shown;
  final double letter;
  final double line;

  @override
  void paint(Canvas canvas, Size size) {
    final ahead = Paint()..color = AppColors.faint;
    final hidden = Paint()..color = AppColors.ink;
    for (var i = shown ? typed : 0; i < CodeGroups.length; i++) {
      final group = i ~/ CodeGroups.size;
      final column =
          group % CodeGroups.across * (CodeGroups.size + 1) +
          i % CodeGroups.size;
      canvas.drawCircle(
        Offset(
          (column + 0.5) * letter,
          (group ~/ CodeGroups.across + 0.54) * line,
        ),
        i < typed ? letter * 0.3 : letter * 0.15,
        i < typed ? hidden : ahead,
      );
    }
  }

  @override
  bool shouldRepaint(_CodeDots old) =>
      old.typed != typed ||
      old.shown != shown ||
      old.letter != letter ||
      old.line != line;
}
