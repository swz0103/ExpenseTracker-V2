import 'dart:math' show min;

import 'package:flutter/services.dart';

import '../../../core/ledger/ledger.dart' show LastFour;

/// Keeps a card's last fours apart as they are typed or pasted: the digits
/// alone, [LastFour.between] after every four, for a number keyboard has
/// nothing to part them with.
class FoursFormatter extends TextInputFormatter {
  const FoursFormatter();

  static final _others = RegExp('[^0-9]');

  static String _digits(String text) => text.replaceAll(_others, '');

  static String _parted(String digits) => [
    for (var i = 0; i < digits.length; i += LastFour.length)
      digits.substring(i, min(i + LastFour.length, digits.length)),
  ].join(LastFour.between);

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = newValue.text;
    final end = newValue.selection.isValid
        ? newValue.selection.end
        : text.length;
    var before = _digits(text.substring(0, end));
    final after = _digits(text.substring(end));
    // A mark taken away takes the digit before it: the mark comes back.
    if (text.length < oldValue.text.length &&
        before.isNotEmpty &&
        before + after == _digits(oldValue.text)) {
      before = before.substring(0, before.length - 1);
    }
    return TextEditingValue(
      text: _parted(before + after),
      selection: TextSelection.collapsed(offset: _parted(before).length),
    );
  }
}
