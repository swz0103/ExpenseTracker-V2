import 'package:flutter/widgets.dart';

/// Lets the phone's keyboard go before something opens over the page: a
/// box still in focus takes it back once that closes, and the keyboard
/// came up again over the form's 儲存 (A56, F49). Focus on anything but a
/// text box stays, so whoever goes by keys does not lose the place.
void letKeyboardGo() {
  final at = FocusManager.instance.primaryFocus;
  final typing =
      at?.context?.findAncestorStateOfType<EditableTextState>() != null;
  if (typing) at?.unfocus();
}
