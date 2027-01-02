import 'package:core/money/amount_format.dart' show trimmedDecimals;
import 'package:design/display/amount.dart' show stockPrice;

/// What a share of a trade was traded at, as [price] writes it, to the
/// ten-thousandth an average of several fills has; worked back from the
/// [amount] of its [shares], to a cent, when it is null.
String tradedPrice(double? price, {required int amount, required int shares}) =>
    price == null
    ? stockPrice(amount / shares)
    : trimmedDecimals(price, _quotedDecimals);

const _quotedDecimals = 4;
