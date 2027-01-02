import 'package:core/foundation_values.dart' show Currency;
import 'package:core/money/amount_format.dart' show roundHalfAwayFromZero;
import 'package:design/display/amount.dart' show keyedAmount;
import 'package:flutter/widgets.dart';

import '../../../core/widgets/amount_keys.dart';
import '../model/compose_draft.dart' show TypedSum;
import '../model/compose_form.dart';

/// What 記一筆's keypad types into: the amount, or a trade's shares or
/// price.
enum PadField { amount, shares, price }

/// What 記一筆's keypad has typed: the keys, what they type into and the
/// figure they last gave the form, so one set another way starts them
/// afresh.
final class PadTyping {
  PadTyping(this._form);

  final ComposeForm _form;

  AmountKeys? _keys;
  int? _gave;

  /// What [_keys] were typing into, and on which tab: a sum typed on one is
  /// not gone on with on another.
  (ComposeMode, PadField)? _into;

  /// A buy or sale's figure the keys type into, boxed on the form.
  PadField tradeField = PadField.shares;

  /// What the keys type into: a buy or sale's boxed figure, otherwise
  /// the amount.
  PadField get field => _form.mode == ComposeMode.investment && _form.trading
      ? tradeField
      : PadField.amount;

  /// The decimals the amount is kept to.
  int get scale => Currency.scaleOf(_form.currency);

  /// The figure typed into in minor units, and the decimals it keeps.
  (int, int) get _figure => switch (field) {
    PadField.amount => (_form.amount, scale),
    PadField.shares => (_form.shares, 0),
    PadField.price => (roundHalfAwayFromZero(_form.price, 2), 2),
  };

  /// The keys as last typed on, while the figure is still the one they
  /// gave, in the decimals they take; null once it was set another way,
  /// such as by 常用 or the calculator, or the keys moved to another
  /// figure or tab, or the account to another currency.
  AmountKeys? get typed =>
      _into == (_form.tab, field) && (_gave, _keys?.scale) == _figure
      ? _keys
      : null;

  /// The sum typed, to go on with in a form taken back; null for a plain
  /// number, which the form itself holds.
  TypedSum? get sum => switch (typed) {
    final keys? when keys.working => (field: field.name, keys: keys.expression),
    _ => null,
  };

  /// Takes [key] into the figure: what the keys come to, or nothing when
  /// cleared. A sum that is no amount (below zero, past the most one may
  /// be) is nothing too: what it came to a key before is not what was
  /// typed, and must not be kept as if it were.
  void press(String key) {
    final (value, scale) = _figure;
    final keys =
        typed ??
        AmountKeys(
          value <= 0 ? '' : keyedAmount(value, scale),
          decimal: scale > 0,
          scale: scale,
        );
    keys.press(key);
    final minor = keys.amount.minorOrNull ?? 0;
    switch (field) {
      case PadField.amount:
        _form.setAmount(minor);
      case PadField.shares:
        _form.setShares(minor);
      case PadField.price:
        _form.setPrice(minor / 100);
    }
    _hold(keys);
  }

  void _hold(AmountKeys keys) {
    _keys = keys;
    _into = (_form.tab, field);
    _gave = _figure.$1;
  }

  /// Forgets what was typed: the figure was set another way.
  void forget() => _keys = null;

  /// Goes on with [sum] in a form taken back, when it still comes to the
  /// figure the form has: an account gone since may have moved it to
  /// another currency. None forgets what was typed.
  void resume(TypedSum? sum) {
    forget();
    final to = PadField.values.asNameMap()[sum?.field];
    if (sum == null || to == null) return;
    if (to != PadField.amount) tradeField = to;
    if (field != to) return;
    final (value, scale) = _figure;
    final keys = AmountKeys(sum.keys, decimal: scale > 0, scale: scale);
    if ((keys.amount.minorOrNull ?? 0) == value) _hold(keys);
  }

  /// A transfer's end whose account is being picked in the keypad's
  /// place: true for 轉出, false for 轉入, null for none.
  bool? fromEnd;

  /// Holds the keypad or what stands in its place, so what floats over
  /// the form can open just above it.
  final area = GlobalKey();

  /// How far the keypad's top stands off the page's foot; 0 before it is
  /// laid out. Measured on the page itself, which large words draw larger
  /// than the screen's own dp (`PageZoom`).
  double heightIn(BuildContext context) {
    final box = area.currentContext?.findRenderObject() as RenderBox?;
    if (box == null || !box.attached) return 0;
    final page =
        Navigator.of(context, rootNavigator: true).context.findRenderObject()!
            as RenderBox;
    return page.size.height - box.localToGlobal(Offset.zero, ancestor: page).dy;
  }
}
