import 'package:design/design_system.dart';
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

/// Five fields of eight digits: 特別獎, 特獎 and the three of 頭獎.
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

  /// 儲存 was pressed with a field not whole: each such field says so.
  var _tried = false;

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
    super.dispose();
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

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge(_fields),
    builder: (context, _) => EditGuard(
      changed: _changed,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Space.s5, 0, Space.s5, Space.s4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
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
              _field(
                field,
                _labels[i],
                hinted: i == 0,
                last: i == _fields.length - 1,
              ),
            ],
            if (_tried) ...[
              const SizedBox(height: Space.s2),
              Semantics(
                liveRegion: true,
                child: const Text(LotteryWords.eightDigits, style: dangerText),
              ),
            ],
            const SizedBox(height: Space.s4),
            Row(
              children: [
                const Expanded(child: CancelButton()),
                const SizedBox(width: Space.s2),
                Expanded(
                  flex: 2,
                  child: PanelButton(
                    Words.save,
                    color: AppColors.accent,
                    onTap: _save,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );

  /// One number on a line: which it is at the start, its digits at the
  /// end under each other; how many there are is hinted at once, not on
  /// every line. With large text the name goes over the digits,
  /// as both do not fit a small phone's width.
  Widget _field(
    TextEditingController field,
    String label, {
    required bool hinted,
    required bool last,
  }) {
    final over = largeText(context);
    return Semantics(
      label: over ? null : label,
      child: TextField(
        controller: field,
        keyboardType: TextInputType.number,
        textInputAction: last ? TextInputAction.done : TextInputAction.next,
        textAlign: over ? TextAlign.start : TextAlign.end,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(_digits),
        ],
        style: const TextStyle(
          fontSize: TextSize.title,
          fontWeight: FontWeight.w800,
        ),
        decoration: InputDecoration(
          isDense: true,
          labelText: over ? label : null,
          prefixIcon: over ? null : _name(label),
          prefixIconConstraints: const BoxConstraints(minHeight: Space.target),
          hintText: over || !hinted ? null : LotteryWords.digitsHint,
          hintStyle: mutedSmall,
          filled: true,
          fillColor: AppColors.surface,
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
