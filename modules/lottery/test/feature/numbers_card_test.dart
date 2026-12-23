import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_lottery/src/calc/winning_numbers.dart';
import 'package:ledger_lottery/src/feature/numbers_card.dart';

import '../support/screen.dart';

void main() {
  testWidgets('each number with what it pays, and whose they are', (
    tester,
  ) async {
    await onCard(tester, NumbersCard(autumnNumbers));
    for (final words in [
      '特別獎',
      '10,000,000',
      '97606522',
      '特獎',
      '2,000,000',
      '76160702',
      '頭獎',
      '200,000',
      '02096005',
      '28745017',
      '76740352',
    ]) {
      expect(find.text(words), findsOneWidget, reason: words);
    }
    // Whose they are only when not the ministry's.
    expect(find.textContaining('自己輸入的'), findsNothing);
    await onCard(
      tester,
      NumbersCard(
        WinningNumbers(
          special: '11111111',
          grand: '22222222',
          first: const ['33333333'],
          typed: true,
        ),
      ),
    );
    expect(find.textContaining('自己輸入的'), findsOneWidget);
  });
}
