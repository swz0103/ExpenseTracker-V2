import 'package:flutter/foundation.dart' show ChangeNotifier;

/// Whether amounts are written as dots: the 隱藏金額 switch. Nothing
/// worked out from the book rests on it. Shown until the phone's kept
/// choice is read ([keepIn]): the switch is remembered across a restart
/// (SEC-03), as the notifications and the home-screen widget written
/// again at the next start follow it too.
final class AmountVisibility extends ChangeNotifier {
  bool get hidden => _hidden;
  var _hidden = false;

  /// Where each change is kept; nowhere until [keepIn].
  void Function(bool hidden)? _keep;

  /// Takes the choice kept on the phone, [hidden], and hands each change
  /// from now on to [keep].
  void keepIn({required bool hidden, required void Function(bool) keep}) {
    _keep = keep;
    if (_hidden == hidden) return;
    _hidden = hidden;
    notifyListeners();
  }

  void toggle() {
    _hidden = !_hidden;
    _keep?.call(_hidden);
    notifyListeners();
  }

  /// Shows amounts again, as for a book started over.
  void reset() {
    if (!_hidden) return;
    _hidden = false;
    _keep?.call(_hidden);
    notifyListeners();
  }
}
