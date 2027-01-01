import 'package:design/design_system.dart';
import 'package:design/number_pad.dart';
import 'package:design/shape.dart';
import 'package:design/spacing.dart';
import 'package:design/theme.dart';
import 'package:design/words/words.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../calc/draw_period.dart';
import '../calc/winning_numbers.dart';
import '../model/words.dart';

/// Opens the form the numbers of [period] are typed in, from those there
/// are ([from]); the numbers once kept, null when cancelled.
Future<WinningNumbers?> typeNumbers(
  BuildContext context,
  DrawPeriod period,
  WinningNumbers? from,
) => showSheet<WinningNumbers>(
  context,
  (_) => _NumbersEditor(period: period, from: from),
);

/// Five fields of eight digits: 特別獎, 特獎 and the three of 頭獎, typed on
/// the app's own keys under them.
class _NumbersEditor extends StatefulWidget {
  const _NumbersEditor({required this.period, this.from});

  final DrawPeriod period;
  final WinningNumbers? from;

  @override
  State<_NumbersEditor> createState() => _NumbersEditorState();
}

class _NumbersEditorState extends State<_NumbersEditor> {
  /// How many numbers 頭獎 is drawn.
  static const _firsts = 3;
  static const _digits = 8;

  late final List<String> _start = [
    widget.from?.special ?? '',
    widget.from?.grand ?? '',
    for (var i = 0; i < _firsts; i++)
      widget.from?.first.elementAtOrNull(i) ?? '',
  ];

  late final _fields = [
    for (final text in _start) TextEditingController(text: text),
  ];

  late final _nodes = [
    for (final (i, _) in _start.indexed) _followed(FocusNode(), i),
  ];

  /// [node], the keys typing into field [i] once it has the caret.
  FocusNode _followed(FocusNode node, int i) => node
    ..addListener(() {
      if (node.hasFocus && _at != i) setState(() => _at = i);
    });

  /// The field the keys type into: the one the caret is in, which goes on to
  /// the next as each fills up.
  var _at = 0;

  /// 儲存 was pressed with a field not whole: each such field says so.
  var _tried = false;

  static final _eight = [
    FilteringTextInputFormatter.digitsOnly,
    LengthLimitingTextInputFormatter(_digits),
  ];

  static final _labels = [
    LotteryWords.special,
    LotteryWords.grand,
    for (var i = 1; i <= _firsts; i++) LotteryWords.firstOf(i),
  ];

  @override
  void dispose() {
    for (final field in _fields) {
      field.dispose();
    }
    for (final node in _nodes) {
      node.dispose();
    }
    super.dispose();
  }

  /// Goes on to the next field once the one typed into is whole and the
  /// next has nothing yet.
  void _typed() {
    final next = _at + 1;
    if (next == _fields.length || _fields[_at].text.length < _digits) return;
    if (_fields[next].text.isNotEmpty) return;
    _nodes[next].requestFocus();
  }

  bool get _changed => _fields.indexed.any((f) => f.$2.text != _start[f.$1]);

  void _save() {
    final [special, grand, ...first] = [for (final f in _fields) f.text];
    final numbers = WinningNumbers(
      special: special,
      grand: grand,
      first: first,
      typed: true,
    );
    if (!numbers.isWhole) {
      setState(() => _tried = true);
      return;
    }
    EditGuard.close(context, numbers);
  }

  /// Under this height the keys and buttons go up and down with the fields,
  /// for over them there would be no room for one.
  static const _tall = 600.0;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge(_fields),
    builder: (context, _) {
      final tall = MediaQuery.sizeOf(context).height >= _tall;
      final numbers = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: _numbers(),
      );
      final body = Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (tall)
            Flexible(child: SingleChildScrollView(child: numbers))
          else
            numbers,
          ..._keys(),
        ],
      );
      return EditGuard(
        changed: _changed,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s4),
          child: tall ? body : SingleChildScrollView(child: body),
        ),
      );
    },
  );

  /// The title over the five fields.
  List<Widget> _numbers() => [
    Semantics(
      header: true,
      child: Text(
        LotteryWords.formTitle(widget.period),
        textAlign: TextAlign.center,
        style: const TextStyle(
          fontSize: TextSize.heading,
          fontWeight: FontWeight.w800,
        ),
      ),
    ),
    for (final (i, field) in _fields.indexed) ...[
      SizedBox(height: i == 0 ? Space.s3 : Space.s2),
      _field(i, field),
    ],
  ];

  /// What is wrong, the keys, and 取消 and 儲存.
  List<Widget> _keys() => [
    if (_tried) ...[
      const SizedBox(height: Space.s2),
      Semantics(
        liveRegion: true,
        child: const Text(LotteryWords.eightDigits, style: dangerText),
      ),
    ],
    const SizedBox(height: Space.s3),
    NumberKeys(field: _fields[_at], formatters: _eight, onTyped: _typed),
    const SizedBox(height: Space.s3),
    Row(
      children: [
        const Expanded(child: CancelButton()),
        const SizedBox(width: Space.s2),
        Expanded(
          flex: 2,
          child: PanelButton(Words.save, color: AppColors.accent, onTap: _save),
        ),
      ],
    ),
  ];

  /// One number on a line: which it is at the start, its digits at the
  /// end under each other; how many there are is hinted at once, not on
  /// every line. With large text the name goes over the digits,
  /// as both do not fit a small phone's width.
  Widget _field(int i, TextEditingController field) {
    final over = largeText(context);
    final label = _labels[i];
    return Semantics(
      label: over ? null : label,
      child: TextField(
        controller: field,
        focusNode: _nodes[i],
        autofocus: i == 0,
        keyboardType: PadTyping.keyboard,
        textInputAction: i == _fields.length - 1
            ? TextInputAction.done
            : TextInputAction.next,
        textAlign: over ? TextAlign.start : TextAlign.end,
        inputFormatters: _eight,
        style: const TextStyle(
          fontSize: TextSize.title,
          fontWeight: FontWeight.w800,
        ),
        decoration: InputDecoration(
          isDense: true,
          labelText: over ? label : null,
          prefixIcon: over ? null : _name(label),
          prefixIconConstraints: const BoxConstraints(minHeight: Space.target),
          hintText: over || i > 0 ? null : LotteryWords.digitsHint,
          hintStyle: mutedSmall,
          filled: true,
          // The one the keys type into.
          fillColor: i == _at ? AppColors.hero : AppColors.surface,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: Space.s4,
            vertical: Space.s3,
          ),
          // Marked, not only in red: the line under the form says what is
          // wrong.
          suffixIcon: _tried && !WinningNumbers.isNumber(field.text)
              ? const Icon(Icons.error_outline, color: AppColors.negative)
              : null,
          border: OutlineInputBorder(
            borderRadius: BorderRadius.circular(Radii.large),
            borderSide: BorderSide.none,
          ),
        ),
      ),
    );
  }

  static Widget _name(String label) => ExcludeSemantics(
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: Space.s4),
      child: Align(
        alignment: Alignment.centerLeft,
        widthFactor: 1,
        child: Text(
          label,
          style: const TextStyle(
            fontSize: TextSize.body,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    ),
  );
}
