import '../support/layout_checks.dart';
import '../support/places.dart';

/// 總覽 of [largePlaces]' book, whose record of today has a web address
/// for its title (`orderNote`): with large text the title takes more
/// lines on its day card, which grows with it rather than overflowing
/// its row (review 140), on a small phone and a common one, at 130%,
/// 150% and Android's 200%. layout_large_amounts_*_test.dart hold every
/// page of that book; this one only 總覽, at each size.
void main() {
  final overview = [largePlaces.firstWhere((p) => p.name == '首頁 全部區塊')];
  for (final width in const [320.0, 360.0]) {
    layoutTests(
      width,
      texts: const [1.3, 1.5],
      at: overview,
      what: ', a long title on 總覽',
    );
  }
}
