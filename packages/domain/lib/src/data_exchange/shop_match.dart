import 'package:core/money/typed_text.dart' show plainText, searchKey;

import 'shop_name.dart';

/// How two words for a shop are told to be of one shop, when two records
/// may be of one purchase. Every place that asks takes one of these; how
/// near the words must be is set by where they come from and by what a
/// wrong yes costs.
enum ShopMatch {
  /// As written, but for what cannot be seen: a line of a file against the
  /// book. A line taken for one the book has is left out, so 測試早餐 and
  /// 測試早餐信義店 stay two.
  written,

  /// As a search finds them: capitals, width and spaces apart. What a
  /// person typed by hand against the shop of their own recurring item.
  typed,

  /// As the shop is called ([shopName]), the company's registered name
  /// apart: what an invoice, a bank or the book each calls it.
  called;

  /// [shop] as this compares it: two alike are one shop. Empty when it
  /// names none.
  String keyOf(String shop) => shop.isEmpty
      ? shop
      : switch (this) {
          written => plainText(shop).trim(),
          typed => searchKey(shop),
          called => shopName(shop),
        };

  /// Whether [a] and [b] are one shop, or both name none.
  bool same(String a, String b) => keyOf(a) == keyOf(b);

  /// Whether [a] and [b] may be one shop: the same, or one of them names
  /// none, as a file written before shops were does.
  bool maybe(String a, String b) {
    final (one, other) = (keyOf(a), keyOf(b));
    return one.isEmpty || other.isEmpty || one == other;
  }
}
