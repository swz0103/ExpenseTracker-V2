import 'package:expense_tracker/src/features/tags/model/merchant_ranks.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  // As NameService keeps them: the most visited first, one only planned
  // after them.
  const stats = [('早餐', 30, 1800), ('超市', 12, 14400), ('書店', 3, 1800)];
  const names = ['早餐', '超市', '書店', '台電'];
  List<String> order(RankBy by) => [
    for (final m in merchantRanks(stats, names, by)) m.name,
  ];

  test('by visits or by spending, a tie by visits, one only planned last', () {
    expect(order(RankBy.visits), ['早餐', '超市', '書店', '台電']);
    expect(order(RankBy.spending), ['超市', '早餐', '書店', '台電']);
  });

  test('a visit\'s average is rounded, none before the first', () {
    expect(const MerchantRank('甲', 3, 1000).each, 333);
    expect(const MerchantRank('甲', 3, 1001).each, 334);
    expect(const MerchantRank('甲', 0, 0).each, isNull);
  });

  test('a bar is as long as its share of the longest', () {
    final ranks = merchantRanks(stats, names, RankBy.visits);
    final most = ranks.first;
    expect(ranks[1].shareOf(most, RankBy.visits), 0.4);
    expect(ranks.last.shareOf(most, RankBy.visits), 0);
    // With nobody been to yet there is no bar, not a division by none.
    const none = MerchantRank('台電', 0, 0);
    expect(none.shareOf(none, RankBy.spending), 0);
  });
}
