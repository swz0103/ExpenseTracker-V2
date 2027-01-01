import 'package:flutter/widgets.dart';

import '../../../core/widgets/amount_keys.dart';
import '../model/compose_form.dart' show ComposeMode;

/// What 記一筆's keypad types into: the amount, or a trade's shares or
/// price.
enum PadField { amount, shares, price }

/// What 記一筆's keypad has typed: the keys, what they type into and the
/// figure they last gave it, so one set another way starts them afresh.
final class PadTyping {
  AmountKeys? keys;
  int? gave;

  /// What [keys] were typing into, and on which tab: a sum typed on one is
  /// not gone on with on another.
  (ComposeMode, PadField)? keysFor;

  /// A buy or sale's figure the keys type into, boxed on the form.
  PadField tradeField = PadField.shares;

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
