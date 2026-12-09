import 'package:expense_tracker/src/core/ledger/ledger.dart';
import 'package:expense_tracker/src/core/messages/problem_messages.dart';
import 'package:expense_tracker/src/core/messages/trash_messages.dart';
import 'package:expense_tracker/src/core/messages/validation_messages.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('D78: an edit of an entry deleted meanwhile is refused in words', () {
    expect(validationMessage(const EntryDeleted()), '這筆已刪除，可到「最近刪除」救回');
  });

  test('D78: an undo that leaves entries in the trash says how many and '
      'where to put them back', () {
    const said =
        '2 筆沒有復原：用到已封存的帳戶，或退款的原消費不在帳本。'
        '它們留在「最近刪除」，可以在那裡逐筆放回。';
    expect(stayedInTrashNote(2), said);
    expect(describeProblem(StayedInTrash(2)), said);
  });

  test('R34: an import undo that leaves entries says how many and why', () {
    const said = '2 筆沒有復原：匯入後改過，或有退款用到它。它們留在帳本裡，需要的話可以自己刪除。';
    expect(stayedInBookNote(2), said);
    expect(describeProblem(StayedInBook(2)), said);
  });

  test('R94-3: an import undo that leaves a purchase marked says so', () {
    const marks = '1 筆消費仍記著是改記的：匯入後改過。再匯入同一個檔案時，那一行會當作已在帳上。';
    expect(describeProblem(StayedInBook(0, marks: 1)), marks);
    expect(
      describeProblem(StayedInBook(2, marks: 1)),
      '2 筆沒有復原：匯入後改過，或有退款用到它。它們留在帳本裡，需要的話可以自己刪除。$marks',
    );
  });
}
