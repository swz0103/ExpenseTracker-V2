import 'package:design/display/amount.dart' show amountIn;

import '../ledger/ledger.dart';

/// What [entry], one recorded again and again (`EntryQueryService.usual`),
/// is called where it is offered or told outside the app's lists, on a
/// notification or the home-screen widget: its merchant, or its category
/// with none, and its amount in [currency] (早餐店 65); no amount when
/// [hidden].
String usualName(
  Entry entry, {
  required String currency,
  required bool hidden,
}) {
  final name = entry.merchant.isEmpty ? entry.category : entry.merchant;
  return hidden ? name : '$name ${amountIn(entry.amount, currency)}';
}
