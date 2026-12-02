import 'package:ledger_trade_costs/calc/broker_discount.dart';
import 'package:ledger_trade_costs/calc/charges.dart';

/// The broker's terms a trade's fee is suggested at, for the whole book
/// (D146): the discount on the full fee, in basis points ([discount]:
/// 6000 for 6折), and the least fees ([minimums], D136). Kept in the book,
/// so they go with its backups; an investment account can still set a
/// discount of its own (D7).
final class BrokerSettings {
  const BrokerSettings({
    this.discount = standardDiscount,
    this.minimums = BrokerMinimums.standard,
  });

  /// 6折, as every book starts.
  static const standardDiscount = 6000;

  /// The terms of a book that never set them.
  static const standard = BrokerSettings();

  final int discount;
  final BrokerMinimums minimums;

  /// These terms with what is given changed, each held to what it can be.
  BrokerSettings copyWith({int? discount, int? minimumFee, int? oddLotFee}) =>
      BrokerSettings(
        discount: BrokerDiscountRange.clamp(discount ?? this.discount),
        minimums: BrokerMinimums(
          boardLot: BrokerMinimums.clamp(minimumFee ?? minimums.boardLot),
          oddLot: BrokerMinimums.clamp(oddLotFee ?? minimums.oddLot),
        ),
      );

  @override
  bool operator ==(Object other) =>
      other is BrokerSettings &&
      other.discount == discount &&
      other.minimums == minimums;

  @override
  int get hashCode => Object.hash(discount, minimums);
}
