import 'package:design/glyphs.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ledger_entries/model.dart' show AccountKind;

import '../support/fake_book.dart';

void main() {
  testWidgets('the app\'s looks as the pages use them: an action that does '
      'what it says, and a person added to the book given', (tester) async {
    final b = FakeBook(accounts: const []);
    var done = 0;
    await tester.pumpWidget(
      onPhone(
        b.looks.action(
          icon: Glyph.check,
          label: '收回',
          onTap: () => done++,
          solid: true,
        ),
      ),
    );
    await tester.tap(find.text('收回'));
    expect(done, 1);
    final id = b.looks.addPerson(b, 'Ben');
    expect(
      (b.account(id).name, b.account(id).kind),
      ('Ben', AccountKind.receivable),
    );
  });
}
