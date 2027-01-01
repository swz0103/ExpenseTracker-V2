import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'design_system.dart';
import 'glyphs.dart';
import 'haptics.dart';
import 'shape.dart';
import 'spacing.dart';
import 'theme.dart';
import 'words/words.dart';

/// What a key is called aloud: 減 for −, 兩個零 for 00.
String spokenKey(String key) => switch (key) {
  '÷' => '除以',
  '×' => '乘以',
  '−' => '減',
  '+' => '加',
  '±' => '正負號',
  'C' => '清除',
  '⌫' => Words.delete,
  '00' => '兩個零',
  '000' => '三個零',
  '.' => '小數點',
  _ => key,
};

/// One key of the app's own keys, the amount calculator's and
/// [NumberKeys]': a figure plain, [main] solid, any other tinted;
/// one [held] is drawn faint and takes no tap. Read as [spokenKey].
class PadKey extends StatelessWidget {
  const PadKey(
    this.text, {
    super.key,
    required this.onTap,
    this.main = false,
    this.held = false,
  });

  final String text;
  final VoidCallback onTap;

  /// 完成, which keeps what was typed.
  final bool main;
  final bool held;

  static final _figure = RegExp(r'^[0-9.]+$');

  @override
  Widget build(BuildContext context) {
    final side = !main && !_figure.hasMatch(text);
    final fill = held
        ? PressColors.pill
        : main
        ? solidFill(AppColors.accent)
        : side
        ? PressColors.padSide
        : PressColors.pill;
    final ink = held
        ? PressColors.quiet
        : main
        ? solidInk(AppColors.accent)
        : side
        ? PressColors.accent
        : AppColors.ink;
    return Pressable(
      depth: 0.93,
      child: Material(
        color: fill,
        borderRadius: BorderRadius.circular(Radii.large),
        child: Semantics(
          button: true,
          enabled: !held,
          label: spokenKey(text),
          // The key itself, as the words inside are left out.
          onTap: held ? null : onTap,
          excludeSemantics: true,
          child: InkWell(
            canRequestFocus: false,
            borderRadius: BorderRadius.circular(Radii.large),
            onTap: onTap,
            child: Center(
              child: text == '⌫'
                  ? GlyphIcon(Glyph.backspace, size: 24, color: ink)
                  // 000 on a narrow phone with its largest text shrinks a
                  // little rather than wraps.
                  : FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        text,
                        style: TextStyle(
                          fontSize: main ? TextSize.title : TextSize.large,
                          fontWeight: main ? FontWeight.w700 : FontWeight.w500,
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

/// How a number that is no amount is typed, such as a card's last four, a
/// rate or a price: into a field that shows its caret and takes a real
/// keyboard, but never brings up the phone's ([keyboard]). The keys are
/// [NumberKeys].
abstract final class PadTyping {
  /// The phone's keyboard stays away; the app's keys stand in its place.
  static const keyboard = TextInputType.none;

  /// [key] typed into [field] where its caret is, as the phone's keyboard
  /// would: past [formatters], which may refuse or reshape it. ⌫ takes the
  /// letter before the caret, C everything.
  static void press(
    TextEditingController field,
    String key, {
    List<TextInputFormatter> formatters = const [],
  }) {
    final was = field.value;
    final at = was.selection.isValid
        ? was.selection
        : TextSelection.collapsed(offset: was.text.length);
    final TextEditingValue typed;
    switch (key) {
      case 'C':
        typed = TextEditingValue.empty;
      case '⌫':
        if (at.isCollapsed && at.start == 0) return;
        final from = at.isCollapsed ? at.start - 1 : at.start;
        typed = TextEditingValue(
          text: was.text.replaceRange(from, at.end, ''),
          selection: TextSelection.collapsed(offset: from),
        );
      default:
        typed = TextEditingValue(
          text: was.text.replaceRange(at.start, at.end, key),
          selection: TextSelection.collapsed(offset: at.start + key.length),
        );
    }
    field.value = formatters.fold(
      typed,
      (now, formatter) => formatter.formatEditUpdate(was, now),
    );
  }
}

/// Takes a plain number of so many figures at most and, after a point,
/// [decimals] more; what would make it anything else is not typed.
class PlainNumberFormatter extends TextInputFormatter {
  PlainNumberFormatter({int whole = 9, this.decimals = 0})
    : _plain = RegExp(
        '^[0-9]{0,$whole}${decimals > 0 ? '(\\.[0-9]{0,$decimals})?' : ''}\$',
      );

  final int decimals;
  final RegExp _plain;

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    // A point first stands after a nought.
    if (decimals > 0 && newValue.text == '.') {
      return const TextEditingValue(
        text: '0.',
        selection: TextSelection.collapsed(offset: 2),
      );
    }
    return _plain.hasMatch(newValue.text) ? newValue : oldValue;
  }
}

/// The app's own number keys, in place of the phone's keyboard:
///
///     7 8 9 ⌫
///     4 5 6 C
///     1 2 3 完成
///     00 0 . 完成
///
/// Each types into [field] ([PadTyping.press]), then tells [onTyped].
/// With no [onDone], what is
/// round the keys keeps the number and ⌫ and C are two rows tall each;
/// without [decimal] there is no point, and 0 is two keys wide.
class NumberKeys extends StatelessWidget {
  const NumberKeys({
    super.key,
    required this.field,
    this.formatters = const [],
    this.decimal = false,
    this.onTyped,
    this.onDone,
  });

  final TextEditingController field;
  final List<TextInputFormatter> formatters;
  final bool decimal;
  final VoidCallback? onTyped;
  final VoidCallback? onDone;

  /// How tall a key is, and the gap between two.
  static const _height = Space.target + Space.half;
  static const _gap = Space.s2;

  @override
  Widget build(BuildContext context) {
    final done = onDone;
    return SizedBox(
      height: 4 * _height + 3 * _gap,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            flex: 3,
            child: Column(
              children: [
                for (final (i, row) in [
                  ['7', '8', '9'],
                  ['4', '5', '6'],
                  ['1', '2', '3'],
                  ['00', '0', if (decimal) '.'],
                ].indexed) ...[
                  if (i > 0) const SizedBox(height: _gap),
                  Expanded(child: _row(row)),
                ],
              ],
            ),
          ),
          const SizedBox(width: _gap),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: _key('⌫')),
                const SizedBox(height: _gap),
                Expanded(child: _key('C')),
                if (done != null) ...[
                  const SizedBox(height: _gap),
                  Expanded(
                    flex: 2,
                    child: PadKey(
                      Words.done,
                      key: Keys.pad(Words.done),
                      main: true,
                      onTap: done,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(List<String> keys) => Row(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      for (final (i, key) in keys.indexed) ...[
        if (i > 0) const SizedBox(width: _gap),
        Expanded(
          flex: keys.length == 2 && key == '0' ? 2 : 1,
          child: _key(key),
        ),
      ],
    ],
  );

  Widget _key(String key) => PadKey(
    key,
    key: Keys.pad(key),
    onTap: () {
      Haptics.selection();
      PadTyping.press(field, key, formatters: formatters);
      onTyped?.call();
    },
  );
}

/// Asks for a number that is no amount on the app's own keys, under
/// [title] and [body], such as a card's last four or a price; what was
/// typed, empty when cleared, or null when dismissed. [hint] stands in the
/// box until something is typed; [formatters] take only what the number
/// may be.
Future<String?> showNumberPad(
  BuildContext context, {
  required String title,
  String initial = '',
  String? body,
  String? hint,
  bool decimal = false,
  List<TextInputFormatter> formatters = const [],
}) => showSheet<String>(
  context,
  (_) => _NumberPad(
    title: title,
    initial: initial,
    body: body,
    hint: hint,
    decimal: decimal,
    formatters: formatters,
  ),
);

class _NumberPad extends StatefulWidget {
  const _NumberPad({
    required this.title,
    required this.initial,
    required this.body,
    required this.hint,
    required this.decimal,
    required this.formatters,
  });

  final String title;
  final String initial;
  final String? body;
  final String? hint;
  final bool decimal;
  final List<TextInputFormatter> formatters;

  @override
  State<_NumberPad> createState() => _NumberPadState();
}

class _NumberPadState extends State<_NumberPad> {
  late final _typed = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _typed.dispose();
    super.dispose();
  }

  void _done() => EditGuard.close(context, _typed.text.trim());

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _typed,
    builder: (context, child) =>
        EditGuard(changed: _typed.text != widget.initial, child: child!),
    child: SingleChildScrollView(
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
          if (widget.body case final body?) ...[
            const SizedBox(height: Space.s2),
            Sentence(body, style: mutedSmall),
          ],
          const SizedBox(height: Space.s3),
          Semantics(
            label: widget.title,
            child: TextField(
              key: Keys.askedText,
              controller: _typed,
              autofocus: true,
              keyboardType: PadTyping.keyboard,
              inputFormatters: widget.formatters,
              onSubmitted: (_) => _done(),
              textAlign: TextAlign.center,
              cursorColor: AppColors.accent,
              style: const TextStyle(
                fontSize: TextSize.big,
                fontWeight: FontWeight.w700,
                color: AppColors.accent,
              ),
              decoration: InputDecoration(
                hintText: widget.hint,
                hintMaxLines: hintLines(context),
                hintStyle: mutedBody,
                filled: true,
                fillColor: AppColors.hero,
                constraints: const BoxConstraints(minHeight: Space.s18),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(Radii.largeIncreased),
                  borderSide: BorderSide.none,
                ),
              ),
            ),
          ),
          const SizedBox(height: Space.s4),
          NumberKeys(
            field: _typed,
            decimal: widget.decimal,
            formatters: widget.formatters,
            onDone: _done,
          ),
        ],
      ),
    ),
  );
}

/// A box that looks like a field and opens the app's own keys at a tap,
/// so the phone's keyboard never comes up for a number: [text], or [hint]
/// while it is empty, and [error] under it. Read as [label], what it holds
/// and what is wrong.
class PadBox extends StatelessWidget {
  const PadBox({
    super.key,
    required this.label,
    required this.text,
    required this.onTap,
    this.decoration = const InputDecoration(),
    this.hint,
    this.error,
    this.note,
    this.style,
    this.textAlign = TextAlign.start,
    this.sum = false,
  });

  final String label;
  final String text;
  final VoidCallback onTap;

  /// The box itself; the words in it are set here.
  final InputDecoration decoration;
  final String? hint;
  final String? error;

  /// Said under the box while nothing is wrong.
  final String? note;
  final TextStyle? style;
  final TextAlign textAlign;

  /// Whether the amount calculator opens, which its mark says.
  final bool sum;

  @override
  Widget build(BuildContext context) {
    final empty = text.isEmpty;
    final spoken = [label, if (empty) ?hint else text, ?(error ?? note)];
    final faint = Theme.of(context).inputDecorationTheme.hintStyle;
    return Semantics(
      button: true,
      label: spoken.join(' '),
      onTap: onTap,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: Space.target),
          child: InputDecorator(
            textAlign: textAlign,
            baseStyle: style,
            decoration: decoration.copyWith(
              errorText: error,
              errorMaxLines: 2,
              helperText: note,
              helperMaxLines: 2,
              // With larger text the figure takes the mark's room.
              suffixIcon: sum && !grownText(context)
                  ? const Padding(
                      padding: EdgeInsets.only(left: Space.s2, right: Space.s3),
                      child: GlyphIcon(
                        Glyph.calculator,
                        size: 18,
                        color: AppColors.muted,
                      ),
                    )
                  : null,
              suffixIconConstraints: const BoxConstraints(),
            ),
            child: empty
                ? WholeText(
                    hint ?? '',
                    lines: hintLines(context) ?? 1,
                    textAlign: textAlign,
                    style: (style ?? const TextStyle()).merge(faint),
                  )
                // A long figure is shrunk a little, never cut short.
                : OneLine(
                    text,
                    textAlign: textAlign,
                    alignment: textAlign == TextAlign.end
                        ? Alignment.centerRight
                        : Alignment.centerLeft,
                    style: style,
                  ),
          ),
        ),
      ),
    );
  }
}
