import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_investments/src/feature/holding_split_note.dart';

import '../support/fake_investments.dart';
import '../support/past_scope.dart' show tapOn;

void main() {
  testWidgets('it says the day and what one share became, and writes only '
      'when told to', (tester) async {
    var said = 0;
    await onScreen(
      tester,
      HoldingSplitNote(
        split: (day: DateTime.utc(2026, 4, 20), into: 10, past: false),
        onSay: () => said++,
      ),
    );
    expect(find.text('2026/4/20 起 1 股變 10 股？帳上的股數還沒跟著變'), findsOneWidget);
    expect(said, 0);
    await tapOn(tester, '補上分割');
    expect(said, 1);
  });
}
